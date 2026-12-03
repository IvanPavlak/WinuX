#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Configuration\Functions\Test-ConfigurationSchema.ps1"
	. "$ModuleRoot\Configuration\Functions\Test-CachedConfigurationSchema.ps1"
}

Describe "Test-CachedConfigurationSchema" {
	BeforeEach {
		$script:savedNoCache = $env:WINUX_NO_MODULE_CACHE
		Remove-Item -Path Env:\WINUX_NO_MODULE_CACHE -ErrorAction SilentlyContinue

		$script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:root -Force | Out-Null
		$script:config = Join-Path $script:root "Configuration.psd1"
		Set-Content -Path $script:config -Value "@{}"
		$script:cacheFile = Join-Path $script:root "Cache\ConfigurationSchema.psd1"
		$script:arguments = @{ CacheFile = $script:cacheFile; SourceFile = @($script:config) }

		$script:checks = 0
		$script:schemaWarnings = @("Configuration schema validation found 1 issue(s):`n  - Missing or empty required key: MyKey")
		Mock Test-ConfigurationSchema {
			$script:checks++
			foreach ($message in $script:schemaWarnings) { Write-Warning $message }
		}
	}

	AfterEach {
		if ($null -eq $script:savedNoCache) { Remove-Item -Path Env:\WINUX_NO_MODULE_CACHE -ErrorAction SilentlyContinue }
		else { $env:WINUX_NO_MODULE_CACHE = $script:savedNoCache }
	}

	It "runs the check the first time and passes its warnings on" {
		$found = $null
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue -WarningVariable found

		$script:checks | Should -Be 1
		@($found).Count | Should -Be 1
		$found[0].Message | Should -Be $script:schemaWarnings[0]
	}

	It "repeats the cached warnings word for word without running the check again" {
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue
		$found = $null
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue -WarningVariable found

		$script:checks | Should -Be 1
		@($found).Count | Should -Be 1
		$found[0].Message | Should -BeExactly $script:schemaWarnings[0]
	}

	It "caches a clean result too and writes nothing for it" {
		$script:schemaWarnings = @()
		Test-CachedConfigurationSchema @script:arguments
		$found = $null
		Test-CachedConfigurationSchema @script:arguments -WarningVariable found

		$script:checks | Should -Be 1
		@($found).Count | Should -Be 0
	}

	It "keeps several warnings in their order" {
		$script:schemaWarnings = @("first", "second")
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue
		$found = $null
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue -WarningVariable found

		@($found.Message) | Should -Be @("first", "second")
	}

	It "keeps quotes in a warning intact" {
		$script:schemaWarnings = @("it's ‘quoted’")
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue
		$found = $null
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue -WarningVariable found

		$script:checks | Should -Be 1
		$found[0].Message | Should -BeExactly "it's ‘quoted’"
	}

	It "runs the check again when a configuration file changes" {
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue
		Set-Content -Path $script:config -Value "@{ MyKey = 1 }"
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue

		$script:checks | Should -Be 2
	}

	It "runs the check again when a missing configuration file appears" {
		$local = Join-Path $script:root "Configuration.local.psd1"
		$withLocal = @{ CacheFile = $script:cacheFile; SourceFile = @($script:config, $local) }
		Test-CachedConfigurationSchema @withLocal -WarningAction SilentlyContinue
		Set-Content -Path $local -Value "@{}"
		Test-CachedConfigurationSchema @withLocal -WarningAction SilentlyContinue

		$script:checks | Should -Be 2
	}

	It "runs the check again when the cache file is unreadable" {
		New-Item -ItemType Directory -Path (Split-Path $script:cacheFile -Parent) -Force | Out-Null
		Set-Content -Path $script:cacheFile -Value "not a data file {"

		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue

		$script:checks | Should -Be 1
		(Import-PowerShellDataFile -LiteralPath $script:cacheFile).Warnings | Should -Be $script:schemaWarnings[0]
	}

	It "runs the check every time and writes no cache when WINUX_NO_MODULE_CACHE is 1" {
		$env:WINUX_NO_MODULE_CACHE = "1"

		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue

		$script:checks | Should -Be 2
		Test-Path -LiteralPath $script:cacheFile | Should -BeFalse
	}

	It "still reports the warnings when the cache cannot be written" {
		# A file where the cache folder should be makes writing fail.
		Set-Content -Path (Split-Path $script:cacheFile -Parent) -Value "not a folder"
		$found = $null

		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue -WarningVariable found

		@($found).Count | Should -Be 1
	}

	It "leaves no temporary file behind" {
		Test-CachedConfigurationSchema @script:arguments -WarningAction SilentlyContinue

		@(Get-ChildItem -LiteralPath (Split-Path $script:cacheFile -Parent) -Filter "*.tmp").Count | Should -Be 0
	}
}
