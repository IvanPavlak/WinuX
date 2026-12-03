#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-WinuXCachePath.ps1"
	. "$ModuleRoot\Helper\Functions\Get-FunctionFileBundle.ps1"
}

Describe "Get-FunctionFileBundle" {
	BeforeEach {
		$script:savedNoCache = $env:WINUX_NO_MODULE_CACHE
		Remove-Item -Path Env:\WINUX_NO_MODULE_CACHE -ErrorAction SilentlyContinue

		$script:sourceRoot = Join-Path $TestDrive "Modules-$([guid]::NewGuid().ToString('N'))"
		$script:functions = Join-Path $script:sourceRoot "MyModule\Functions"
		$script:cacheRoot = Join-Path $TestDrive "Cache-$([guid]::NewGuid().ToString('N'))"
		New-Item -ItemType Directory -Path $script:functions -Force | Out-Null

		Set-Content -Path (Join-Path $script:functions "Get-First.ps1") -Value 'function Get-First { "first" }'
		Set-Content -Path (Join-Path $script:functions "Get-Second.ps1") -Value 'function Get-Second { "second" }'
		Set-Content -Path (Join-Path $script:functions "Get-Folder.ps1") -Value 'function Get-Folder { $PSScriptRoot }; function Get-FolderText { "in $PSScriptRoot" }'

		$script:files = @(Get-ChildItem -Path (Join-Path $script:functions "*.ps1") | Sort-Object Name)
		$script:bundleArguments = @{ File = $script:files; Name = "MyModule"; Source = $script:sourceRoot; CacheRoot = $script:cacheRoot }
	}

	AfterEach {
		if ($null -eq $script:savedNoCache) { Remove-Item -Path Env:\WINUX_NO_MODULE_CACHE -ErrorAction SilentlyContinue }
		else { $env:WINUX_NO_MODULE_CACHE = $script:savedNoCache }
		foreach ($name in "Get-First", "Get-Second", "Get-Folder", "Get-FolderText", "Get-Broken") {
			Remove-Item -Path "Function:\$name" -ErrorAction SilentlyContinue
		}
	}

	It "returns one bundle file in the cache folder of the source" {
		$result = @(Get-FunctionFileBundle @script:bundleArguments)

		$result.Count | Should -Be 1
		$result[0] | Should -Be (Get-WinuXCachePath -Name "Bundles\MyModule.ps1" -Source $script:sourceRoot -Root $script:cacheRoot)
		Test-Path -LiteralPath $result[0] | Should -BeTrue
	}

	It "defines every function of every file when the bundle is dot-sourced" {
		foreach ($file in (Get-FunctionFileBundle @script:bundleArguments)) { . $file }

		Get-First | Should -Be "first"
		Get-Second | Should -Be "second"
	}

	It "keeps each file's own folder for PSScriptRoot, bare and inside a string" {
		foreach ($file in (Get-FunctionFileBundle @script:bundleArguments)) { . $file }

		Get-Folder | Should -Be $script:functions
		Get-FolderText | Should -Be "in $($script:functions)"
	}

	It "starts the bundle with its key and marks each file's section" {
		$bundle = @(Get-FunctionFileBundle @script:bundleArguments)[0]
		$lines = Get-Content -LiteralPath $bundle

		$lines[0] | Should -Match '^# WinuX function bundle [0-9A-F]{64}$'
		$lines | Should -Contain "# ---- Get-First.ps1"
		$lines | Should -Contain "# ---- Get-Second.ps1"
	}

	It "reuses a fresh bundle without writing it again" {
		$bundle = @(Get-FunctionFileBundle @script:bundleArguments)[0]
		$written = (Get-Item -LiteralPath $bundle).LastWriteTimeUtc
		# A marker after the key line proves the second call read the old file instead of rebuilding.
		Add-Content -LiteralPath $bundle -Value "# untouched"

		$again = @(Get-FunctionFileBundle @script:bundleArguments)[0]

		$again | Should -Be $bundle
		(Get-Content -LiteralPath $bundle)[-1] | Should -Be "# untouched"
		(Get-Item -LiteralPath $bundle).LastWriteTimeUtc | Should -BeGreaterOrEqual $written
	}

	It "rebuilds the bundle when a file changes" {
		$bundle = @(Get-FunctionFileBundle @script:bundleArguments)[0]
		$firstKey = (Get-Content -LiteralPath $bundle -TotalCount 1)

		Set-Content -Path (Join-Path $script:functions "Get-First.ps1") -Value 'function Get-First { "changed, and longer" }'
		$null = Get-FunctionFileBundle @script:bundleArguments
		foreach ($file in (Get-FunctionFileBundle @script:bundleArguments)) { . $file }

		(Get-Content -LiteralPath $bundle -TotalCount 1) | Should -Not -Be $firstKey
		Get-First | Should -Be "changed, and longer"
	}

	It "rebuilds the bundle when a file is added" {
		$bundle = @(Get-FunctionFileBundle @script:bundleArguments)[0]
		$firstKey = (Get-Content -LiteralPath $bundle -TotalCount 1)

		Set-Content -Path (Join-Path $script:functions "Get-Third.ps1") -Value 'function Get-Third { "third" }'
		$files = @(Get-ChildItem -Path (Join-Path $script:functions "*.ps1") | Sort-Object Name)
		$null = Get-FunctionFileBundle -File $files -Name "MyModule" -Source $script:sourceRoot -CacheRoot $script:cacheRoot

		(Get-Content -LiteralPath $bundle -TotalCount 1) | Should -Not -Be $firstKey
		Get-Content -LiteralPath $bundle | Should -Contain "# ---- Get-Third.ps1"
		Remove-Item -Path Function:\Get-Third -ErrorAction SilentlyContinue
	}

	It "accepts paths as well as file objects" {
		$result = @(Get-FunctionFileBundle -File ($script:files.FullName) -Name "MyModule" -Source $script:sourceRoot -CacheRoot $script:cacheRoot)

		$result.Count | Should -Be 1
		$result[0] | Should -BeLike "*\Bundles\MyModule.ps1"
	}

	It "returns the files themselves when WINUX_NO_MODULE_CACHE is 1" {
		$env:WINUX_NO_MODULE_CACHE = "1"

		$result = @(Get-FunctionFileBundle @script:bundleArguments)

		$result | Should -Be @($script:files.FullName)
		Test-Path -LiteralPath $script:cacheRoot | Should -BeFalse
	}

	It "returns a single file as it is, without a bundle" {
		$result = @(Get-FunctionFileBundle -File $script:files[0] -Name "MyModule" -Source $script:sourceRoot -CacheRoot $script:cacheRoot)

		$result | Should -Be @($script:files[0].FullName)
		Test-Path -LiteralPath $script:cacheRoot | Should -BeFalse
	}

	It "returns nothing for no files" {
		@(Get-FunctionFileBundle -File @() -Name "MyModule" -Source $script:sourceRoot -CacheRoot $script:cacheRoot).Count | Should -Be 0
	}

	It "returns the files themselves and writes no bundle when the rewritten text would not parse" {
		# The variable's name inside a single-quoted string becomes $('...') inside that string,
		# which ends the string early.
		Set-Content -Path (Join-Path $script:functions "Get-Broken.ps1") -Value "function Get-Broken { 'at `$PSScriptRoot' }"
		$files = @(Get-ChildItem -Path (Join-Path $script:functions "*.ps1") | Sort-Object Name)

		$result = @(Get-FunctionFileBundle -File $files -Name "MyModule" -Source $script:sourceRoot -CacheRoot $script:cacheRoot)

		$result | Should -Be @($files.FullName)
		Test-Path -LiteralPath (Get-WinuXCachePath -Name "Bundles\MyModule.ps1" -Source $script:sourceRoot -Root $script:cacheRoot) | Should -BeFalse
	}

	It "returns the files themselves when the cache folder cannot be written" {
		# A file where the cache folder should be makes creating the folder fail.
		Set-Content -Path $script:cacheRoot -Value "not a folder"

		$result = @(Get-FunctionFileBundle @script:bundleArguments)

		$result | Should -Be @($script:files.FullName)
	}

	It "leaves no temporary file behind" {
		$bundle = @(Get-FunctionFileBundle @script:bundleArguments)[0]

		@(Get-ChildItem -LiteralPath (Split-Path -Path $bundle -Parent) -Filter "*.tmp").Count | Should -Be 0
	}

	It "bundles its own module's real files into a bundle that parses" {
		$helperFiles = @(Get-ChildItem -Path "$ModuleRoot\Helper\Functions\*.ps1")

		$bundle = @(Get-FunctionFileBundle -File $helperFiles -Name "Helper" -Source $ModuleRoot -CacheRoot $script:cacheRoot)

		$bundle.Count | Should -Be 1
		$bundle[0] | Should -BeLike "*\Bundles\Helper.ps1"
		$parseErrors = $null
		$null = [System.Management.Automation.Language.Parser]::ParseFile($bundle[0], [ref]$null, [ref]$parseErrors)
		$parseErrors.Count | Should -Be 0
	}

	It "never autoloads a second Helper while another module's loader runs it" {
		# A Get-Command lookup of Get-WinuXCachePath autoloaded Helper during the Logging import;
		# the Helper imported next replaced it in the command table, but its functions kept the
		# first copy's state, so a Mock -ModuleName Helper never reached Confirm-ConfigValue.
		$script:childCache = Join-Path $TestDrive "LocalAppData-$([guid]::NewGuid().ToString('N'))"
		$result = @(pwsh -NoProfile -NonInteractive -Command {
				param($modules, $localAppData)
				$env:LOCALAPPDATA = $localAppData
				$env:PSModulePath = $modules + [System.IO.Path]::PathSeparator + $env:PSModulePath
				foreach ($pass in 1, 2) {
					Import-Module Logging -Force -Global -WarningAction SilentlyContinue
					Import-Module Helper -Force -Global -WarningAction SilentlyContinue
					$command = Get-Item -LiteralPath Function:\Confirm-ConfigValue
					[object]::ReferenceEquals($command.Module.SessionState, (Get-Module Helper).SessionState)
				}
			} -args $ModuleRoot, $script:childCache)

		$result | Should -Be @($true, $true) -Because "the cold pass builds the bundles and the warm pass reads them"
	}
}
