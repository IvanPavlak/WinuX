#Requires -Modules Pester

BeforeAll {
	$FunctionsPath = Join-Path (Get-RepositoryPath).Modules "Window\Functions"
	. "$FunctionsPath\Save-AppliedFancyZonesLayouts.ps1"
}

Describe "Save-AppliedFancyZonesLayouts" {
	BeforeEach {
		Mock Write-LogDebug { }
		Mock Start-Sleep { }
		$script:AppliedLayoutsCache = @{ Data = @{ stale = $true }; Timestamp = [datetime]::Now; MaxAgeSec = 10 }
		$script:directory = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$null = New-Item -ItemType Directory -Path $script:directory
		$script:path = Join-Path $script:directory 'applied-layouts.json'
		[System.IO.File]::WriteAllText($script:path, '{"applied-layouts":[]}')
		$script:entry = [PSCustomObject]@{
			device           = [PSCustomObject]@{ monitor = 'TESTMON'; 'monitor-number' = 1 }
			'applied-layout' = [PSCustomObject]@{ uuid = '{AAAAAAAA-0000-0000-0000-000000000001}' }
		}
	}

	It "replaces the file's entries, stamps it later than before and leaves no temporary file" {
		$before = [datetime]::UtcNow.AddMinutes(-1)
		[System.IO.File]::SetLastWriteTimeUtc($script:path, $before)

		$result = Save-AppliedFancyZonesLayouts -Entries @($script:entry) -AppliedLayoutsPath $script:path

		$result.Written | Should -BeTrue
		$result.Error | Should -BeNullOrEmpty
		[System.IO.File]::GetLastWriteTimeUtc($script:path) | Should -BeGreaterThan $before
		@(Get-ChildItem -LiteralPath $script:directory).Count | Should -Be 1
		$entries = @((Get-Content -LiteralPath $script:path -Raw | ConvertFrom-Json).'applied-layouts')
		$entries.Count | Should -Be 1
		$entries[0].device.monitor | Should -Be 'TESTMON'
	}

	It "writes one line without a byte order mark, a single entry still as an array" {
		$null = Save-AppliedFancyZonesLayouts -Entries @($script:entry) -AppliedLayoutsPath $script:path

		$bytes = [System.IO.File]::ReadAllBytes($script:path)
		$bytes[0] | Should -Be ([byte][char]'{')
		[System.IO.File]::ReadAllText($script:path) | Should -BeLike '{"applied-layouts":`[{*}`]}'
		@([System.IO.File]::ReadAllLines($script:path)).Count | Should -Be 1
	}

	It "drops the module's cached copy of the file" {
		$null = Save-AppliedFancyZonesLayouts -Entries @($script:entry) -AppliedLayoutsPath $script:path

		$script:AppliedLayoutsCache.Data | Should -BeNullOrEmpty
		$script:AppliedLayoutsCache.Timestamp | Should -Be ([datetime]::MinValue)
	}

	It "reports a write that cannot happen and keeps the cache" {
		$missing = Join-Path $script:directory 'no-such-folder\applied-layouts.json'

		$result = Save-AppliedFancyZonesLayouts -Entries @($script:entry) -AppliedLayoutsPath $missing

		$result.Written | Should -BeFalse
		$result.WrittenAtUtc | Should -BeNullOrEmpty
		$result.Error | Should -Not -BeNullOrEmpty
		$script:AppliedLayoutsCache.Data | Should -Not -BeNullOrEmpty
	}
}
