#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Update-SessionPath.ps1"

	if (-not (Get-Command Write-LogDebug -ErrorAction SilentlyContinue)) { function Write-LogDebug { param([string]$Message) } }
}

Describe "Update-SessionPath" {
	BeforeEach {
		# The session PATH is put back after every test; the registry is only read.
		$script:SavedPath = $env:Path
		$script:Registry = @(
			@([System.Environment]::GetEnvironmentVariable('Path', 'Machine'), [System.Environment]::GetEnvironmentVariable('Path', 'User')) -join ';' -split ';' |
				Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
				ForEach-Object { $_.Trim() }
		)

		Mock Write-LogDebug { }
	}

	AfterEach {
		$env:Path = $script:SavedPath
	}

	It "appends the registry entries the session lacks" {
		$script:Registry.Count | Should -BeGreaterThan 0 -Because "a machine without any PATH entry in the registry cannot run this suite"
		$env:Path = 'C:\WinuX\SessionOnly'

		$added = Update-SessionPath

		$added.Count | Should -BeGreaterThan 0
		foreach ($entry in $script:Registry) {
			@($env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') }) | Should -Contain $entry.TrimEnd('\')
		}
	}

	It "keeps an entry only the session has, in front" {
		$env:Path = 'C:\WinuX\SessionOnly'

		Update-SessionPath | Out-Null

		@($env:Path -split ';')[0] | Should -Be 'C:\WinuX\SessionOnly'
	}

	It "changes nothing and returns nothing when the session already has every entry" {
		$env:Path = ($script:Registry + 'C:\WinuX\SessionOnly') -join ';'
		$before = $env:Path

		@(Update-SessionPath).Count | Should -Be 0

		$env:Path | Should -BeExactly $before
	}

	It "does not add an entry twice when it differs only in case or a trailing backslash" {
		$first = $script:Registry[0].TrimEnd('\')
		$env:Path = (@($first.ToUpperInvariant() + '\') + @($script:Registry | Select-Object -Skip 1)) -join ';'

		$added = @(Update-SessionPath)

		$added | Should -Not -Contain $script:Registry[0]
		@($env:Path -split ';' | Where-Object { $_.TrimEnd('\') -ieq $first }).Count | Should -Be 1
	}

	It "adds no entry twice in one call" {
		$env:Path = 'C:\WinuX\SessionOnly'

		$added = @(Update-SessionPath)

		@($added | ForEach-Object { $_.TrimEnd('\').ToLowerInvariant() } | Select-Object -Unique).Count | Should -Be $added.Count
	}

	It "puts the registry entries first, in their own order, with -RegistryOrder" {
		$last = $script:Registry[-1].TrimEnd('\')
		$env:Path = "C:\WinuX\SessionOnly;$last"

		Update-SessionPath -RegistryOrder | Out-Null

		$expected = [System.Collections.Generic.List[string]]::new()
		foreach ($entry in $script:Registry) { if ($expected -notcontains $entry.TrimEnd('\')) { $expected.Add($entry.TrimEnd('\')) } }
		$expected.Add('C:\WinuX\SessionOnly')
		@($env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') }) | Should -Be $expected
	}
}
