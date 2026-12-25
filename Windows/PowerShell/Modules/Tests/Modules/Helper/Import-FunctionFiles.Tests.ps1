#Requires -Modules Pester

# Import-FunctionFiles.ps1 is the loader every module (.psm1) and every startup stage of the
# profile dot-sources. It is a script, not a function, so it is tested from a copy in a made-up
# Modules tree: the script finds the Modules folder from its own location.

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-WinuXCachePath.ps1"
	. "$ModuleRoot\Helper\Functions\Get-FunctionFileBundle.ps1"
}

Describe "Import-FunctionFiles" {
	BeforeEach {
		# No cache: the files themselves are loaded, and nothing is written outside TestDrive.
		$script:savedNoCache = $env:WINUX_NO_MODULE_CACHE
		$env:WINUX_NO_MODULE_CACHE = "1"

		$script:modules = Join-Path $TestDrive "Modules-$([guid]::NewGuid().ToString('N'))"
		$helperFunctions = Join-Path $script:modules "Helper\Functions"
		$script:sample = Join-Path $script:modules "MyModule"
		New-Item -ItemType Directory -Path $helperFunctions -Force | Out-Null
		New-Item -ItemType Directory -Path (Join-Path $script:sample "Functions") -Force | Out-Null
		New-Item -ItemType Directory -Path (Join-Path $script:modules "Other\Functions") -Force | Out-Null

		Copy-Item -Path "$ModuleRoot\Helper\Import-FunctionFiles.ps1" -Destination (Join-Path $script:modules "Helper")
		Copy-Item -Path "$ModuleRoot\Helper\Functions\Get-FunctionFileBundle.ps1", "$ModuleRoot\Helper\Functions\Get-WinuXCachePath.ps1" -Destination $helperFunctions
		$script:loader = Join-Path $script:modules "Helper\Import-FunctionFiles.ps1"

		Set-Content -Path (Join-Path $script:sample "Functions\Get-MyFirst.ps1") -Value 'function Get-MyFirst { "first" }'
		Set-Content -Path (Join-Path $script:sample "Functions\Get-MySecond.ps1") -Value 'function Get-MySecond { "second from $PSScriptRoot" }'
		Set-Content -Path (Join-Path $script:modules "Other\Functions\Get-MyOther.ps1") -Value 'function Get-MyOther { "other" }'
		Set-Content -Path (Join-Path $script:modules "Other\Functions\Get-MyOtherTwo.ps1") -Value 'function Get-MyOtherTwo { "other two" }'
	}

	AfterEach {
		if ($null -eq $script:savedNoCache) { Remove-Item -Path Env:\WINUX_NO_MODULE_CACHE -ErrorAction SilentlyContinue }
		else { $env:WINUX_NO_MODULE_CACHE = $script:savedNoCache }
		Get-Module -Name "LoaderTest*" | Remove-Module -Force -ErrorAction SilentlyContinue
	}

	Context "A module (-Module)" {
		It "loads every file of the Functions folder and exports each function" {
			$module = New-Module -Name "LoaderTestAll" -ArgumentList $script:loader, $script:sample -ScriptBlock {
				param($Loader, $Root)
				. $Loader -Module $Root
			}

			@($module.ExportedFunctions.Keys | Sort-Object) | Should -Be @("Get-MyFirst", "Get-MySecond")
			& $module { Get-MyFirst } | Should -Be "first"
		}

		It "exports nothing but the module's own functions, not the bundle helper it loaded for itself" {
			$module = New-Module -Name "LoaderTestExports" -ArgumentList $script:loader, $script:sample -ScriptBlock {
				param($Loader, $Root)
				. $Loader -Module $Root
			}

			$module.ExportedFunctions.Keys | Should -Not -Contain "Get-FunctionFileBundle"
			$module.ExportedFunctions.Keys | Should -Not -Contain "Get-WinuXCachePath"
		}

		It "keeps PSScriptRoot pointing at the function file's own folder" {
			$module = New-Module -Name "LoaderTestRoot" -ArgumentList $script:loader, $script:sample -ScriptBlock {
				param($Loader, $Root)
				. $Loader -Module $Root
			}

			& $module { Get-MySecond } | Should -Be "second from $(Join-Path $script:sample 'Functions')"
		}

		It "leaves none of its own variables behind in the module" {
			$module = New-Module -Name "LoaderTestClean" -ArgumentList $script:loader, $script:sample -ScriptBlock {
				param($Loader, $Root)
				. $Loader -Module $Root
			}

			@(& $module { Get-Variable -Name "WinuXLoader*" -Scope Script -ErrorAction SilentlyContinue }).Count | Should -Be 0
		}

		It "loads a module whose Functions folder is empty without exporting anything" {
			$empty = Join-Path $script:modules "Empty"
			New-Item -ItemType Directory -Path (Join-Path $empty "Functions") -Force | Out-Null

			$module = New-Module -Name "LoaderTestEmpty" -ArgumentList $script:loader, $empty -ScriptBlock {
				param($Loader, $Root)
				. $Loader -Module $Root
			}

			$module.ExportedFunctions.Count | Should -Be 0
		}
	}

	Context "A group of functions (-Bundle -From -Function)" {
		It "defines only the named functions, in the scope that dot-sourced it" {
			$result = & {
				. $script:loader -Bundle "MyStage" -From "Other" -Function "Get-MyOther"
				[pscustomobject]@{
					Named   = Get-MyOther
					Unnamed = [bool](Test-Path -LiteralPath Function:\Get-MyOtherTwo)
				}
			}

			$result.Named | Should -Be "other"
			$result.Unnamed | Should -BeFalse
			Test-Path -LiteralPath Function:\Get-MyOther | Should -BeFalse -Because "the functions belong to the scope that dot-sourced the loader, which has ended"
		}

		It "loads several functions of one module in one call" {
			$result = & {
				. $script:loader -Bundle "MyStage" -From "Other" -Function "Get-MyOther", "Get-MyOtherTwo"
				"$(Get-MyOther), $(Get-MyOtherTwo)"
			}

			$result | Should -Be "other, other two"
		}

		It "leaves the caller's own variables alone and none of its own behind" {
			$result = & {
				$Module = "mine"; $Bundle = "mine"; $From = "mine"; $Function = "mine"; $File = "mine"
				. $script:loader -Bundle "MyStage" -From "MyModule" -Function "Get-MyFirst", "Get-MySecond"
				[pscustomobject]@{
					Kept   = "$Module $Bundle $From $Function $File"
					Leaked = @(Get-Variable -Name "WinuXLoader*" -Scope Local -ErrorAction SilentlyContinue).Count
				}
			}

			$result.Kept | Should -Be "mine mine mine mine mine"
			$result.Leaked | Should -Be 0
		}

		It "asks for one bundle named by -Bundle, keyed on the Modules folder" {
			Mock Get-FunctionFileBundle { return [string[]]@($File) }

			& { . $script:loader -Bundle "MyStage" -From "MyModule" -Function "Get-MyFirst", "Get-MySecond" }

			Should -Invoke Get-FunctionFileBundle -Times 1 -Exactly -ParameterFilter {
				$Name -eq "MyStage" -and $Source -eq $script:modules -and @($File).Count -eq 2 -and
				"$($File[0])" -eq (Join-Path $script:sample "Functions\Get-MyFirst.ps1")
			}
		}
	}

	Context "The modules and the profile" {
		It "is the whole loader of every module that ships a Functions folder" {
			# Custom aggregates fork-owned payload folders with its own safety rails and loads no
			# Functions folder of its own.
			$loaders = @(Get-ChildItem -Path (Join-Path $ModuleRoot "*\*.psm1") | Where-Object { $_.Directory.Name -ne "Custom" -and (Test-Path -LiteralPath (Join-Path $_.Directory.FullName "Functions")) })

			$loaders.Count | Should -BeGreaterThan 5
			foreach ($loader in $loaders) {
				$text = Get-Content -LiteralPath $loader.FullName -Raw
				$text | Should -Match 'Helper\\Import-FunctionFiles\.ps1"\) -Module \$PSScriptRoot' -Because "[$($loader.Name)] loads its functions through the shared loader"
				$text | Should -Not -Match 'Export-ModuleMember' -Because "[$($loader.Name)] leaves the export to the shared loader"
			}
		}

		It "is how the profile loads every group of function files" {
			$profileText = Get-Content -LiteralPath (Join-Path (Get-RepositoryPath).PowerShell "Microsoft.PowerShell_profile.ps1") -Raw

			@([regex]::Matches($profileText, '(?m)^\s*\. \$ImportFunctionFiles -Bundle "[^"]+" -From "[^"]+" -Function ')).Count | Should -BeGreaterThan 5
			$profileText | Should -Not -Match 'foreach \(\$\w+ in [^\r\n]*\) \{\s*\. ' -Because "no stage dot-sources its function files in a loop of its own"
		}

		It "brings every Helper function that loading and checking the configuration calls" {
			# One that is missing is found by autoload instead, which imports the whole Helper module
			# before the first prompt
			$paths = Get-RepositoryPath
			$profileText = Get-Content -LiteralPath (Join-Path $paths.PowerShell "Microsoft.PowerShell_profile.ps1") -Raw
			$list = [regex]::Match($profileText, '(?m)^\. \$ImportFunctionFiles -Bundle "ProfileCore" -From "Helper" -Function (.+)$').Groups[1].Value
			$bundled = @([regex]::Matches($list, '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
			$bundled.Count | Should -BeGreaterThan 5
			$exports = @((Import-PowerShellDataFile (Join-Path $paths.Modules "Helper\Helper.psd1")).FunctionsToExport)

			$files = @($bundled | ForEach-Object { "Helper\Functions\$_.ps1" }) + "Bootstrap\Functions\Load-PathConfiguration.ps1" + "Configuration\Functions\Test-ConfigurationSchema.ps1"
			$missing = @(foreach ($file in $files) {
					$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $paths.Modules $file), [ref]$null, [ref]$null)
					$calls = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
					# Get-RepositoryPath is dot-sourced on its own, before the bundle
					$calls | Where-Object { $exports -contains $_ -and $bundled -notcontains $_ -and $_ -ne 'Get-RepositoryPath' } | ForEach-Object { "$file calls $_" }
				})

			$missing | Should -BeNullOrEmpty
		}
	}
}
