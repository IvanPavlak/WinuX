function Resolve-Selection {
	<#
	.SYNOPSIS
		Presents an interactive menu for user selection, supporting single/multiple selections and hierarchical navigation.

	.DESCRIPTION
		The canonical menu selection function used throughout the system. Displays a numbered menu and returns the
		selected option(s). An option is picked with Up/Down and Enter, or by typing its number or name; a menu
		that takes several ticks them with Space. Escape starts over. MenuPageSize in the configuration is the
		number of options shown at a time (15; 0 shows all), and the list scrolls to the rest. Right opens
		a group, Left closes it and Tab does all of them; MenuOpenLevels is the number of levels shown at the
		start (1; 0 shows all). Where keys cannot be read one at a time (Test-MenuKeyInput) the whole list is
		shown and the answer is typed.
		Supports two modes:

		1. FLAT MODE: Simple Yes/No or custom option list. With `-OptionGroups` the options are shown inside
		   their groups and numbered accordingly ("2.1"). Enter opens and closes a group. In a menu that
		   takes several, a group ticked with Space, or named by its number or name, stands for every
		   option in it; in one that takes a single answer it cannot be picked. The answer is the same as
		   without groups: the names of the options, each once.
		2. HIERARCHICAL MODE: When `-GroupsConfig` is provided, navigates nested groups (e.g., browser URL groups).
		   Each item is selectable by its dot-notation index path ("1.2") or by its own group/item name
		   ("Backend"); a parent group whose children are nested groups expands to them automatically.
		   Returns the lookup entries (GroupName, SubgroupName, PathNames, Path, StructureType, ...)
		   rather than plain strings.

		Used by Open-Browser, Open-Project, Set-Locale, Set-DisplayLanguage, Configure-NerdFont, and others.

	.PARAMETER OptionList
		Flat list of options to display. Defaults to @("Yes", "No"). Ignored when GroupsConfig is provided.

	.PARAMETER InputObject
		Pre-selected option(s) from pipeline. Skips the interactive menu if provided. Invalid
		items are reported and the valid ones returned.

	.PARAMETER MenuTitle
		Title displayed at the top of the menu. Defaults to "[Available Options]".

	.PARAMETER HideMenuTitle
		Suppresses the menu title.

	.PARAMETER HideSelection
		Hides the numbered option list, so only the title and prompt are shown.

	.PARAMETER PromptMessage
		Prompt text shown before the menu. If omitted, a generic prompt is used.

	.PARAMETER HidePromptMessage
		Suppresses the prompt message.

	.PARAMETER AllowEmptyPromptResponse
		When true, pressing Enter with no input returns `$null` instead of re-prompting.

	.PARAMETER AllowMultipleSelections
		When true, several items can be ticked with Space, or typed as space- or comma-separated
		numbers or names. Without it, an answer that names more than one is asked again.

	.PARAMETER DefaultOptionIndex
		1-based index of the default option (highlighted at the start, and returned if user presses Enter
		with no input); 0 = no default.

	.PARAMETER ConfirmationMessage
		Turns the menu into a safeguard for destructive actions: the message is shown as the
		prompt in red, and when the OptionList contains "No" (it does by default) pressing
		Enter selects it, so the destructive option always takes an explicit "Yes". An
		explicitly passed -PromptMessage or -DefaultOptionIndex still wins. Note that
		-InputObject bypasses the prompt entirely - do not pass it on a confirmation call.

	.PARAMETER OptionGroups
		The options of OptionList inside their groups: the tree Expand-MenuGroups keeps for a section under
		MenuGroups. Only used without GroupsConfig. `$null` or empty shows the flat list. OptionList is
		still needed: an option that is not in the tree ("All") is shown below it, and DefaultOptionIndex
		counts in it. A default option is not highlighted, since its group may be closed; Enter on an
		untouched menu returns it all the same.

	.PARAMETER GroupsConfig
		For hierarchical mode: hashtable of nested group definitions. Enables parent/child navigation and
		expansion. Required to unlock hierarchical menu functionality.

	.EXAMPLE
		Resolve-Selection -OptionList @("English", "Español", "Français") -PromptMessage "Select a language"
		Shows a 3-item menu and returns the selected option.

	.EXAMPLE
		Resolve-Selection -GroupsConfig $Configuration.BrowserGroups -AllowMultipleSelections
		Shows a hierarchical browser group menu with multi-select support.

	.EXAMPLE
		Resolve-Selection -OptionList @(Get-OrderedNames $Configuration.WorkspaceActions) -OptionGroups @(Get-ConfigSetting -Path 'MenuGroups.WorkspaceActions' -Default @())
		Shows the workspaces inside their groups and returns the picked name.

	.EXAMPLE
		Resolve-Selection -ConfirmationMessage "Are you sure you want to delete all volumes?"
		Red Yes/No confirmation prompt; Enter defaults to "No". Returns "Yes" or "No".
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[string[]]$OptionList = @("Yes", "No"),

		[Parameter(Mandatory = $false, ValueFromPipeline = $true)]
		[string[]]$InputObject,

		[Parameter(Mandatory = $false)]
		[string]$MenuTitle = "[Available Options]",

		[Parameter(Mandatory = $false)]
		[switch]$HideMenuTitle,

		[Parameter(Mandatory = $false)]
		[switch]$HideSelection,

		[Parameter(Mandatory = $false)]
		[string]$PromptMessage,

		[Parameter(Mandatory = $false)]
		[switch]$HidePromptMessage,

		[Parameter(Mandatory = $false)]
		[switch]$AllowEmptyPromptResponse = $false,

		[Parameter(Mandatory = $false)]
		[switch]$AllowMultipleSelections = $false,

		[Parameter(Mandatory = $false)]
		[int]$DefaultOptionIndex = 0,

		[Parameter(Mandatory = $false)]
		[string]$ConfirmationMessage,

		[Parameter(Mandatory = $false)]
		$GroupsConfig,

		[Parameter(Mandatory = $false)]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$OptionGroups
	)

	$useHierarchical = $null -ne $GroupsConfig -and $GroupsConfig.Count -gt 0
	$isOptionTree = -not $useHierarchical -and $OptionGroups.Count -gt 0
	if ($isOptionTree) {
		$GroupsConfig = $OptionGroups
		$useHierarchical = $true
	}

	if ($useHierarchical) {
		$displayItems = [System.Collections.ArrayList]::new()
		$lookupMap = @{}
		$groupIndex = 1

		foreach ($groupItem in $GroupsConfig) {
			$groupName = @($groupItem.Keys)[0]
			$groupValue = $groupItem[$groupName]
			$indexPath = "$groupIndex"
			$pathNames = [System.Collections.ArrayList]::new()
			$pathNames.Add($groupName) | Out-Null

			ProcessGroupRecursive `
				-GroupValue $groupValue `
				-IndexPath $indexPath `
				-DisplayItems $displayItems `
				-LookupMap $lookupMap `
				-PathNames $pathNames `
				-Depth 0

			$groupIndex++
		}

		# What every answer to an option tree stands for, by number and by name: an option for itself,
		# and a group for every option in it, where several can be picked. Of two options with the same
		# name the first one wins, as it does in the section; an option goes before a group, and a
		# number before any name.
		if ($isOptionTree) {
			$options = @($displayItems | Where-Object { $lookupMap[$_.IndexPath].DirectChildren.Count -eq 0 })
			$groups = @(if ($AllowMultipleSelections) { $displayItems | Where-Object { $lookupMap[$_.IndexPath].DirectChildren.Count -gt 0 } })

			# Options the caller adds to those of the section
			foreach ($name in @(if ($PSBoundParameters.ContainsKey('OptionList')) { $OptionList })) {
				if ($options.Text -contains $name) { continue }
				$item = [PSCustomObject]@{ IndexPath = "$groupIndex"; Text = $name; Depth = 0 }
				$displayItems.Add($item) | Out-Null
				$options += $item
				$groupIndex++
			}

			$lookupMap = @{}
			foreach ($item in $options + $groups) {
				$answer = [PSCustomObject]@{
					Path    = $item.IndexPath
					Options = @($options | Where-Object { "$($_.IndexPath).".StartsWith("$($item.IndexPath).") } | ForEach-Object { $_.Text })
				}
				if (-not $lookupMap.ContainsKey($item.Text)) { $lookupMap[$item.Text] = $answer }
				$lookupMap[$item.IndexPath] = $answer
			}
		}
	}

	if ($InputObject) {
		$validInputs = $InputObject | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

		if ($validInputs.Count -eq 0) {
			return $null
		}

		if ($useHierarchical) {
			$resolved = @()
			$invalidSelections = @()

			foreach ($item in $validInputs) {
				$trimmedItem = $item.Trim()

				if ($lookupMap.ContainsKey($trimmedItem)) {
					$resolved += $lookupMap[$trimmedItem]
				}
				else {
					$invalidSelections += $item
				}
			}

			if ($invalidSelections.Count -gt 0) {
				$caller = (Get-PSCallStack)[1].Command
				Write-Host -ForegroundColor Red "`n=> The following selection(s) were invalid in [$caller] => $($invalidSelections -join "', '")"
			}

			# The valid selections still go through, as in flat mode. With none left, return
			# `$null`: a bare `break` here would propagate OUT of this function to the nearest
			# loop in the CALLER (e.g. Open-Workspace's action loop) and silently abort it.
			if ($resolved.Count -eq 0) {
				return $null
			}

			if ($isOptionTree) {
				return $resolved | ForEach-Object { $_.Options } | Select-Object -Unique
			}

			$expanded = @()
			foreach ($item in $resolved) {
				if ($item.StructureType -eq "NestedHashtables" -and $item.DirectChildren.Count -gt 0) {
					foreach ($childPath in $item.DirectChildren) {
						$expanded += $lookupMap[$childPath]
					}
				}
				else {
					$expanded += $item
				}
			}

			return $expanded
		}
		else {
			$resolved = @()
			$invalidSelections = @()
			foreach ($item in $validInputs) {
				$trimmedItem = $item.Trim()
				if ($trimmedItem -match '^\d+$' -and [int]$trimmedItem -ge 1 -and [int]$trimmedItem -le $OptionList.Count) {
					$resolved += $OptionList[[int]$trimmedItem - 1]
				}
				elseif ($OptionList -icontains $trimmedItem) {
					$resolved += $OptionList | Where-Object { $_ -eq $trimmedItem }
				}
				else {
					$invalidSelections += $item
				}
			}
			if ($invalidSelections.Count -gt 0) {
				$caller = (Get-PSCallStack)[1].Command
				Write-Host -ForegroundColor Yellow "`n The following selections were invalid in [$caller] and have been ignored => $($invalidSelections -join "', '")"
			}
			return $resolved | Select-Object -Unique
		}
	}

	if (-not $HideMenuTitle) {
		if ($HideSelection) {
			Write-Host -ForegroundColor DarkCyan "`n$MenuTitle"
		}
		else {
			Write-Host -ForegroundColor DarkCyan "`n$MenuTitle`n"
		}
	}
	else {
		Write-Host ""
	}

	$useKeys = -not $HideSelection -and (Test-MenuKeyInput)

	if (-not $HideSelection) {
		$menuOptions = @(if ($useHierarchical) {
				$displayItems
			}
			else {
				for ($i = 0; $i -lt $OptionList.Count; $i++) {
					[PSCustomObject]@{ IndexPath = "$($i + 1)"; Text = $OptionList[$i]; Depth = 0 }
				}
			})

		# The keys scroll to the rest; without them the whole list has to be readable
		$pageSize = [int]::MaxValue
		if ($useKeys) {
			$configuredSize = (Get-ConfigSetting -Path 'MenuPageSize' -Default 15) -as [int]
			if ($null -eq $configuredSize -or $configuredSize -lt 0) { $configuredSize = 15 }
			if ($configuredSize -gt 0) { $pageSize = $configuredSize }
		}

		# Groups open and close with the keys, so without them all are open
		$openGroups = $null
		if ($useKeys) {
			$openLevels = (Get-ConfigSetting -Path 'MenuOpenLevels' -Default 1) -as [int]
			if ($null -eq $openLevels -or $openLevels -lt 0) { $openLevels = 1 }
			$openGroups = @(for ($i = 0; $i -lt $menuOptions.Count - 1; $i++) {
					$depth = $menuOptions[$i].Depth
					if ($menuOptions[$i + 1].Depth -gt $depth -and ($openLevels -eq 0 -or $depth -lt $openLevels - 1)) { $i }
				})
		}

		# One write per line: the transcript puts every Write-Host on a line of its own.
		$printedState = [PSCustomObject]@{ Highlight = -1; Ticked = @(); Multiple = $false; Open = $openGroups }
		Format-MenuView -Option $menuOptions -State $printedState -Width ([int]::MaxValue) -Height ([int]::MaxValue) -PageSize $pageSize |
			ForEach-Object { Write-Host $_ }
	}

	# A confirmation prompt must never confirm on muscle memory: pressing Enter
	# selects "No" (when present), and the message itself is rendered in red
	if ($ConfirmationMessage -and -not $PSBoundParameters.ContainsKey('DefaultOptionIndex')) {
		for ($noIndex = 0; $noIndex -lt $OptionList.Count; $noIndex++) {
			if ($OptionList[$noIndex] -eq "No") {
				$DefaultOptionIndex = $noIndex + 1
				break
			}
		}
	}

	$hasDefault = $DefaultOptionIndex -ge 1 -and $DefaultOptionIndex -le $OptionList.Count
	$defaultLabel = if ($hasDefault) { $OptionList[$DefaultOptionIndex - 1] } else { $null }

	if (-not $PSBoundParameters.ContainsKey('PromptMessage')) {
		$PromptMessage = if ($ConfirmationMessage) {
			$ConfirmationMessage
		}
		elseif ($AllowMultipleSelections) {
			"Enter selection(s) by number or name"
		}
		else {
			"Enter selection by number or name"
		}
	}

	$promptColor = if ($ConfirmationMessage) { "Red" } else { "White" }

	$promptSuffix = if ($HideSelection) { "" } elseif ($AllowMultipleSelections) { " (space/comma-separated): " } else { ": " }
	$defaultHint = if ($hasDefault) { " (default: $defaultLabel)" } else { "" }
	$displayPrompt = if ($HidePromptMessage) { $promptSuffix } else { "$PromptMessage$defaultHint$promptSuffix" }

	if ($useKeys) {
		$menuParams = @{
			Option          = $menuOptions
			Prompt          = $displayPrompt
			ForegroundColor = $promptColor
			DefaultRow      = if ($hasDefault -and -not $useHierarchical) { $DefaultOptionIndex - 1 } else { -1 }
			Multiple        = $AllowMultipleSelections
			Open            = $openGroups
			PageSize        = $pageSize
			Detached        = $false
		}
		if ($isOptionTree) { $menuParams.EnterOpensGroup = $true }
	}

	do {
		$pickedRows = @()
		if ($useKeys) {
			$answer = Read-MenuSelection @menuParams
			$pickedRows = @($answer.Rows)
			$userInput = $answer.Text
			# Whatever is asked again stands below an error message, away from the list
			$menuParams.Detached = $true
		}
		else {
			$userInput = Custom-ReadHost "`n$displayPrompt" -ForegroundColor $promptColor -AddNewLine:$false
		}

		if ($pickedRows.Count -gt 0) {
			# By index path: a name that occurs in two groups leads to the last one only
			$picked = @(foreach ($row in $pickedRows) {
					if ($useHierarchical) { $lookupMap[$displayItems[$row].IndexPath] } else { $OptionList[$row] }
				})
		}
		else {
			# Separators alone answer nothing either
			if ($userInput -match '^[\s,]*$') {
				if ($hasDefault) {
					return $defaultLabel
				}
				if ($AllowEmptyPromptResponse) {
					return $null
				}
				Write-Host -ForegroundColor Red "`n=> Empty input is not allowed. Make a selection!"
				continue
			}

			$typed = if ($useHierarchical) {
				Resolve-MenuAnswer -Text $userInput -LookupMap $lookupMap
			}
			else {
				Resolve-MenuAnswer -Text $userInput -OptionList $OptionList
			}

			if ($typed.Invalid.Count -gt 0) {
				$typed.Invalid | ForEach-Object { Write-Host -ForegroundColor Red "`n=> Invalid selection => [$_]" }
				Write-Host -ForegroundColor DarkCyan "`n  $(if ($useHierarchical) { 'Please try again!' } else { 'Try again!' })"
				continue
			}

			$picked = @($typed.Picked)
			if (-not $AllowMultipleSelections -and $picked.Count -gt 1) {
				Write-Host -ForegroundColor Red "`n=> Only one selection is allowed!"
				continue
			}
		}

		if (-not $useHierarchical) {
			return $picked | Select-Object -Unique
		}

		if ($isOptionTree) {
			return $picked | ForEach-Object { $_.Options } | Select-Object -Unique
		}

		$expanded = @(foreach ($item in $picked) {
				if ($item.StructureType -eq "NestedHashtables" -and $item.DirectChildren.Count -gt 0) {
					foreach ($childPath in $item.DirectChildren) {
						$lookupMap[$childPath]
					}
				}
				else {
					$item
				}
			})

		# A returned parent stands for everything below it, so an entry under another one, or
		# returned before, would be opened twice
		$paths = @($expanded.Path)
		$returned = @{}
		return $expanded | Where-Object {
			$path = $_.Path
			$isCovered = $returned.ContainsKey($path) -or @($paths | Where-Object { $path.StartsWith("$_.") }).Count -gt 0
			$returned[$path] = $true
			-not $isCovered
		}
	} while ($true)
}
