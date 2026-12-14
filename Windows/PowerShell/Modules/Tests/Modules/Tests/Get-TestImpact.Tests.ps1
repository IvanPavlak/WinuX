#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. (Join-Path $ModuleRoot "Tests\Get-TestReferenceMap.ps1")
	. (Join-Path $ModuleRoot "Tests\Get-ConfigurationKeyChanges.ps1")
	. (Join-Path $ModuleRoot "Tests\Get-TestImpact.ps1")

	# A miniature repository with the same layout as the real one: two modules, their tests, two
	# fixtures, an Infrastructure test, call chains to walk, and data files for the naming rules.
	# Only the files' text matters - nothing here is ever run.
	$script:Repo = Join-Path $TestDrive 'repo'
	$script:PowerShellRoot = Join-Path $script:Repo 'Windows\PowerShell'
	$script:BaseConfiguration = "@{`n`tWidget = @{`n`t`tSize = 1`n`t}`n`tLoaderKey = 'a'`n`tQuiet = 1`n}"
	$files = [ordered]@{
		'Windows\PowerShell\Configuration.psd1'                                   = $script:BaseConfiguration
		'Windows\PowerShell\Microsoft.PowerShell_profile.ps1'                      = '# profile'
		'Windows\PowerShell\Modules\Alpha\Alpha.psd1'                              = '@{ FunctionsToExport = @() }'
		'Windows\PowerShell\Modules\Alpha\Alpha.psm1'                              = "# Install-Alpha.ps1 imports this module`n. (Join-Path `$PSScriptRoot 'AlphaState.ps1')`n`$global:Configuration.LoaderKey`n`$quiet = 1"
		'Windows\PowerShell\Modules\Alpha\AlphaState.ps1'                          = '$script:State = @{}'
		'Windows\PowerShell\Modules\Alpha\Install-Alpha.ps1'                       = '# first run'
		'Windows\PowerShell\Modules\Alpha\Layouts\PC\Desk_PC.psd1'                 = '@{}'
		'Windows\PowerShell\Modules\Alpha\Vault\Lonely.csv'                        = 'a,b'
		'Windows\PowerShell\Modules\Alpha\Functions\Get-Layout.ps1'                = 'function Get-Layout { Join-Path $PSScriptRoot "..\Layouts" }'
		'Windows\PowerShell\Modules\Alpha\Functions\Show-Layout.ps1'               = 'function Show-Layout { Get-Layout }'
		'Windows\PowerShell\Modules\Alpha\Functions\Note-Layout.ps1'               = "function Note-Layout {`n`t# reads the Layouts folder`n}"
		'Windows\PowerShell\Modules\Alpha\Functions\Get-Widget.ps1'                = 'function Get-Widget { $global:Configuration.Widget.Size }'
		'Windows\PowerShell\Modules\Alpha\Functions\Write-Settings.ps1'            = 'function Write-Settings { "Configuration.local.psd1 and Configuration.psd1" }'
		'Windows\PowerShell\Modules\Logging\Functions\Start-Log.ps1'               = 'function Start-Log { Start-Quiet }'
		'Windows\PowerShell\Modules\Alpha\Functions\Get-Leaf.ps1'                  = 'function Get-Leaf { "leaf" }'
		'Windows\PowerShell\Modules\Alpha\Functions\Invoke-Middle.ps1'             = 'function Invoke-Middle { Get-Leaf }'
		'Windows\PowerShell\Modules\Beta\Functions\Start-Top.ps1'                  = 'function Start-Top { Invoke-Middle }'
		'Windows\PowerShell\Modules\Beta\Functions\Use-ByString.ps1'               = 'function Use-ByString { $name = ''Get-Leaf''; & $name }'
		'Windows\PowerShell\Modules\Beta\Functions\Ping-A.ps1'                     = 'function Ping-A { Ping-B }'
		'Windows\PowerShell\Modules\Beta\Functions\Ping-B.ps1'                     = 'function Ping-B { Ping-A }'
		'Windows\PowerShell\Modules\Beta\Functions\Only-Comments.ps1'              = "function Only-Comments {`n`t# Get-Leaf is mentioned here only`n}"
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Get-Leaf.Tests.ps1'        = 'Describe "x" { It "y" { Get-Leaf } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Invoke-Middle.Tests.ps1'   = 'Describe "x" { It "y" { Invoke-Middle } }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Start-Top.Tests.ps1'        = 'Describe "x" { It "y" { Start-Top } }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Use-ByString.Tests.ps1'     = 'Describe "x" { It "y" { Use-ByString } }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Ping-B.Tests.ps1'           = 'Describe "x" { It "y" { Ping-B } }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Unrelated.Tests.ps1'        = 'Describe "x" { It "y" { 1 | Should -Be 1 } }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Comment.Tests.ps1'          = "Describe 'x' {`n`t# Get-Leaf`n`tIt 'y' { }`n}"
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Folder.Tests.ps1'           = 'BeforeAll { . "$root\Get-Leaf\Functions\Something.ps1" }'
		'Windows\PowerShell\Modules\Tests\Modules\Beta\Uses-Fake.Tests.ps1'        = 'BeforeAll { . (Join-Path $PSScriptRoot "..\Support\FakeThing.ps1") }'
		'Windows\PowerShell\Modules\Tests\Modules\Support\FakeThing.ps1'           = 'function New-FakeThing { }'
		'Windows\PowerShell\Modules\Tests\Modules\Support\Orphan.ps1'              = 'function New-Orphan { }'
		'Windows\PowerShell\Modules\Tests\Modules\Support\LayoutHelper.ps1'        = 'function Get-LayoutRoot { Join-Path $root "Layouts" }'
		'Windows\PowerShell\Modules\Tests\Modules\Infrastructure\Infrastructure-Docs.Tests.ps1' = 'Describe "docs" { }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Get-Layout.Tests.ps1'      = 'Describe "x" { It "y" { Get-Layout } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Show-Layout.Tests.ps1'     = 'Describe "x" { It "y" { Show-Layout } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Note-Layout.Tests.ps1'     = 'Describe "x" { It "y" { Note-Layout } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Get-Widget.Tests.ps1'      = 'Describe "x" { It "y" { Get-Widget } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Write-Settings.Tests.ps1'  = 'Describe "x" { It "y" { Write-Settings } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Install-Alpha.Tests.ps1'   = 'Describe "x" { It "y" { & "$root\Install-Alpha.ps1" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Profile.Tests.ps1'         = 'Describe "x" { It "y" { Get-Content "$root\Microsoft.PowerShell_profile.ps1" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Vanilla.Tests.ps1'         = 'Describe "x" { It "y" { Import-PowerShellDataFile "$root\Configuration.psd1" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\LocalReader.Tests.ps1'     = 'Describe "x" { It "y" { Test-Path "$root\Configuration.local.psd1" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Contract.Tests.ps1'        = 'Describe "x" { It "y" { Get-Content "$root\ContractBaseline.json" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Hooks.Tests.ps1'           = 'Describe "x" { It "y" { Join-Path $repo "AI\Hooks" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Gadget.Tests.ps1'          = 'Describe "x" { It "y" { Join-Path $repo "Windows\Gadget\settings.json" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Payloads.Tests.ps1'        = 'Describe "x" { It "y" { Join-Path $repo "Payloads\thing.json" } }'
		'Windows\PowerShell\Modules\Tests\Modules\Alpha\Platform.Tests.ps1'        = 'Describe "x" { It "y" { "Windows" | Should -Not -BeNullOrEmpty } }'
	}
	foreach ($relative in $files.Keys) {
		$path = Join-Path $script:Repo $relative
		New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
		Set-Content -LiteralPath $path -Value $files[$relative] -Encoding UTF8
	}
	$script:TestFiles = @(Get-ChildItem -Path (Join-Path $script:PowerShellRoot 'Modules') -Recurse -Filter '*.Tests.ps1' -File | Select-Object -ExpandProperty FullName)

	# Leaf names of the selected files.
	function Get-Selected {
		param([string[]]$ChangedPaths, [string[]]$AddedPaths = @(), [string[]]$DeletedPaths = @(), [hashtable]$ImpactMap, [hashtable]$BaseContent, [hashtable]$HeadContent)
		$result = Get-TestImpact -ChangedPaths $ChangedPaths -AddedPaths $AddedPaths -DeletedPaths $DeletedPaths -RepositoryRoot $script:Repo `
			-PowerShellRoot $script:PowerShellRoot -TestFiles $script:TestFiles -ImpactMap $ImpactMap -BaseContent $BaseContent -HeadContent $HeadContent
		[pscustomobject]@{
			Result = $result
			Names  = @($result.Files.Keys | ForEach-Object { Split-Path $_ -Leaf } | Sort-Object)
		}
	}
}

Describe "Get-TestImpact" {
	Context "A changed function" {
		BeforeAll {
			$script:LeafChange = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Leaf.ps1'
		}

		It "selects the function's own tests" {
			$script:LeafChange.Names | Should -Contain 'Get-Leaf.Tests.ps1'
			$script:LeafChange.Result.FullSuite | Should -BeFalse
		}

		It "selects the tests of a direct caller and of a transitive caller" {
			$script:LeafChange.Names | Should -Contain 'Invoke-Middle.Tests.ps1'
			$script:LeafChange.Names | Should -Contain 'Start-Top.Tests.ps1'
		}

		It "counts a call through a name written as a string literal" {
			$script:LeafChange.Names | Should -Contain 'Use-ByString.Tests.ps1'
		}

		It "ignores mentions in comments and folder names in paths" {
			$script:LeafChange.Names | Should -Not -Contain 'Comment.Tests.ps1'
			$script:LeafChange.Names | Should -Not -Contain 'Folder.Tests.ps1'
			$script:LeafChange.Names | Should -Not -Contain 'Unrelated.Tests.ps1'
		}

		It "says why each file was picked" {
			$middle = $script:LeafChange.Result.Files.Keys | Where-Object { $_ -like '*Invoke-Middle.Tests.ps1' }
			($script:LeafChange.Result.Files[$middle] -join ';') | Should -Match 'caller of Get-Leaf'
		}

		It "terminates on a call cycle and still selects both sides" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Beta/Functions/Ping-A.ps1'
			$selection.Names | Should -Contain 'Ping-B.Tests.ps1'
		}

		It "adds the Infrastructure tests only when a function file is added or removed" {
			(Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Leaf.ps1').Names | Should -Not -Contain 'Infrastructure-Docs.Tests.ps1'
			$added = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Leaf.ps1' -AddedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Leaf.ps1'
			$added.Names | Should -Contain 'Infrastructure-Docs.Tests.ps1'
		}

		It "still finds the callers of a deleted function by its name" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Gone.ps1' -DeletedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Gone.ps1'
			$selection.Names | Should -Contain 'Infrastructure-Docs.Tests.ps1'
			$selection.Result.FullSuite | Should -BeFalse
		}

		It "adds what the runtime impact map says executed the function" {
			$map = @{ 'Modules/Alpha/Functions/Get-Leaf.ps1' = @('Modules/Tests/Modules/Beta/Unrelated.Tests.ps1') }
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Functions/Get-Leaf.ps1' -ImpactMap $map
			$selection.Names | Should -Contain 'Unrelated.Tests.ps1'
		}
	}

	Context "Test files and fixtures" {
		It "selects a changed test file itself" {
			(Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Tests/Modules/Beta/Unrelated.Tests.ps1').Names | Should -Be @('Unrelated.Tests.ps1')
		}

		It "selects nothing for a deleted test file" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Tests/Modules/Beta/Gone.Tests.ps1' -DeletedPaths 'Windows/PowerShell/Modules/Tests/Modules/Beta/Gone.Tests.ps1'
			$selection.Names.Count | Should -Be 0
			$selection.Result.FullSuite | Should -BeFalse
		}

		It "fans a changed fixture out to every test that uses it" {
			(Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Tests/Modules/Support/FakeThing.ps1').Names | Should -Be @('Uses-Fake.Tests.ps1')
		}

		It "runs everything for a fixture no test references" {
			(Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Tests/Modules/Support/Orphan.ps1').Result.FullSuite | Should -BeTrue
		}
	}

	Context "Documentation and manifests" {
		It "selects only the Infrastructure tests for a docs-only change" {
			$selection = Get-Selected -ChangedPaths 'docs/modules/alpha.md', 'AGENTS.md', 'AI/Instructions/Style.md', 'AI/Context/Map.md'
			$selection.Names | Should -Be @('Infrastructure-Docs.Tests.ps1')
			$selection.Result.FullSuite | Should -BeFalse
		}

		It "selects the Infrastructure tests and the module's tests for a manifest change" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Alpha.psd1'
			$selection.Names | Should -Contain 'Infrastructure-Docs.Tests.ps1'
			$selection.Names | Should -Contain 'Get-Leaf.Tests.ps1'
			$selection.Names | Should -Contain 'Invoke-Middle.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Start-Top.Tests.ps1'
		}
	}

	Context "Data files: what names them runs" {
		It "selects the tests that name the profile, not the full suite" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Microsoft.PowerShell_profile.ps1'
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain 'Profile.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Unrelated.Tests.ps1'
		}

		It "walks a function that names a data file's folder like a changed one, without forcing its tests" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Layouts/PC/Desk_PC.psd1'
			$selection.Result.FullSuite | Should -BeFalse -Because 'a fixture that names the folder but has no users has nothing to select, unlike a changed fixture'
			$selection.Names | Should -Contain 'Get-Layout.Tests.ps1'
			$selection.Names | Should -Contain 'Show-Layout.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Note-Layout.Tests.ps1' -Because 'a function that names the folder only in a comment does not read it'
			$own = $selection.Result.Files.Keys | Where-Object { $_ -like '*Get-Layout.Tests.ps1' }
			@($selection.Result.Files[$own] | Where-Object { $_ -eq 'changed' -or $_ -like 'tests *' }).Count | Should -Be 0
			($selection.Result.Files[$own] -join ';') | Should -Match 'names Windows/PowerShell/Modules/Alpha/Layouts/PC/Desk_PC.psd1'
		}

		It "selects the tests of a module-root script no loader runs, even when a loader comment mentions it" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Install-Alpha.ps1'
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain 'Install-Alpha.Tests.ps1'
		}

		It "runs the full suite for a module-root script a loader runs" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/AlphaState.ps1'
			$selection.Result.FullSuite | Should -BeTrue
			($selection.Result.FullSuiteReasons -join ';') | Should -Match 'module loader runs'
		}

		It "runs the full suite for a data file in the PowerShell tree that nothing names" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Alpha/Vault/Lonely.csv'
			$selection.Result.FullSuite | Should -BeTrue
			($selection.Result.FullSuiteReasons -join ';') | Should -Match 'nothing names it'
		}

		It "selects the contract tests and the Infrastructure tests for the contract baseline" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Modules/Tests/ContractBaseline.json'
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain 'Contract.Tests.ps1'
			$selection.Names | Should -Contain 'Infrastructure-Docs.Tests.ps1'
		}

		It "selects only the tests that name Configuration.local.psd1, never the functions that mention it" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.local.psd1'
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Be @('LocalReader.Tests.ps1')
		}

		It "drops a word too common to identify the file and keeps the specific ones" {
			$common = Join-Path $script:PowerShellRoot 'Modules\Tests\Modules\Common'
			New-Item -ItemType Directory -Path $common -Force | Out-Null
			$extra = foreach ($index in 1..30) {
				$file = Join-Path $common "Common$index.Tests.ps1"
				Set-Content -LiteralPath $file -Value 'Describe "x" { $path = "config" }'
				$file
			}
			try {
				$tests = @($script:TestFiles) + @($extra)
				$result = Get-TestImpact -ChangedPaths '.ssh/config' -RepositoryRoot $script:Repo -PowerShellRoot $script:PowerShellRoot -TestFiles $tests
				$result.FullSuite | Should -BeFalse
				@($result.Files.Keys | Where-Object { $_ -like '*Common*' }).Count | Should -Be 0
				($result.Notes -join ';') | Should -Match "'config' is in 30 files"
			}
			finally { Remove-Item -LiteralPath $common -Recurse -Force }
		}
	}

	Context "Outside the PowerShell tree" {
		It "selects the Infrastructure tests and what names <Path>, never the full suite" -ForEach @(
			@{ Path = 'Payloads/thing.json'; Expected = 'Payloads.Tests.ps1' }
			@{ Path = 'Windows/Gadget/other.json'; Expected = 'Gadget.Tests.ps1' }
			@{ Path = 'AI/Hooks/guard.ps1'; Expected = 'Hooks.Tests.ps1' }
		) {
			$selection = Get-Selected -ChangedPaths $Path
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain $Expected
			$selection.Names | Should -Not -Contain 'Unrelated.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Platform.Tests.ps1' -Because 'under Windows/ the folder that identifies a payload is the one below Windows'
		}

		It "selects only the Infrastructure tests for <Path>, which nothing names" -ForEach @(
			@{ Path = 'Unix/modules/Helper/bin/do-thing' }
			@{ Path = 'some/unknown/file.txt' }
		) {
			$selection = Get-Selected -ChangedPaths $Path
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Be @('Infrastructure-Docs.Tests.ps1')
		}
	}

	Context "Configuration.psd1, key by key" {
		It "selects the readers of a changed key and the tests that read the real file" {
			$head = $script:BaseConfiguration -replace 'Size = 1', 'Size = 2'
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = $head }
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain 'Get-Widget.Tests.ps1'
			$selection.Names | Should -Contain 'Vanilla.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Write-Settings.Tests.ps1'
			$selection.Names | Should -Not -Contain 'Unrelated.Tests.ps1'
			$widget = $selection.Result.Files.Keys | Where-Object { $_ -like '*Get-Widget.Tests.ps1' }
			($selection.Result.Files[$widget] -join ';') | Should -Match 'reads configuration key Widget'
		}

		It "reads the working tree's file when no new version is given" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = ($script:BaseConfiguration -replace 'Size = 1', 'Size = 9') }
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Contain 'Get-Widget.Tests.ps1'
		}

		It "notes a changed key that nothing names and runs only the file's own readers" {
			$head = $script:BaseConfiguration -replace 'Quiet = 1', 'Quiet = 2'
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = $head }
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Be @('Vanilla.Tests.ps1')
			($selection.Result.Notes -join ';') | Should -Match 'key Quiet is named nowhere' -Because 'Start-Quiet in the Logging module is another word, and $quiet in the loader a variable, not the key'
		}

		It "runs the full suite when a cross-cutting file names a changed key" {
			$head = $script:BaseConfiguration -replace "LoaderKey = 'a'", "LoaderKey = 'b'"
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = $head }
			$selection.Result.FullSuite | Should -BeTrue
			($selection.Result.FullSuiteReasons -join ';') | Should -Match 'LoaderKey changed, and Modules/Alpha/Alpha.psm1 names it'
		}

		It "runs the full suite without a base version, or when a version does not parse" {
			$noBase = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1'
			$noBase.Result.FullSuite | Should -BeTrue
			($noBase.Result.FullSuiteReasons -join ';') | Should -Match 'no base version'
			$broken = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = '@{ Widget = ' }
			$broken.Result.FullSuite | Should -BeTrue
			($broken.Result.FullSuiteReasons -join ';') | Should -Match 'does not parse'
		}

		It "ignores line endings: a base from git (LF) against a working tree checked out with CRLF" {
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = ($script:BaseConfiguration -replace "`n", "`r`n") }
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Be @('Vanilla.Tests.ps1')
		}

		It "selects only the file's own readers when no key's value changed" {
			$head = "# a comment`n" + $script:BaseConfiguration
			$selection = Get-Selected -ChangedPaths 'Windows/PowerShell/Configuration.psd1' `
				-BaseContent @{ 'Windows/PowerShell/Configuration.psd1' = $script:BaseConfiguration } -HeadContent @{ 'Windows/PowerShell/Configuration.psd1' = $head }
			$selection.Result.FullSuite | Should -BeFalse
			$selection.Names | Should -Be @('Vanilla.Tests.ps1')
		}
	}

	Context "What analysis cannot see the consumers of" {
		It "runs the full suite for <Path>" -ForEach @(
			@{ Path = 'Windows/PowerShell/Modules/Tests/Invoke-TestSuite.ps1' }
			@{ Path = 'Windows/PowerShell/Modules/Tests/Get-TestImpact.ps1' }
			@{ Path = 'Windows/PowerShell/Modules/Tests/RequiredPesterVersion.txt' }
			@{ Path = 'Windows/PowerShell/Modules/Alpha/Alpha.psm1' }
			@{ Path = 'Windows/PowerShell/Modules/Logging/Functions/Write-Log.ps1' }
			@{ Path = 'Windows/PowerShell/Modules/Window/WindowNative.cs' }
			@{ Path = 'Windows/PowerShell/Modules/Bootstrap/Data/WinGetApps.csv' }
			@{ Path = 'AI/Skills/research/SKILL.md' }
		) {
			$selection = Get-Selected -ChangedPaths $Path
			$selection.Result.FullSuite | Should -BeTrue
			@($selection.Result.FullSuiteReasons).Count | Should -BeGreaterThan 0
		}

		It "runs the full suite when any one of several changes needs it" {
			$selection = Get-Selected -ChangedPaths 'docs/modules/alpha.md', 'Windows/PowerShell/Modules/Alpha/Alpha.psm1'
			$selection.Result.FullSuite | Should -BeTrue
		}
	}

	It "selects nothing when nothing changed" {
		$selection = Get-Selected -ChangedPaths @()
		$selection.Names.Count | Should -Be 0
		$selection.Result.FullSuite | Should -BeFalse
	}
}

Describe "Get-ConfigurationKeyChanges" {
	BeforeAll {
		$script:Base = "@{`n`tAlpha = @{`n`t`tSize = 1`n`t}`n`t'Quoted Key' = 'x'`n`tBeta = 2`n}"
	}

	It "finds a changed, an added and a removed key, and nothing else" {
		$head = ($script:Base -replace 'Size = 1', 'Size = 2') -replace 'Beta = 2', 'Gamma = 3'
		$result = Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText $head
		$result.Error | Should -BeNullOrEmpty
		$result.Keys | Should -Be @('Alpha', 'Beta', 'Gamma')
	}

	It "ignores layout and comments between keys, but not inside a value" {
		$between = "# top`n" + ($script:Base -replace "'Quoted Key'", "# note`n`t'Quoted Key'")
		(Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText $between).Keys.Count | Should -Be 0
		$inside = $script:Base -replace 'Size = 1', 'Size = 1 <# why #>'
		(Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText $inside).Keys | Should -Be @('Alpha')
	}

	It "does not count line endings as a change" {
		(Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText ($script:Base -replace "`n", "`r`n")).Keys.Count | Should -Be 0
	}

	It "treats every key of a new file as changed" {
		(Get-ConfigurationKeyChanges -BaseText '' -HeadText $script:Base).Keys | Should -Be @('Alpha', 'Beta', 'Quoted Key')
	}

	It "reports an error for a version that does not parse or holds no hashtable" {
		(Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText '@{ Alpha = ').Error | Should -Match 'new version does not parse'
		(Get-ConfigurationKeyChanges -BaseText '"just a string"' -HeadText $script:Base).Error | Should -Match 'base version holds no hashtable'
	}

	It "never runs the data file's text" {
		$marker = Join-Path $TestDrive 'ran.txt'
		$hostile = "@{ Alpha = `$(Set-Content -LiteralPath '$marker' -Value 1) }"
		Get-ConfigurationKeyChanges -BaseText $script:Base -HeadText $hostile | Out-Null
		$marker | Should -Not -Exist
	}
}

Describe "Get-TestReferenceMap" {
	BeforeEach {
		$script:Cache = Join-Path $TestDrive ("refs_{0}.json" -f [guid]::NewGuid().ToString('N'))
		$script:File = Join-Path $TestDrive ("Caller_{0}.ps1" -f [guid]::NewGuid().ToString('N'))
		Set-Content -LiteralPath $script:File -Value 'function Caller { Get-Leaf; & "Start-Top" }'
	}

	It "finds calls and string references to the given names" {
		$map = Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf', 'Start-Top', 'Ping-A' -RootPath $TestDrive
		@($map[$script:File] | Sort-Object) | Should -Be @('Get-Leaf', 'Start-Top')
	}

	It "re-reads a file whose content changed even when it is cached" {
		Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf', 'Ping-A' -RootPath $TestDrive -CachePath $script:Cache | Out-Null
		Set-Content -LiteralPath $script:File -Value 'function Caller { Ping-A }'
		$map = Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf', 'Ping-A' -RootPath $TestDrive -CachePath $script:Cache
		@($map[$script:File]) | Should -Be @('Ping-A')
	}

	It "re-reads everything when the name set changes" {
		Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf' -RootPath $TestDrive -CachePath $script:Cache | Out-Null
		$map = Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf', 'Start-Top' -RootPath $TestDrive -CachePath $script:Cache
		@($map[$script:File]) | Should -Contain 'Start-Top'
	}

	It "rebuilds from a corrupt cache" {
		Set-Content -LiteralPath $script:Cache -Value '{ broken'
		$map = Get-TestReferenceMap -Path $script:File -Names 'Get-Leaf' -RootPath $TestDrive -CachePath $script:Cache
		@($map[$script:File]) | Should -Be @('Get-Leaf')
	}
}
