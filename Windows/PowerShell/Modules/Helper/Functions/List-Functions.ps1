function List-Functions {
	<#
    .SYNOPSIS
        List all PowerShell functions from the docsify documentation with optional filtering.

    .DESCRIPTION
        Parses the per-module documentation pages under docs/winux/modules/*.md - plus the fork-owned
        Custom area pages under docs/custom/*.md, when present - to extract function names,
        signatures, and descriptions. Each function is documented as a man-style entry whose
        machine-readable summary is the contiguous block of "- **Key:** value" bullets directly beneath
        its "## [FunctionName](source-url)" heading. Supports filtering by category (module), specific
        functions, or finding documentation discrepancies against the loaded session functions.

    .PARAMETER Category
        Filter to specific module category (e.g., 'Application', 'System').

    .PARAMETER Function
        Filter to specific function names.

    .PARAMETER ListDiscrepancies
        Show functions with mismatches between the documentation and actual loaded code.

    .PARAMETER Quiet
        Used with -ListDiscrepancies. Suppresses the "no discrepancies" success message, so
        output appears only when a discrepancy exists - used by the profile startup check.

    .EXAMPLE
        List-Functions -Category "System"
        List-Functions -Function "Open-Browser", "Set-Wallpaper"
        List-Functions -ListDiscrepancies
    #>
	[CmdletBinding(DefaultParameterSetName = 'ListAll')]
	param (
		[Parameter(Mandatory = $false, ParameterSetName = 'ByCategory')]
		[string[]]$Category,

		[Parameter(Mandatory = $false, ParameterSetName = 'ByFunction')]
		[string[]]$Function,

		[Parameter(Mandatory = $false, ParameterSetName = 'DiscrepancyCheck')]
		[switch]$ListDiscrepancies,

		[Parameter(Mandatory = $false, ParameterSetName = 'DiscrepancyCheck')]
		[switch]$Quiet
	)

	try {
		$projectRoot = $MachineSpecificPaths.Projects.Self.Root
		$docsRoot = $MachineSpecificPaths.Projects.Self.Docs
		if (-not $docsRoot) {
			$docsRoot = Join-Path -Path $projectRoot -ChildPath 'docs'
		}
		# WinuX's pages live in its own docs folder (docs/winux); the Custom area stays at the
		# site root (docs/custom), since it belongs to the fork, not to an upstream.
		$modulesDocsPath = Join-Path -Path $docsRoot -ChildPath 'winux\modules'

		if (-not (Test-Path -Path $modulesDocsPath -PathType Container)) {
			throw "Documentation modules folder not found. Looked for it at: $modulesDocsPath"
		}

		$docFiles = Get-ChildItem -Path $modulesDocsPath -Filter '*.md' -File | Sort-Object Name
		if (-not $docFiles) {
			throw "No module documentation pages (*.md) found in: $modulesDocsPath"
		}

		# Fork-owned Custom area pages (docs/custom/<module>.md) document fork-local functions
		# in the same man-style format; include them so Custom functions face the same
		# discrepancy checks. README.md is the area's landing page/template, not a module page.
		#
		# The sovereign area holds more than functions - Agent Skills and prose guides live there
		# too - and the "## [Name](url)" shape alone cannot tell them apart, so a skills entry
		# used to be harvested as a function and reported as an undocumented one. Each page
		# therefore declares its own contract (Get-DocsReferenceMarker) and only the pages this
		# engine claims as its function reference are parsed. A page belonging to another engine,
		# or to no function contract at all, is simply not this listing's business.
		$customDocsPath = Join-Path -Path $docsRoot -ChildPath 'custom'
		if (Test-Path -Path $customDocsPath -PathType Container) {
			$docFiles += @(Get-ChildItem -Path $customDocsPath -Filter '*.md' -File |
					Where-Object { $_.Name -ne 'README.md' } |
					Where-Object {
						$marker = Get-DocsReferenceMarker -Path $_.FullName
						$marker -and $marker.Kind -eq 'functions' -and $marker.Namespace -eq 'windows/Custom'
					} | Sort-Object Name)
		}
	}
	catch {
		Write-Error "Failed to locate the documentation. Please ensure docs/winux/modules/*.md exists. Error: $_"
		return
	}

	# --- Data Parsing ---
	# Iterate each module page. Category = module name derived from the file name (application.md -> Application).
	# A function starts at a "## [Name](url)" heading; its fields are the contiguous "- **Key:** value" bullets
	# immediately beneath it (an optional run of blank lines is allowed between the heading and the first bullet).
	# The block ends at the first blank line or non-bullet line after the bullets begin, so any extended human
	# prose below is ignored by the parser.
	$moduleCategories = [ordered]@{}
	$functionToCategoryMap = @{} # Reverse lookup for finding a function's category
	$textInfo = (Get-Culture).TextInfo

	foreach ($docFile in $docFiles) {
		$currentCategory = $textInfo.ToTitleCase($docFile.BaseName)
		if (-not $moduleCategories.Contains($currentCategory)) {
			$moduleCategories[$currentCategory] = [ordered]@{}
		}

		$currentFunctionName = $null
		$blockState = 'none' # none | pending (after heading, before first bullet) | bullets (collecting) | done

		foreach ($line in (Get-Content -Path $docFile.FullName)) {
			if ($line -match '^##\s+\[(?<FunctionName>[\w-]+)\]\(') {
				$currentFunctionName = $matches['FunctionName']
				if (-not $moduleCategories[$currentCategory].Contains($currentFunctionName)) {
					$moduleCategories[$currentCategory][$currentFunctionName] = [ordered]@{}
					$functionToCategoryMap[$currentFunctionName] = $currentCategory
				}
				$blockState = 'pending'
				continue
			}

			if ($currentFunctionName -and ($blockState -eq 'pending' -or $blockState -eq 'bullets')) {
				if ($line -match '^\s*-\s*\*\*(?<Key>[^*:]+):\*\*\s*(?<Value>.*)$') {
					$key = $matches['Key'].Trim()
					$value = ($matches['Value'].Trim() -replace '`', '')
					$moduleCategories[$currentCategory][$currentFunctionName][$key] = $value
					$blockState = 'bullets'
				}
				elseif ($line.Trim() -eq '') {
					if ($blockState -eq 'bullets') { $blockState = 'done' }
					# while 'pending', blank lines between heading and first bullet are tolerated
				}
				else {
					# First non-bullet, non-blank line: extended prose begins; stop collecting fields.
					$blockState = 'done'
				}
			}
		}
	}

	$documentedFunctions = ($moduleCategories.GetEnumerator() | Where-Object { $_.Value.Count -gt 0 } | ForEach-Object { $_.Value.Keys }) | Sort-Object

	$modulesPath = $MachineSpecificPaths.Projects.Self.Modules
	$loadedFunctions = @()

	if (Test-Path -Path $modulesPath) {
		$modulesFolders = Get-ChildItem -Path $modulesPath -Directory
		foreach ($moduleFolder in $modulesFolders) {
			$moduleName = $moduleFolder.Name
			$moduleScript = Join-Path -Path $moduleFolder.FullName -ChildPath "$moduleName.psm1"

			if (Test-Path -Path $moduleScript) {
				$moduleFunctions = Get-Command -Module $moduleName -CommandType Function -ErrorAction SilentlyContinue
				if ($moduleFunctions) {
					$loadedFunctions += $moduleFunctions.Name
				}
			}
		}
	}

	if (-not $loadedFunctions) {
		$loadedFunctions = @()
	}
 else {
		$loadedFunctions = $loadedFunctions | Sort-Object -Unique
	}

	if (-not $documentedFunctions) {
		$documentedFunctions = @()
	}

	$exclusions = @(Get-ConfigSetting -Path 'FunctionDiscrepancyExclusions' -Default @())
	$listFunctionsColors = Get-ConfigSetting -Path 'ListFunctionsColors' -Default @{}

	# Exclusions apply in BOTH directions. A name on the list is not an exported module function
	# at all, so it can surface either way: documented but never exported (Install-Bootstrap, a
	# standalone script), or present in the session but nowhere in the docs. The second case is
	# what the profile chain produces. Reload-PowerShellProfile dot-sources that chain from inside
	# the System module, and PowerShell stamps the DEFINING module onto every function created
	# during the call - even one declared global: - so a profile-defined helper reports an empty
	# ModuleName in a fresh session and 'System' after a reload, at which point it starts looking
	# like an undocumented System export.
	$comparison = Compare-Object -ReferenceObject $documentedFunctions -DifferenceObject $loadedFunctions -PassThru
	# $loadedFunctions is built per module, via Get-Command -Module, which cannot see a function
	# the profile has redefined in global scope: the global copy carries no module attribution, so
	# it shadows the module's export and the module stops reporting it. That is what the profile
	# does to Initialize-OhMyPosh, Resolve-OhMyPoshTheme and Test-PowerPlan - it dot-sources their files so the prompt and
	# the power-plan check land in the caller's scope - and it made both look absent from a session
	# that had them loaded the whole time. A documented name is therefore only missing when it does
	# not resolve AT ALL; a genuinely absent function still fails, because nothing answers for it.
	$missingFromSession = $comparison | Where-Object { $_.SideIndicator -eq '<=' } |
		Where-Object { $_ -notin $exclusions } |
		Where-Object { -not (Get-Command -Name $_ -CommandType Function -ErrorAction SilentlyContinue) }
	$missingFromDocs = $comparison | Where-Object { $_.SideIndicator -eq '=>' } | Where-Object { $_ -notin $exclusions }

	$discrepancyMessages = @()
	if ($missingFromSession.Count -gt 0 -or $missingFromDocs.Count -gt 0) {
		$discrepancyMessages += Create-CenteredBorder -Title "Discrepancy Report"
		if ($missingFromSession.Count -gt 0) {
			$discrepancyMessages += "`n=> The following function(s) are in the documentation but NOT loaded in the session =>`n"
			$missingFromSession | ForEach-Object { $discrepancyMessages += "    $_" }
		}
		if ($missingFromDocs.Count -gt 0) {
			$discrepancyMessages += "`n=> The following function(s) are loaded in the session but NOT in the documentation =>`n"
			$missingFromDocs | ForEach-Object { $discrepancyMessages += "    $_" }
		}
	}

	if ($PSCmdlet.ParameterSetName -eq 'DiscrepancyCheck') {
		if ($discrepancyMessages.Count -gt 0) {
			$discrepancyMessages | ForEach-Object { Write-Host -ForegroundColor $listFunctionsColors.DiscrepancyError $_ }
		}
		elseif (-not $Quiet) {
			# -Quiet suppresses the success banner so the profile startup check stays silent
			# when there are no discrepancies (only surfaces output when something is wrong).
			Write-Host -ForegroundColor $listFunctionsColors.DiscrepancySuccess "`n=> No discrepancies found between the documentation and loaded functions!"
		}
		return
	}

	Write-Host ""

	if ($PSCmdlet.ParameterSetName -eq 'ByCategory') {
		$availableCategories = $moduleCategories.Keys | Where-Object { $moduleCategories[$_].Count -gt 0 } | Sort-Object

		$resolveParams = @{
			InputObject             = $Category
			OptionList              = $availableCategories
			MenuTitle               = "[Available Categories]"
			PromptMessage           = "Enter category(s) to list by number or name"
			AllowMultipleSelections = $true
		}

		$resolvedCategories = Resolve-Selection @resolveParams

		if ($resolvedCategories) {
			foreach ($cat in $resolvedCategories) {
				$functions = $moduleCategories[$cat]
				Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder -Title $cat)
				Write-Host ""
				foreach ($functionName in $functions.Keys) {
					Show-FunctionDetails -FunctionName $functionName -FunctionInfo $functions[$functionName]
				}
				Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder -Title "Function count => $($functions.Count)")
				Write-Host ""
			}
		}
	}
	elseif ($PSCmdlet.ParameterSetName -eq 'ByFunction') {
		$availableFunctions = $functionToCategoryMap.Keys | Sort-Object

		$resolveParams = @{
			InputObject             = $Function
			OptionList              = $availableFunctions
			MenuTitle               = "[Available Functions]"
			PromptMessage           = "Enter function(s) to view by number or name"
			AllowMultipleSelections = $true
		}

		$resolvedFunctions = Resolve-Selection @resolveParams

		if ($resolvedFunctions) {
			foreach ($funcName in $resolvedFunctions) {
				$categoryName = $functionToCategoryMap[$funcName]
				$functionInfo = $moduleCategories[$categoryName][$funcName]
				Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder -Title $categoryName)
				Write-Host ""
				Show-FunctionDetails -FunctionName $funcName -FunctionInfo $functionInfo
				Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder)
				Write-Host ""
			}
		}
	}
	else {
		# Default behavior: List everything
		$totalCount = ($moduleCategories.Values | ForEach-Object { $_.Count }) | Measure-Object -Sum | Select-Object -ExpandProperty Sum
		foreach ($cat in $moduleCategories.Keys) {
			$functions = $moduleCategories[$cat]
			if ($functions.Count -gt 0) {
				Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder -Title $cat)
				Write-Host ""
				foreach ($functionName in $functions.Keys) {
					Show-FunctionDetails -FunctionName $functionName -FunctionInfo $functions[$functionName]
				}
			}
		}
		Write-Host -ForegroundColor $listFunctionsColors.Border (Create-CenteredBorder -Title "Total function count => $totalCount")
		Write-Host ""

		if ($discrepancyMessages.Count -gt 0) {
			$discrepancyMessages | ForEach-Object { Write-Host -ForegroundColor $listFunctionsColors.DiscrepancyError $_ }
		}
	}
}
