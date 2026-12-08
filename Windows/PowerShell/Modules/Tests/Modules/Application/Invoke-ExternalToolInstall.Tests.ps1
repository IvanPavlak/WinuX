#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Invoke-ExternalToolInstall.ps1"

	# Stand-ins for the three package managers, defined whether or not the real ones are
	# installed: a function wins over a program of the same name, and every test mocks them, so
	# nothing is ever installed.
	function winget { }
	function scoop { }
	function choco { }
}

Describe "Invoke-ExternalToolInstall" {
	BeforeEach {
		$script:Calls = [System.Collections.Generic.List[string]]::new()
		$script:ExitCode = 0

		Mock winget { $script:Calls.Add("winget $($args -join ' ')"); $global:LASTEXITCODE = $script:ExitCode }
		Mock scoop { $script:Calls.Add("scoop $($args -join ' ')") }
		Mock choco { $script:Calls.Add("choco $($args -join ' ')"); $global:LASTEXITCODE = $script:ExitCode }
		Mock Out-Host { }
	}

	AfterEach {
		$global:LASTEXITCODE = 0
	}

	It "installs the exact winget id from the winget source, unattended" {
		Invoke-ExternalToolInstall -PackageManager WinGet -Id Vendor.Tool | Should -Be 0

		$script:Calls | Should -Be @('winget install --id Vendor.Tool --exact --source winget --accept-package-agreements --accept-source-agreements --disable-interactivity')
	}

	It "installs with scoop" {
		Invoke-ExternalToolInstall -PackageManager Scoop -Id tool | Should -Be 0

		$script:Calls | Should -Be @('scoop install tool')
	}

	It "installs with choco without a confirmation" {
		Invoke-ExternalToolInstall -PackageManager Chocolatey -Id tool | Should -Be 0

		$script:Calls | Should -Be @('choco install tool -y')
	}

	It "returns the installer's exit code" {
		$script:ExitCode = 7

		Invoke-ExternalToolInstall -PackageManager WinGet -Id Vendor.Tool | Should -Be 7
	}

	It "does not report an exit code left over from an earlier command" {
		$global:LASTEXITCODE = 5

		Invoke-ExternalToolInstall -PackageManager Scoop -Id tool | Should -Be 0
	}

	It "returns the exit code alone, never the installer's output" {
		Mock winget { "Found Tool [Vendor.Tool]"; $global:LASTEXITCODE = 0 }

		$result = @(Invoke-ExternalToolInstall -PackageManager WinGet -Id Vendor.Tool)

		$result.Count | Should -Be 1
		$result[0] | Should -BeOfType [int]
	}

	It "refuses a package manager it does not know" {
		{ Invoke-ExternalToolInstall -PackageManager Brew -Id tool } | Should -Throw
	}
}
