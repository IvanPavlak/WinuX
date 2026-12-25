function Send-TerminalKeys {
	# Thin, mockable wrapper around the .NET SendKeys call so tests can stub it: no real
	# keystrokes are sent during testing, and the intermittent SendWait Win32 throw is avoided.
	# Module-private (not exported / not a separate Functions file), so it adds no manifest/docs surface.
	param([Parameter(Mandatory)][string]$Keys)
	Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
	[System.Windows.Forms.SendKeys]::SendWait($Keys)
}

function Open-ProjectTerminals {
	<#
	.SYNOPSIS
		Opens project-specific terminals with automatic tab naming and optional focus control.

	.DESCRIPTION
		Opens terminal tabs for specified projects based on configuration in $Configuration.ProjectTerminals.
		Each project can have multiple paths (e.g., Api, Ui, Root) that open in separate tabs.

		Features:
		- Automatic tab naming using format "ProjectName.PathKey" (e.g., "ExampleProject.Api", "WinuX.Root")
		- Optional onefetch display for repository information
		- Flexible tab focus options: return to origin, focus specific project tab, or use tab index
		- Interactive project selection when no project is specified
		- Configurable window grouping via InSameShell and InSameGroup parameters:
		  - InSameShell + InSameGroup: All tabs in the current window
		  - InSameShell + not InSameGroup: Each project in its own new window
		  - not InSameShell + InSameGroup: All projects grouped in one new window
		  - not InSameShell + not InSameGroup: Every tab in its own new window

		The entries in Paths are read by Resolve-ProjectTerminalTab, shared with Run-Project so that
		`op` and `rp` always agree on what a project's tabs are, and WSL tabs are spawned through
		Open-WSLTab.

		Special path types in Paths array:
		- "DEFAULT": Opens a plain terminal tab at the default starting directory (no Set-Location).
		  Useful for projects that just need a shell without a specific path (e.g., Server).
		- "WSL": Opens a WSL tab using the configured DefaultWSLDistribution, at the
		  distribution's home directory.
		- @{ Key = "WSL"; Path = "/mnt/c/path" }: The same WSL tab, started in that
		  directory. The path is a path as WSL sees it ("/mnt/c/..." for a Windows-mounted
		  project, "/home/..." for a native clone), and the tab runs
		  "wsl.exe -d <distro> --cd <path>" in place of the profile's own commandline.
		- @{ Key = "Name"; Path = "C:\custom\path" }: Opens a tab at an explicit custom path
		  without requiring a matching entry in PathTemplates.
		- @{ Key = "Name" }: Opens a plain tab (like DEFAULT) with a custom tab name.

	.PARAMETER Project
		Array of project names to open terminals for. Projects must be defined in $Configuration.ProjectTerminals.
		If not specified, displays an interactive selection menu.
		Shipped projects: WinuX, ExampleProject, Server

	.PARAMETER InvokeOnefetch
		Appends Invoke-Onefetch to each path tab's command, after the Set-Location, so the tab shows
		the onefetch repository panel. Defaults to TerminalGreeting.Onefetch.InProjectTerminals
		(which ships $true); passing it explicitly wins for that call.

		The terminal greeting cannot cover these tabs, and no configuration can make it: a tab is
		spawned as `pwsh -NoExit -EncodedCommand <Set-Location ...>`, and PowerShell runs the
		profile BEFORE the encoded command, so the greeting tests whatever directory Windows
		Terminal started the tab in rather than the project it is about to move to. Appending the
		call is the only point at which the tab is standing in the repository.

		It goes through Invoke-Onefetch rather than the bare binary, so the panel obeys the same
		TerminalGreeting.Onefetch settings everywhere - Enabled, Arguments, and the silent skip for
		a path that is not a repository.

	.PARAMETER InSameShell
		Opens all terminal tabs in the current Windows Terminal window instead of creating a new window.
		Default: $false
		Note: When not explicitly specified, only one Windows Terminal window is open, and that
		window has no existing project tabs, this is automatically set to $true so tabs open in
		the existing window. If project tabs from another project are already open, the new
		project opens in a new window to keep project groups separate.

	.PARAMETER InSameGroup
		Controls whether tabs from different projects are grouped together in the same window.
		Default: $true

		Behavior matrix with InSameShell:
		- InSameShell:$true  + InSameGroup:$true  => All tabs open in the current window
		- InSameShell:$true  + InSameGroup:$false => Each project opens in its own new window
		- InSameShell:$false + InSameGroup:$true  => All projects grouped in a single new window
		- InSameShell:$false + InSameGroup:$false => Every tab opens in its own new window

	.PARAMETER FocusTab
		Specifies which tab to focus after all project terminals are opened.
		Options:
		- "origin": Returns focus to the original tab where the function was called
		- "ProjectName.PathKey": Focuses a specific project tab (e.g., "ExampleProject.Api", "WinuX.Root")
		- Numeric index: Focuses the tab at that position in the target window (e.g., "0" for the
		  first tab, "1" for the second). In a new window that is the first project tab; in this
		  shell's own window it is the window's first tab, where a workspace was started from
		Default: "0" (focuses the first tab)

		Focus applies only when the tabs share one window and this call opened at least one tab. In
		a new window, which holds exactly the tabs this call opens, the target's position is sent as
		`focus-tab -t <n>` at the end of the wt invocation that opens the last of them, so Windows
		Terminal runs it after the tabs exist. In this shell's own window the function waits until
		every created tab is in the tab strip and then selects the target through UI Automation
		(Select-WindowsTerminalTab): a named tab by its title, a position by its index. When that
		window was only guessed or its tab strip cannot be read, nothing is focused and the last
		opened tab stays active; there is no separate `wt focus-tab` call, which could reach Windows
		Terminal before the tabs it follows.

	.PARAMETER Force
		Forces opening terminals even if they are already open. Bypasses the idempotency check that
		normally skips projects when all their tabs are already open. When Force is specified, all tabs
		will be opened regardless of whether they already exist.
		Default: $false

	.EXAMPLE
		Open-ProjectTerminals
		Opens interactive menu to select project(s).

	.EXAMPLE
		Open-ProjectTerminals -Project "WinuX"
		Opens terminals for WinuX project with tabs named "WinuX.ROOT" and "WinuX.DOCS".

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject"
		Opens terminals for ExampleProject project with tabs "ExampleProject.API" and "ExampleProject.UI".

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject" -FocusTab "origin"
		Opens ExampleProject terminals and returns focus to the original tab.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject" -FocusTab "ExampleProject.Api"
		Opens ExampleProject terminals and focuses the "ExampleProject.Api" tab.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject", "AnotherProject" -InvokeOnefetch:$false
		Opens terminals for both ExampleProject and AnotherProject projects without running onefetch.

	.EXAMPLE
		Open-ProjectTerminals -Project "WinuX" -InSameShell:$false
		Opens WinuX terminal in a new Windows Terminal window.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject", "AnotherProject" -InSameGroup:$false
		Opens ExampleProject and AnotherProject terminals each in their own new Windows Terminal window.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject", "AnotherProject" -InSameShell:$false -InSameGroup:$false
		Opens every terminal tab in its own new window.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject" -FocusTab "1"
		Opens ExampleProject terminals and focuses the second tab (index 1).

	.EXAMPLE
		Open-ProjectTerminals -Project "Server"
		Opens Server terminals with a default PowerShell tab and a WSL tab.
		# Config: Paths = @("DEFAULT", "WSL")

	.EXAMPLE
		# Custom path entry in configuration:
		# @{ Name = "MyProject"; BasePath = "Projects.MyProject"; Paths = @("API", @{ Key = "Logs"; Path = "C:\Logs" }) }
		# Opens the API tab from PathTemplates and a "Logs" tab at C:\Logs.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject" -Force
		Opens ExampleProject terminals even if they are already open, bypassing idempotency checks.

	.EXAMPLE
		Open-ProjectTerminals -Project "ExampleProject", "AnotherProject" -Force -InSameShell:$false
		Forces opening both ExampleProject and AnotherProject projects in new windows, even if tabs already exist.
	#>
	[CmdletBinding()]
	param (
		[Parameter()]
		[string[]]$Project,

		[Parameter()]
		[switch]$InvokeOnefetch = $true,

		[Parameter()]
		[switch]$InSameShell = $false,

		[Parameter()]
		[switch]$InSameGroup = $true,

		[Parameter()]
		[string]$FocusTab = "0",

		[Parameter()]
		[switch]$Force = $false
	)

	# Auto-detect: if only one Windows Terminal window is open, InSameShell was
	# not explicitly specified, and no project tabs are already open, use the
	# same window so tabs join the existing instance
	$projectTerminals = @(Get-ConfigSetting -Path 'ProjectTerminals' -Default @())
	if (-not $PSBoundParameters.ContainsKey('InSameShell')) {
		$allWtWindows = @(Get-WindowsTerminalWindow)
		if ($allWtWindows.Count -eq 1) {
			# Build a regex that matches any known project tab title (e.g. "WinuX.Root")
			$projectNames = @($projectTerminals.Name)
			$hasProjectTabs = $false

			if ($projectNames.Count -gt 0) {
				$escapedNames = $projectNames | ForEach-Object { [regex]::Escape($_) }
				$projectTabPattern = "^($($escapedNames -join '|'))\."
				$wtHandle = $allWtWindows[0].Handle

				# Preferred path: read all tab titles through UI Automation - no focus
				# stealing, no Ctrl+Tab cycling, no navigate-back pass.
				$tabTitles = Get-WindowsTerminalTabTitles -WindowHandle $wtHandle

				if ($null -ne $tabTitles) {
					foreach ($tabTitle in $tabTitles) {
						if ($tabTitle -match $projectTabPattern) {
							$hasProjectTabs = $true
							break
						}
					}
				}
				else {
					# Legacy fallback (UIA unavailable): cycle tabs with Ctrl+Tab and
					# navigate back to the starting tab afterwards.
					Add-Type -AssemblyName System.Windows.Forms
					[void](Set-WindowForeground -Handle $wtHandle)
					Start-Sleep -Milliseconds 50

					$startWindow = Get-WindowsTerminalWindow |
						Where-Object { $_.Handle -eq $wtHandle }
					$startingTitle = if ($startWindow) { $startWindow.Title } else { $null }

					if ($startingTitle) {
						$checkedTitles = @($startingTitle)

						if ($startingTitle -match $projectTabPattern) {
							$hasProjectTabs = $true
						}

						if (-not $hasProjectTabs) {
							$maxTabs = 20
							for ($i = 0; $i -lt $maxTabs; $i++) {
								Send-TerminalKeys "^{TAB}"
								Start-Sleep -Milliseconds 10

								$currentWindow = Get-WindowsTerminalWindow |
									Where-Object { $_.Handle -eq $wtHandle }
								$currentTitle = if ($currentWindow) { $currentWindow.Title } else { $null }

								if (-not $currentTitle -or $checkedTitles -contains $currentTitle) { break }
								$checkedTitles += $currentTitle

								if ($currentTitle -match $projectTabPattern) {
									$hasProjectTabs = $true
									break
								}
							}
						}

						# Navigate back to the starting tab if we moved away
						if ($checkedTitles.Count -gt 1) {
							for ($i = 0; $i -lt 20; $i++) {
								$currentWindow = Get-WindowsTerminalWindow |
									Where-Object { $_.Handle -eq $wtHandle }
								$currentTitle = if ($currentWindow) { $currentWindow.Title } else { $null }
								if ($currentTitle -eq $startingTitle) { break }
								Send-TerminalKeys "^{TAB}"
								Start-Sleep -Milliseconds 10
							}
						}
					}
				}
			}

			if (-not $hasProjectTabs) {
				$InSameShell = [switch]::new($true)
			}
		}
	}

	# Handle origin tab naming for later focus
	# The caller's tab is renamed to a unique marker so it can be selected by title once the project
	# tabs are open; its own title is kept and put back at the end.
	$originTabName = $null
	$originalTabTitle = $null
	if ($FocusTab -eq "origin" -and $InSameShell -and $InSameGroup) {
		$originalTabTitle = $host.UI.RawUI.WindowTitle
		$originTabName = "OriginTab_$(Get-Random -Minimum 10000 -Maximum 99999)"
		$host.UI.RawUI.WindowTitle = $originTabName
	}

	$resolveParams = @{
		InputObject             = $Project
		OptionList              = $projectTerminals.Name
		OptionGroups            = @(Get-ConfigSetting -Path 'MenuGroups.ProjectTerminals' -Default @())
		MenuTitle               = "[Available Project Terminals]"
		AllowMultipleSelections = $true
	}

	$terminals = Resolve-Selection @resolveParams

	# Prefer the exact caller WT window when available. Window ID 0 can resolve to
	# a different existing window, while WT_WINDOW_ID points to the current window.
	$callerWindowId = if ($env:WT_WINDOW_ID) { $env:WT_WINDOW_ID } else { "0" }

	# Determine window ID strategy based on InSameShell and InSameGroup
	# InSameShell + InSameGroup   => all tabs in current caller window
	# InSameShell + !InSameGroup  => each project in its own new window (GUID per project)
	# !InSameShell + InSameGroup  => all projects in one new window (single GUID for all)
	# !InSameShell + !InSameGroup => every tab in its own new window (GUID per tab)
	$sharedWindowId = $null
	if ($InSameShell -and $InSameGroup) {
		$sharedWindowId = $callerWindowId
	}
	elseif (-not $InSameShell -and $InSameGroup) {
		$sharedWindowId = [guid]::NewGuid().ToString()
	}
	# Other cases are handled per-project or per-tab inside the loop

	# Tabs that go into this shell's own window are focused through UI Automation afterwards (see
	# the focus step at the end), which needs that window's handle. It is resolved NOW, before any
	# tab opens: Resolve-HostingTerminalTab tells this shell's window apart from other windows of
	# the same Windows Terminal process by a title probe, which only works while this shell's tab is
	# the active one. Once the project tabs open, the last of them is active and has a fixed title,
	# so a lookup then could only guess.
	$hostingTerminal = $null
	if ($FocusTab -and $sharedWindowId -and $sharedWindowId -eq $callerWindowId -and
		(Get-Command Resolve-HostingTerminalTab -ErrorAction SilentlyContinue)) {
		$hostingTerminal = Resolve-HostingTerminalTab
	}

	# Every wt spawn of the run, in order. Nothing is spawned inside the project loop: the focus has
	# to ride on the LAST spawn into the focus window (see the focus step at the end), and which
	# spawn that is is known only once every project has been read. Entries are Pwsh (one batched
	# Open-Terminal call), WSL (one Open-WSLTab call) and Done (a project's success line, printed
	# once its spawns are out).
	$spawnPlan = [System.Collections.Generic.List[object]]::new()

	# The titles of the tabs this call opens in the focus window ($sharedWindowId), in tab order -
	# what a numeric -FocusTab counts over.
	$focusWindowTabs = [System.Collections.Generic.List[string]]::new()

	# Whether a tab's command should end in "; Invoke-Onefetch".
	#
	# The terminal greeting cannot cover these tabs, and no configuration can make it: a tab is
	# spawned as `pwsh -NoExit -EncodedCommand <Set-Location ...>`, and PowerShell runs the profile
	# BEFORE the encoded command - so the greeting tests whatever directory Windows Terminal
	# started the tab in, not the project it is about to move to. Appending the call after
	# Set-Location is the only point at which the tab is standing in the repository.
	#
	# It goes through Invoke-Onefetch rather than the bare binary so the panel obeys the same
	# TerminalGreeting.Onefetch settings everywhere - Enabled, Arguments, and the silent skip
	# outside a repository - instead of project tabs having a second, unconfigurable answer.
	#
	# Two switches, because they answer different questions. -InvokeOnefetch is per call and wins
	# when it is passed; TerminalGreeting.Onefetch.InProjectTerminals is the standing preference
	# for people who want the panel on `c` but not in every project tab.
	$inProjectTerminals = Get-ConfigSetting -Path 'TerminalGreeting.Onefetch.InProjectTerminals'
	$appendOnefetch = if ($PSBoundParameters.ContainsKey("InvokeOnefetch")) {
		[bool]$InvokeOnefetch
	}
	elseif ($null -ne $inProjectTerminals) {
		[bool]$inProjectTerminals
	}
	else {
		$true
	}

	if (-not $appendOnefetch) {
		Write-LogDebug "[Open-ProjectTerminals] not appending Invoke-Onefetch to the tab commands"
	}

	foreach ($terminal in $terminals) {
		try {
			$mapping = $projectTerminals | Where-Object { $_.Name -eq $terminal }

			if (-not $mapping) {
				Write-LogError "Error: Project [$terminal] not found in configuration!"
				continue
			}

			# Resolve-ProjectTerminalTab is the single reader of the entry shapes Paths accepts,
			# shared with Run-Project so the two flows can never disagree about what a tab is.
			$tabs = @($mapping.Paths | ForEach-Object { Resolve-ProjectTerminalTab -ProjectName $terminal -PathEntry $_ })
			$expectedTabNames = @($tabs.Title)

			Write-LogStep "Opening [$terminal] project terminals..."

			$tabCheckResult = Test-TerminalTabsAlreadyOpen -ExpectedTabNames $expectedTabNames -ProjectName $terminal
			if ($tabCheckResult.AllOpen -and -not $Force) {
				continue
			}

			# Determine which tabs still need to be opened
			$alreadyOpenTabs = @($tabCheckResult.FoundTabs)
			$hasPartialTabs = $alreadyOpenTabs.Count -gt 0

			# Determine the window ID for this project
			# When some tabs already exist in the current window, open missing tabs
			# in the caller window so they join the existing ones
			# Exception: when Force is specified, ignore partial tabs and use configured window strategy
			$projectWindowId = if ($hasPartialTabs -and -not $Force) {
				$callerWindowId
			}
			elseif ($sharedWindowId) {
				$sharedWindowId
			}
			elseif ($InSameShell -and -not $InSameGroup) {
				# Each project gets its own new window
				[guid]::NewGuid().ToString()
			}
			else {
				# !InSameShell + !InSameGroup => new GUID per tab (handled below)
				$null
			}

			# Batch consecutive pwsh tabs into ONE Open-Terminal call, which chains them into a
			# single ordered wt invocation - the old one-spawn-per-tab pattern paid a process
			# spawn + 25ms sleep per tab and still had no cross-spawn ordering guarantee.
			# WSL tabs use a different WT profile and are spawned directly; they flush the
			# batch first so the on-screen tab order matches the configured order.
			$pendingTabCommands = [System.Collections.Generic.List[string]]::new()
			$pendingTabTitles = [System.Collections.Generic.List[string]]::new()

			$flushPendingTabs = {
				if ($pendingTabCommands.Count -eq 0) { return }
				$batchWindowId = if ($projectWindowId) { $projectWindowId } else { [guid]::NewGuid().ToString() }
				$spawnPlan.Add([pscustomobject]@{
						Kind          = 'Pwsh'
						Project       = $terminal
						WindowId      = $batchWindowId
						Commands      = $pendingTabCommands.ToArray()
						Titles        = $pendingTabTitles.ToArray()
						FocusTabIndex = -1
					})
				if ($sharedWindowId -and $batchWindowId -eq $sharedWindowId) {
					$focusWindowTabs.AddRange([string[]]$pendingTabTitles.ToArray())
				}
				$pendingTabCommands.Clear()
				$pendingTabTitles.Clear()
			}

			$queueTab = {
				param([string]$TabCommand, [string]$TabTitle)
				$pendingTabCommands.Add($TabCommand)
				$pendingTabTitles.Add($TabTitle)
				# Without a shared project window every tab gets its OWN window - flush each
				# immediately so every batch mints its own window GUID.
				if (-not $projectWindowId) { & $flushPendingTabs }
			}

			# Iterate through each tab and open it sequentially to preserve order. The entry
			# shapes Paths accepts are read once, above, by Resolve-ProjectTerminalTab - what
			# is left here is what to DO with each kind of tab.
			foreach ($tab in $tabs) {
				$tabName = $tab.Title

				# Skip tabs that are already open (unless Force is specified)
				if ($Force -eq $false -and $alreadyOpenTabs -contains $tabName) {
					Write-LogWarning "  Skipping [$tabName] (already open)" -NoLeadingNewline
					continue
				}

				# A WSL tab runs on the distribution's own Windows Terminal profile, so it cannot
				# ride the pwsh batch - it is spawned on its own by Open-WSLTab.
				if ($tab.Kind -eq "WSL") {
					if (-not $tab.Distribution) {
						Write-LogWarning "  Skipping [$tabName] (DefaultWSLDistribution not configured)" -NoLeadingNewline
						continue
					}

					try {
						# Preserve on-screen ordering: everything queued so far must exist
						# before the WSL tab is spawned.
						& $flushPendingTabs

						$wslWindowId = if ($projectWindowId) { $projectWindowId } else { [guid]::NewGuid().ToString() }
						$spawnPlan.Add([pscustomobject]@{
								Kind          = 'WSL'
								Project       = $terminal
								WindowId      = $wslWindowId
								Distribution  = $tab.Distribution
								Path          = $tab.Path
								Title         = $tabName
								FocusTabIndex = -1
							})
						if ($sharedWindowId -and $wslWindowId -eq $sharedWindowId) {
							$focusWindowTabs.Add($tabName)
						}
					}
					catch {
						Write-LogError "Error opening WSL tab: [$_]" -NoLeadingNewline
					}

					continue
				}

				try {
					# A "Default" tab is queued with an empty command, which lands it in the
					# shell's own starting directory with no Set-Location in front of it.
					$cmd = ""
					if ($tab.Kind -eq "Path") {
						$cmd = "Set-Location -Path '$($tab.Path)'"
						if ($appendOnefetch) { $cmd += "; Invoke-Onefetch" }
					}

					& $queueTab $cmd $tabName
				}
				catch {
					Write-LogError "Error opening [$tabName] tab: [$_]" -NoLeadingNewline
				}
			}

			# Queue whatever is still pending for this project as one wt invocation.
			& $flushPendingTabs

			$spawnPlan.Add([pscustomobject]@{ Kind = 'Done'; Project = $terminal })
		}
		catch {
			Write-LogError "Error: $($_.Exception.Message)" -BlankLineAfter
		}
	}

	# Work out which tab to focus. A numeric -FocusTab is a position in the target window's tab strip.
	# A new window this call creates holds exactly the tabs this call opens there, in order, so its
	# positions are known up front and the focus rides on the last spawn into that window
	# (`focus-tab -t <n>` at the end of that same wt invocation). The caller's own window already
	# holds tabs of its own - "0" there is the tab the command was typed in, which is where a
	# workspace returns to - so there the target is selected through UI Automation once the tabs
	# have landed (see below): a named tab by its title, a position by its index.
	$focusIsOwnWindow = [bool]($sharedWindowId -and $sharedWindowId -eq $callerWindowId)
	$focusTargetTitle = $null
	$focusTargetIndex = -1

	if ($FocusTab -and $sharedWindowId -and $focusWindowTabs.Count -gt 0) {
		if ($FocusTab -eq "origin") {
			if ($focusIsOwnWindow -and $originTabName) {
				$focusTargetTitle = $originTabName
			}
		}
		elseif ($FocusTab -match '^\d+$') {
			$position = [int]$FocusTab
			if ($focusIsOwnWindow -or $position -lt $focusWindowTabs.Count) {
				$focusTargetIndex = $position
			}
		}
		elseif ($focusWindowTabs.Contains($FocusTab)) {
			$focusTargetTitle = $FocusTab
			if (-not $focusIsOwnWindow) {
				$focusTargetIndex = $focusWindowTabs.IndexOf($FocusTab)
			}
		}

		if (-not $focusTargetTitle -and $focusTargetIndex -lt 0) {
			Write-LogWarning "Warning: Tab [$FocusTab] not found in opened tabs!"
		}
	}

	if (-not $focusIsOwnWindow -and $focusTargetIndex -ge 0) {
		for ($i = $spawnPlan.Count - 1; $i -ge 0; $i--) {
			if ($spawnPlan[$i].Kind -ne 'Done' -and $spawnPlan[$i].WindowId -eq $sharedWindowId) {
				$spawnPlan[$i].FocusTabIndex = $focusTargetIndex
				break
			}
		}
	}

	# Spawn everything, in the order it was queued.
	foreach ($spawn in $spawnPlan) {
		try {
			switch ($spawn.Kind) {
				'Pwsh' {
					$terminalParams = @{
						Command       = $spawn.Commands
						WindowId      = $spawn.WindowId
						TabTitles     = $spawn.Titles
						FocusTabIndex = $spawn.FocusTabIndex
					}
					Open-Terminal @terminalParams
					# Small settle between separate wt invocations targeting the same window
					# (one per batch, not per tab).
					Start-Sleep -Milliseconds 25
				}
				'WSL' {
					$wslParams = @{
						Distribution  = $spawn.Distribution
						Path          = $spawn.Path
						TabTitle      = $spawn.Title
						WindowId      = $spawn.WindowId
						FocusTabIndex = $spawn.FocusTabIndex
						Quiet         = $true
					}
					Open-WSLTab @wslParams
				}
				'Done' {
					Write-LogSuccess "Project [$($spawn.Project)] terminals opened!"
				}
			}
		}
		catch {
			Write-LogError "Error opening [$($spawn.Project)] tabs: [$_]" -NoLeadingNewline
		}
	}

	# The caller's own window: select the target through UI Automation once every tab this call
	# opened there is in the tab strip. The window was resolved before the tabs opened; only an
	# identified window is used, because selecting a tab in a guessed window could act on another
	# terminal window. Nothing here falls back to a separate `wt focus-tab` call: it can reach
	# Windows Terminal before the tabs it follows, after which every new tab activates itself and
	# the last one stays active.
	if ($focusIsOwnWindow -and ($focusTargetTitle -or $focusTargetIndex -ge 0)) {
		$focusedThroughUia = $false
		$selectParams = @{ WindowHandle = $null }
		if ($focusTargetTitle) { $selectParams.TabTitle = $focusTargetTitle } else { $selectParams.TabIndex = $focusTargetIndex }

		if ($hostingTerminal -and $hostingTerminal.Exact) {
			# Normally met within a few polls; the budget only bounds a tab that never appears.
			$tabStrip = @{ Readable = $true }
			[void](Wait-Until -TimeoutMs 3000 -PollIntervalMs 50 -Condition {
					$liveTabTitles = Get-WindowsTerminalTabTitles -WindowHandle $hostingTerminal.Handle
					if ($null -eq $liveTabTitles) {
						$tabStrip.Readable = $false
						return $true
					}
					@($focusWindowTabs | Where-Object { $liveTabTitles -notcontains $_ }).Count -eq 0
				})

			if ($tabStrip.Readable) {
				$selectParams.WindowHandle = $hostingTerminal.Handle
				$focusedThroughUia = Select-WindowsTerminalTab @selectParams
			}
		}

		if (-not $focusedThroughUia) {
			Write-LogDebug "Could not select tab [$FocusTab] in this shell's window - the last opened tab stays active"
		}
	}

	# The marker has done its job (the select above is the only reader): give the caller's tab its
	# own title back.
	if ($originTabName -and $null -ne $originalTabTitle) {
		$host.UI.RawUI.WindowTitle = $originalTabTitle
	}
}
