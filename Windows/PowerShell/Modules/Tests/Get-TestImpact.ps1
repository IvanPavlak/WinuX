function Get-TestImpact {
	<#
	.SYNOPSIS
		Decides which test files a set of changed paths can affect - conservatively.

	.DESCRIPTION
		The selector behind Run-Tests -Changed. Its one rule is that every test a change can affect
		still runs: when it cannot prove a test is unaffected, the test runs, and when it cannot see
		who consumes a changed path, everything runs. The selection is the union of:

		1. Changed test files.
		2. Changed test fixtures (any non-test file under a test folder, e.g. Support\*.ps1,
		   MonitorFixtures.ps1, RepositoryDataSafetyFixtures.ps1): every test file that references
		   the fixture by name, transitively through fixtures that reference it. A fixture no test
		   references selects everything - its consumers cannot be seen.
		3. Changed function files (Modules\<Module>\Functions\<Name>.ps1, the Custom area included):
		   the function's own tests (<Name>*.Tests.ps1), every test file that references the
		   function, and the same for every transitive caller - a function file that references the
		   name, walked with a cycle guard (Get-TestReferenceMap reads the references).
		4. The runtime impact map, when given: every test file that executed a changed function file.
		5. The Infrastructure tests, for documentation (*.md), module manifests (which also select
		   that module's tests), function files that were added or removed, ContractBaseline.json,
		   and every path outside the PowerShell tree (the Infrastructure tests are the ones that
		   read the repository outside it: shared root files, the upstream manifest, docs links).
		6. What names a data file: for a changed file no rule above owns (the profile, Upstream.conf,
		   window layouts, module Data\ files, a module-root script no loader runs, any payload outside
		   the PowerShell tree, AI\Hooks), every test, fixture and function file whose text names it -
		   its file name, its base name, or a folder it sits in (the top folder, outside the
		   PowerShell tree) - as a whole word: anywhere in a test, outside comments in a function or
		   fixture. A naming function is walked like a changed one, and a word a tenth of the files
		   contain is dropped as too common to identify the file. Inside the PowerShell tree a file nothing names runs everything; outside it,
		   only the Infrastructure tests, since no test reads those files from the real tree.
		7. Configuration.psd1 by key: the tests that name the file (they read the real one), plus
		   everything that names a top-level key whose value changed (Get-ConfigurationKeyChanges,
		   against -BaseContent), walked like (6). The harness loads this file into every worker, so
		   a changed key that a cross-cutting file names - the harness, a *.psm1 loader, a script a
		   loader runs, the Logging module - runs everything, as does a version that does not parse or
		   a change with no base version to compare. Configuration.local.psd1 is never loaded by the
		   harness: only what names it runs.
		8. The full suite, for what analysis cannot see the consumers of: the harness and its helper
		   scripts, RequiredPesterVersion.txt, any *.psm1 loader and the module-root scripts a loader
		   runs, the Logging module (which every test mocks), *.cs sources, anything under AI\ except
		   the agent prose in AI\Context and AI\Instructions and the hooks in AI\Hooks, and a data
		   file inside the PowerShell tree that nothing names.

		A plain script beside Invoke-TestSuite, for the same reason as its other helpers.

	.PARAMETER ChangedPaths
		Repository-relative paths, as Get-ChangedPaths returns them.

	.PARAMETER AddedPaths
		The subset of ChangedPaths that are new.

	.PARAMETER DeletedPaths
		The subset of ChangedPaths that no longer exist.

	.PARAMETER RepositoryRoot
		The repository's top level.

	.PARAMETER PowerShellRoot
		The folder holding Configuration.psd1 and Modules\.

	.PARAMETER TestFiles
		Every test file a full run would discover (full paths). Only these can be selected.

	.PARAMETER CachePath
		The reference-map cache (Results\dependency-map.json).

	.PARAMETER ImpactMap
		Optional runtime map: function file path relative to PowerShellRoot -> the test file paths
		(same base) that executed it.

	.PARAMETER BaseContent
		The base version's text of changed files the selector compares key by key, by
		repository-relative path (forward slashes). Only Configuration.psd1 is read; without its
		entry a change to it runs everything.

	.PARAMETER HeadContent
		The new version's text by the same keys, in place of the working tree's file - for replaying
		a past commit. Run-Tests never passes it.

	.OUTPUTS
		[pscustomobject] FullSuite (bool), FullSuiteReasons (string[]), Files (ordered hashtable:
		full path -> string[] reasons), Notes (string[]).

	.EXAMPLE
		Get-TestImpact -ChangedPaths $changes.Paths -RepositoryRoot $changes.Root -PowerShellRoot $psRoot -TestFiles $all
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[string[]]$ChangedPaths,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$AddedPaths = @(),

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$DeletedPaths = @(),

		[Parameter(Mandatory = $true)]
		[string]$RepositoryRoot,

		[Parameter(Mandatory = $true)]
		[string]$PowerShellRoot,

		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[string[]]$TestFiles,

		[Parameter()]
		[string]$CachePath,

		[Parameter()]
		[AllowNull()]
		[hashtable]$ImpactMap,

		[Parameter()]
		[AllowNull()]
		[hashtable]$BaseContent,

		[Parameter()]
		[AllowNull()]
		[hashtable]$HeadContent
	)

	$ignoreCase = [StringComparer]::OrdinalIgnoreCase
	$normalize = { param([string]$Value) ($Value -replace '\\', '/').Trim('/') }
	$repositoryRoot = (& $normalize $RepositoryRoot)
	$powerShellRoot = (& $normalize $PowerShellRoot)
	$prefix = ''
	if ($powerShellRoot.StartsWith($repositoryRoot, [StringComparison]::OrdinalIgnoreCase)) {
		$prefix = $powerShellRoot.Substring($repositoryRoot.Length).Trim('/')
	}
	$toRelative = {
		param([string]$FullPath)
		$value = & $normalize $FullPath
		if ($value.StartsWith($powerShellRoot, [StringComparison]::OrdinalIgnoreCase)) { $value = $value.Substring($powerShellRoot.Length).Trim('/') }
		$value
	}

	$modulesRoot = Join-Path -Path $PowerShellRoot -ChildPath 'Modules'
	$customRoot = Join-Path -Path $modulesRoot -ChildPath 'Custom'
	$testsRoot = Join-Path -Path $modulesRoot -ChildPath 'Tests\Modules'

	# --- What exists: function files, test files, fixtures, cross-cutting files ---

	$functionFiles = [System.Collections.Generic.List[string]]::new()
	$loaderFiles = [System.Collections.Generic.List[string]]::new()
	$moduleRootScripts = [System.Collections.Generic.List[string]]::new()
	foreach ($moduleDirectory in @(Get-ChildItem -LiteralPath $modulesRoot -Directory -ErrorAction SilentlyContinue)) {
		$functionsDirectory = Join-Path $moduleDirectory.FullName 'Functions'
		if (Test-Path -LiteralPath $functionsDirectory) {
			foreach ($file in @(Get-ChildItem -LiteralPath $functionsDirectory -Filter '*.ps1' -File)) { $functionFiles.Add($file.FullName) }
		}
		foreach ($file in @(Get-ChildItem -LiteralPath $moduleDirectory.FullName -File -ErrorAction SilentlyContinue)) {
			if ($file.Name -like '*.psm1') { $loaderFiles.Add($file.FullName) }
			elseif ($file.Name -like '*.ps1') { $moduleRootScripts.Add($file.FullName) }
		}
	}
	$testAreaRoots = [System.Collections.Generic.List[string]]::new()
	if (Test-Path -LiteralPath $testsRoot) { $testAreaRoots.Add($testsRoot) }
	foreach ($customModule in @(Get-ChildItem -LiteralPath $customRoot -Directory -ErrorAction SilentlyContinue)) {
		$customFunctions = Join-Path $customModule.FullName 'Functions'
		if (Test-Path -LiteralPath $customFunctions) {
			foreach ($file in @(Get-ChildItem -LiteralPath $customFunctions -Filter '*.ps1' -File)) { $functionFiles.Add($file.FullName) }
		}
		foreach ($file in @(Get-ChildItem -LiteralPath $customModule.FullName -Filter '*.psm1' -File -ErrorAction SilentlyContinue)) { $loaderFiles.Add($file.FullName) }
		$customTests = Join-Path $customModule.FullName 'Tests'
		if (Test-Path -LiteralPath $customTests) { $testAreaRoots.Add($customTests) }
	}

	$functionNames = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	$nameOfFile = @{}
	foreach ($file in $functionFiles) {
		$name = [System.IO.Path]::GetFileNameWithoutExtension($file)
		[void]$functionNames.Add($name)
		$nameOfFile[$file] = $name
	}

	$supportFiles = @(
		foreach ($root in $testAreaRoots) {
			Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
				Where-Object { $_.Name -notlike '*.Tests.ps1' } | Select-Object -ExpandProperty FullName
		}
	)
	$supportNames = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	foreach ($file in $supportFiles) { [void]$supportNames.Add([System.IO.Path]::GetFileNameWithoutExtension($file)) }

	# A module-root script that a loader runs (Helper\Import-FunctionFiles.ps1,
	# Window\WindowModuleState.ps1) is part of every import of that module; one no loader runs
	# (Bootstrap\Install-Bootstrap.ps1) is a data file like any other. Read off the loaders'
	# tokens, so a mention in a comment does not count.
	$loadedScripts = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	if ($moduleRootScripts.Count -gt 0 -and $loaderFiles.Count -gt 0) {
		$scriptNames = @($moduleRootScripts | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) })
		$loaderReferences = Get-TestReferenceMap -Path @($loaderFiles) -Names $scriptNames -RootPath $PowerShellRoot
		foreach ($file in $loaderReferences.Keys) { foreach ($name in $loaderReferences[$file]) { [void]$loadedScripts.Add($name) } }
	}

	# Files that every test depends on: a configuration key one of them names reaches every test.
	$harnessScripts = @(Get-ChildItem -LiteralPath (Join-Path $modulesRoot 'Tests') -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
	$loggingFiles = @(Get-ChildItem -LiteralPath (Join-Path $modulesRoot 'Logging') -Recurse -Filter '*.ps1' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)
	$crossCuttingFiles = @($loaderFiles) + @($harnessScripts) + @($loggingFiles) +
	@($moduleRootScripts | Where-Object { $loadedScripts.Contains([System.IO.Path]::GetFileNameWithoutExtension($_)) })
	$crossCuttingSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($crossCuttingFiles), $ignoreCase)

	# --- Classify every changed path ---

	$selected = [ordered]@{}
	$fullSuite = [System.Collections.Generic.List[string]]::new()
	$notes = [System.Collections.Generic.List[string]]::new()
	$select = {
		param([string]$File, [string]$Reason)
		if (-not $selected.Contains($File)) { $selected[$File] = [System.Collections.Generic.List[string]]::new() }
		if (-not $selected[$File].Contains($Reason)) { $selected[$File].Add($Reason) }
	}
	$selectInfrastructure = {
		param([string]$Reason)
		foreach ($file in $TestFiles) {
			if ((& $normalize $file) -like "*/Modules/Tests/Modules/Infrastructure/*") { & $select $file $Reason }
		}
	}

	$isUnder = { param([string]$Path, [string]$Root) $Path.StartsWith(((& $normalize $Root) + '/'), [StringComparison]::OrdinalIgnoreCase) }
	$testAreaNormalized = @($testAreaRoots | ForEach-Object { & $normalize $_ })
	$addedSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($AddedPaths | ForEach-Object { & $normalize $_ }), $ignoreCase)
	$deletedSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($DeletedPaths | ForEach-Object { & $normalize $_ }), $ignoreCase)

	$changedFunctions = [ordered]@{}
	$changedSupport = [System.Collections.Generic.List[string]]::new()
	# Data files to find the namers of: path -> search terms, and whether nothing naming it runs everything.
	$namedFiles = [ordered]@{}
	$configurationChange = $null
	$addNamed = {
		param([string]$Path, [string[]]$Terms, [bool]$FullWhenUnnamed, [bool]$TestsOnly = $false)
		$namedFiles[$Path] = [pscustomobject]@{ Terms = @($Terms | Where-Object { $_ -and $_.Length -ge 3 } | Select-Object -Unique); FullWhenUnnamed = $FullWhenUnnamed; TestsOnly = $TestsOnly }
	}
	$termsOf = {
		param([string]$Leaf, [string[]]$Folders)
		@($Leaf; [System.IO.Path]::GetFileNameWithoutExtension($Leaf); $Folders)
	}

	foreach ($rawPath in $ChangedPaths) {
		$path = & $normalize $rawPath
		if (-not $path) { continue }
		$leaf = Split-Path -Path $path -Leaf
		$full = (& $normalize (Join-Path $RepositoryRoot $path))

		$inside = (-not $prefix) -or $path.StartsWith("$prefix/", [StringComparison]::OrdinalIgnoreCase)
		$inner = if ($prefix -and $inside) { $path.Substring($prefix.Length + 1) } else { $path }

		if (-not $inside) {
			# AI\Context and AI\Instructions are prose for agents; AI\Hooks is read by the repository
			# policy tests; the rest of AI\ (skills, mods, templates, settings) is read by the AI
			# module through configured paths, so its consumers cannot be traced.
			if (($path -like 'AI/Context/*' -or $path -like 'AI/Instructions/*') -and $leaf -like '*.md') { & $selectInfrastructure "documentation changed: $path"; continue }
			if ($path -like 'AI/Hooks/*') { & $addNamed $path (& $termsOf $leaf @('Hooks')) $false; continue }
			if ($path -like 'AI/*') { $fullSuite.Add("$path - the AI area is read by the AI module"); continue }
			if ($leaf -like '*.md') { & $selectInfrastructure "documentation changed: $path"; continue }
			# Everything else outside the PowerShell tree is a payload or another platform's half: no
			# test reads it from the real tree except the Infrastructure tests (shared root files,
			# the upstream manifest, docs links), plus whatever names it.
			& $selectInfrastructure "outside the PowerShell tree: $path"
			$topFolders = @($path -split '/' | Select-Object -SkipLast 1 | Select-Object -First 1)
			if ($path -like 'Windows/*') { $topFolders = @($path -split '/' | Select-Object -SkipLast 1 | Select-Object -Skip 1 -First 1) }
			& $addNamed $path (& $termsOf $leaf $topFolders) $false
			continue
		}

		$segments = @($inner -split '/')

		# The configuration files: only the tests that name them read the real ones (functions name
		# them in help and messages, and reach the values through the keys). Configuration.psd1's
		# keys are followed below; the harness never loads Configuration.local.psd1.
		if ($inner -eq 'Configuration.psd1') {
			$configurationChange = $path
			& $addNamed $path @($leaf) $false $true
			continue
		}
		if ($inner -eq 'Configuration.local.psd1') { & $addNamed $path @($leaf) $false $true; continue }
		if ($leaf -like '*.psm1') { $fullSuite.Add("$path - a module loader"); continue }
		if ($leaf -like '*.cs') { $fullSuite.Add("$path - native source"); continue }
		if ($segments.Count -ge 2 -and $segments[0] -eq 'Modules' -and $segments[1] -eq 'Logging') { $fullSuite.Add("$path - the Logging module, which every test mocks"); continue }
		if ($inner -eq 'Modules/Tests/ContractBaseline.json') {
			& $selectInfrastructure "the contract baseline changed: $path"
			& $addNamed $path (& $termsOf $leaf @()) $false
			continue
		}
		if ($segments.Count -eq 3 -and $segments[0] -eq 'Modules' -and $segments[1] -eq 'Tests' -and ($leaf -like '*.ps1' -or $leaf -eq 'RequiredPesterVersion.txt')) {
			$fullSuite.Add("$path - the test harness"); continue
		}

		# Test files and fixtures.
		$underTests = $false
		foreach ($root in $testAreaNormalized) { if (& $isUnder $full $root) { $underTests = $true } }
		if ($underTests) {
			if ($leaf -like '*.Tests.ps1') {
				$match = @($TestFiles | Where-Object { (& $normalize $_) -eq $full })
				if ($match.Count -gt 0) { & $select $match[0] 'changed' }
				elseif ($deletedSet.Contains($path)) { $notes.Add("$path was deleted - nothing to run for it") }
				continue
			}
			$changedSupport.Add([System.IO.Path]::GetFileNameWithoutExtension($leaf))
			continue
		}

		# Function files: Modules\<Module>\Functions\<Name>.ps1 and Modules\Custom\<Module>\Functions\<Name>.ps1.
		$isFunction = $leaf -like '*.ps1' -and $segments[0] -eq 'Modules' -and (
			($segments.Count -eq 4 -and $segments[2] -eq 'Functions') -or
			($segments.Count -eq 5 -and $segments[1] -eq 'Custom' -and $segments[3] -eq 'Functions'))
		if ($isFunction) {
			$name = [System.IO.Path]::GetFileNameWithoutExtension($leaf)
			$changedFunctions[$name] = $inner
			if ($addedSet.Contains($path) -or $deletedSet.Contains($path)) {
				& $selectInfrastructure "function file added or removed: $name"
			}
			continue
		}

		# Module manifests: the Infrastructure gate, plus every test of that module.
		$isManifest = $segments.Count -eq 3 -and $segments[0] -eq 'Modules' -and $leaf -eq "$($segments[1]).psd1"
		if ($isManifest) {
			& $selectInfrastructure "module manifest changed: $path"
			$moduleName = $segments[1]
			$moduleTests = if ($moduleName -eq 'Custom') {
				@($TestFiles | Where-Object { (& $normalize $_) -like "*/Modules/Custom/*/Tests/*" })
			}
			else {
				@($TestFiles | Where-Object { (& $normalize $_) -like "*/Modules/Tests/Modules/$moduleName/*" })
			}
			foreach ($file in $moduleTests) { & $select $file "its module's manifest changed ($leaf)" }
			continue
		}

		if ($leaf -like '*.md') { & $selectInfrastructure "documentation changed: $path"; continue }

		# A module-root script a loader runs is part of every import of its module.
		if ($segments.Count -eq 3 -and $segments[0] -eq 'Modules' -and $leaf -like '*.ps1' -and $loadedScripts.Contains([System.IO.Path]::GetFileNameWithoutExtension($leaf))) {
			$fullSuite.Add("$path - a script the module loader runs"); continue
		}

		# Any other file in the PowerShell tree - the profile, Upstream.conf, a window layout, a
		# module Data\ file, a module-root script no loader runs - is data: what names it runs.
		$folders = if ($segments.Count -gt 3 -and $segments[0] -eq 'Modules') { @($segments[2..($segments.Count - 2)]) } else { @() }
		& $addNamed $path (& $termsOf $leaf $folders) $true
	}

	if ($fullSuite.Count -gt 0) {
		return [pscustomobject]@{ FullSuite = $true; FullSuiteReasons = [string[]]@($fullSuite); Files = $selected; Notes = [string[]]@($notes) }
	}

	# --- Configuration.psd1: which top-level keys changed ---

	$changedKeys = @()
	if ($configurationChange) {
		$baseKey = $configurationChange
		$hasBase = $BaseContent -and $BaseContent.ContainsKey($baseKey)
		if (-not $hasBase -and -not $addedSet.Contains($configurationChange)) {
			$fullSuite.Add("$configurationChange - no base version to compare its keys with, and the harness loads it into every test")
		}
		else {
			$baseText = if ($hasBase) { [string]$BaseContent[$baseKey] } else { '' }
			$headPath = Join-Path $RepositoryRoot $configurationChange
			$headText = if ($HeadContent -and $HeadContent.ContainsKey($baseKey)) { [string]$HeadContent[$baseKey] }
			elseif (Test-Path -LiteralPath $headPath) { Get-Content -LiteralPath $headPath -Raw }
			else { '' }
			$keyChanges = Get-ConfigurationKeyChanges -BaseText $baseText -HeadText ([string]$headText)
			if ($keyChanges.Error) { $fullSuite.Add("$configurationChange - $($keyChanges.Error), so its changed keys are unknown") }
			else {
				$changedKeys = @($keyChanges.Keys)
				if ($changedKeys.Count -eq 0) { $notes.Add("$configurationChange changed no key's value (comments or layout only)") }
			}
		}
	}

	if ($fullSuite.Count -gt 0) {
		return [pscustomobject]@{ FullSuite = $true; FullSuiteReasons = [string[]]@($fullSuite); Files = $selected; Notes = [string[]]@($notes) }
	}

	# --- Who names the data files and the changed keys: whole words in the raw text ---

	$textCache = @{}
	$readText = {
		param([string]$File)
		if (-not $textCache.ContainsKey($File)) {
			$textCache[$File] = try { [System.IO.File]::ReadAllText($File) } catch { '' }
		}
		$textCache[$File]
	}
	# The same text without its comments. A function or fixture that names something only in a
	# comment does not use it, and following its callers from a comment would select far too much;
	# a test that names it in a comment costs only that one file, so tests keep the raw text.
	$codeCache = @{}
	$readCode = {
		param([string]$File)
		if (-not $codeCache.ContainsKey($File)) {
			$tokens = $null
			$errors = $null
			[void][System.Management.Automation.Language.Parser]::ParseInput((& $readText $File), [ref]$tokens, [ref]$errors)
			# Variables go too: a $startup variable does not read the Startup key.
			$skipped = @([System.Management.Automation.Language.TokenKind]::Comment, [System.Management.Automation.Language.TokenKind]::Variable, [System.Management.Automation.Language.TokenKind]::SplattedVariable)
			$codeCache[$File] = (@($tokens | Where-Object { $_.Kind -notin $skipped } | ForEach-Object { $_.Text }) -join ' ')
		}
		$codeCache[$File]
	}
	$isTestFile = [System.Collections.Generic.HashSet[string]]::new([string[]]@($TestFiles), $ignoreCase)
	$searchable = @($TestFiles) + @($supportFiles | Where-Object { $_ -like '*.ps1' }) + @($functionFiles)
	$findNamers = {
		param([string[]]$Terms, [string[]]$Files)
		if (@($Terms).Count -eq 0) { return @() }
		$alternatives = (@($Terms) | ForEach-Object { [regex]::Escape($_) }) -join '|'
		# A hyphen belongs to the word, as in a command name: the key Transcript is not named by
		# Start-Transcript, nor the folder Data by Get-Data.
		$pattern = [regex]::new("(?<![A-Za-z0-9_\-])(?:$alternatives)(?![A-Za-z0-9_\-])", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
		@($Files | Where-Object { $pattern.IsMatch((& $readText $_)) -and ($isTestFile.Contains($_) -or $pattern.IsMatch((& $readCode $_))) })
	}

	$isTest = [System.Collections.Generic.HashSet[string]]::new([string[]]@($TestFiles), $ignoreCase)
	$isSupport = [System.Collections.Generic.HashSet[string]]::new([string[]]@($supportFiles), $ignoreCase)
	$namingFunctions = [System.Collections.Generic.List[object]]::new()
	$namingSupport = [System.Collections.Generic.List[string]]::new()

	# Routes a file that names something: a test is selected, a fixture fans out to its users, a
	# function is walked like a changed one.
	$route = {
		param([string]$File, [string]$Label)
		if ($isTest.Contains($File)) { & $select $File $Label; return }
		if ($isSupport.Contains($File)) { $namingSupport.Add([System.IO.Path]::GetFileNameWithoutExtension($File)); return }
		$caller = $nameOfFile[$File]
		if ($caller) { $namingFunctions.Add([pscustomobject]@{ Name = $caller; Label = $Label }) }
	}

	foreach ($key in $changedKeys) {
		$crossCutting = @(& $findNamers @($key) @($crossCuttingFiles))
		if ($crossCutting.Count -gt 0) {
			$fullSuite.Add("$configurationChange - its key $key changed, and $(& $toRelative $crossCutting[0]) names it (every test runs through that file)")
			continue
		}
		$namers = @(& $findNamers @($key) $searchable)
		if ($namers.Count -eq 0) { $notes.Add("$configurationChange - the changed key $key is named nowhere"); continue }
		foreach ($file in $namers) { & $route $file "reads configuration key $key" }
	}

	# A word that a tenth of the files contain ("config", "settings", "Data") does not identify a
	# data file; the file name and the more specific words still do. Keys are exempt: a key that
	# many files read is a change that reaches many files.
	$genericLimit = [Math]::Max(25, [int]($searchable.Count / 10))
	foreach ($path in $namedFiles.Keys) {
		$entry = $namedFiles[$path]
		$pool = if ($entry.TestsOnly) { @($TestFiles) } else { $searchable }
		$namers = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
		foreach ($term in $entry.Terms) {
			$termNamers = @(& $findNamers @($term) $pool | Where-Object { -not $crossCuttingSet.Contains($_) })
			if ($termNamers.Count -gt $genericLimit) { $notes.Add("$path - '$term' is in $($termNamers.Count) files, too common to identify it"); continue }
			foreach ($file in $termNamers) { [void]$namers.Add($file) }
		}
		if ($namers.Count -eq 0) {
			if ($entry.FullWhenUnnamed) { $fullSuite.Add("$path - nothing names it, so its consumers cannot be seen") }
			else { $notes.Add("$path - nothing names it") }
			continue
		}
		foreach ($file in $namers) { & $route $file "names $path" }
	}

	if ($fullSuite.Count -gt 0) {
		return [pscustomobject]@{ FullSuite = $true; FullSuiteReasons = [string[]]@($fullSuite); Files = $selected; Notes = [string[]]@($notes) }
	}

	if ($changedFunctions.Count -eq 0 -and $changedSupport.Count -eq 0 -and $namingFunctions.Count -eq 0 -and $namingSupport.Count -eq 0) {
		return [pscustomobject]@{ FullSuite = $false; FullSuiteReasons = @(); Files = $selected; Notes = [string[]]@($notes) }
	}

	# --- References: who mentions which function or fixture ---

	$names = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	foreach ($name in $functionNames) { [void]$names.Add($name) }
	foreach ($name in $supportNames) { [void]$names.Add($name) }
	foreach ($name in $changedFunctions.Keys) { [void]$names.Add($name) }
	foreach ($name in $changedSupport) { [void]$names.Add($name) }

	$scanned = @($functionFiles) + @($TestFiles) + @($supportFiles | Where-Object { $_ -like '*.ps1' })
	$references = Get-TestReferenceMap -Path $scanned -Names @($names) -RootPath $PowerShellRoot -CachePath $CachePath

	$referencedBy = @{}
	foreach ($file in $references.Keys) {
		foreach ($name in $references[$file]) {
			if (-not $referencedBy.ContainsKey($name)) { $referencedBy[$name] = [System.Collections.Generic.List[string]]::new() }
			$referencedBy[$name].Add($file)
		}
	}

	# --- Functions: their own tests, their callers' tests, transitively ---

	# A changed function's own tests are its subject (-Quick runs them whole); a function that only
	# names a changed data file or key carries a label, so its tests are not.
	$visited = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	$queue = [System.Collections.Generic.Queue[object]]::new()
	foreach ($name in $changedFunctions.Keys) { $queue.Enqueue([pscustomobject]@{ Name = $name; Origin = $name; Label = $null }) }
	foreach ($item in $namingFunctions) { $queue.Enqueue([pscustomobject]@{ Name = $item.Name; Origin = $item.Name; Label = $item.Label }) }

	while ($queue.Count -gt 0) {
		$item = $queue.Dequeue()
		if (-not $visited.Add($item.Name)) { continue }

		$reasonTests = if ($item.Name -eq $item.Origin) { "tests $($item.Name)" } else { "caller of $($item.Origin) (via $($item.Name))" }
		$reasonRefs = if ($item.Name -eq $item.Origin) { "references $($item.Name)" } else { "caller of $($item.Origin) (references $($item.Name))" }
		if ($item.Label) {
			$reasonTests = "$($item.Label) - $reasonTests"
			$reasonRefs = "$($item.Label) - $reasonRefs"
		}

		foreach ($file in $TestFiles) {
			if ((Split-Path -Path $file -Leaf) -like "$($item.Name)*.Tests.ps1") { & $select $file $reasonTests }
		}
		foreach ($file in @($referencedBy[$item.Name])) {
			if (-not $file) { continue }
			if ($isTest.Contains($file)) { & $select $file $reasonRefs; continue }
			if ($isSupport.Contains($file)) { $changedSupport.Add([System.IO.Path]::GetFileNameWithoutExtension($file)); continue }
			$caller = $nameOfFile[$file]
			if ($caller -and -not $visited.Contains($caller)) { $queue.Enqueue([pscustomobject]@{ Name = $caller; Origin = $item.Origin; Label = $item.Label }) }
		}
	}

	# --- The runtime impact map: what actually executed the changed functions ---

	if ($ImpactMap) {
		foreach ($name in $changedFunctions.Keys) {
			$key = $changedFunctions[$name] -replace '\\', '/'
			foreach ($testRelative in @($ImpactMap[$key])) {
				if (-not $testRelative) { continue }
				$match = @($TestFiles | Where-Object { (& $toRelative $_) -eq ($testRelative -replace '\\', '/') })
				if ($match.Count -gt 0) { & $select $match[0] "executed $name at runtime (impact map)" }
			}
		}
	}

	# --- Fixtures: every test that uses them, through fixtures that use them ---

	# A changed fixture no test uses runs everything; a fixture that only names a changed data file
	# or key and has no users simply has nothing to select.
	$visitedSupport = [System.Collections.Generic.HashSet[string]]::new($ignoreCase)
	$supportQueue = [System.Collections.Generic.Queue[object]]::new()
	foreach ($name in $changedSupport) { $supportQueue.Enqueue([pscustomobject]@{ Name = $name; Strict = $true }) }
	foreach ($name in $namingSupport) { $supportQueue.Enqueue([pscustomobject]@{ Name = $name; Strict = $false }) }
	while ($supportQueue.Count -gt 0) {
		$item = $supportQueue.Dequeue()
		if (-not $visitedSupport.Add($item.Name)) { continue }
		$users = 0
		foreach ($file in @($referencedBy[$item.Name])) {
			if (-not $file) { continue }
			if ($isTest.Contains($file)) { & $select $file "uses the fixture $($item.Name)"; $users++ }
			elseif ($isSupport.Contains($file)) { $supportQueue.Enqueue([pscustomobject]@{ Name = [System.IO.Path]::GetFileNameWithoutExtension($file); Strict = $item.Strict }); $users++ }
		}
		if ($users -eq 0 -and $item.Strict) { $fullSuite.Add("test support file $($item.Name) - no test references it, so its consumers cannot be seen") }
	}

	[pscustomobject]@{
		FullSuite        = $fullSuite.Count -gt 0
		FullSuiteReasons = [string[]]@($fullSuite)
		Files            = $selected
		Notes            = [string[]]@($notes)
	}
}
