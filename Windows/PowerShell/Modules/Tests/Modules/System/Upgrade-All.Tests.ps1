#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Upgrade-All.ps1"
	# Dot-sourced so it exists to Mock regardless of what the imported module exports.
	. "$ModuleRoot\Bootstrap\Functions\Resolve-PackageManagers.ps1"
	. "$FunctionsPath\Get-WinGetInstalledApps.ps1"
	. "$FunctionsPath\Get-WinGetPinnedIds.ps1"
	. "$FunctionsPath\Invoke-WinGetPackage.ps1"
	. "$FunctionsPath\Invoke-PackageManagerCommand.ps1"
	. "$FunctionsPath\Show-PackageSummary.ps1"

	# Function stubs standing in for the three CLIs. None of them is present on a clean CI runner,
	# and `scoop` resolves to an external script that Mock cannot bind in script scope even when it
	# is - so the suite provides its own commands to mock instead of depending on the machine.
	# Upgrade-All's Get-Command presence check sees these, which is what the tests want.
	function winget { }
	function scoop { }
	function choco { }
}

Describe "Upgrade-All" {
	BeforeEach {
		$global:Configuration = [PSCustomObject]@{
			PackageManagers = @()
		}

		Mock Test-AdminPrivileges { }
		Mock Get-PinnedApps { @() }
		Mock Show-PinnedAppsWarning { }
		Mock Sync-AppPins { }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		# The stubs set $LASTEXITCODE explicitly. A real CLI sets it; a function stub does not, so
		# without this the exit-code assertions would read whatever ambient value the previous test
		# left behind and pass or fail depending on execution order.
		Mock winget { $global:LASTEXITCODE = 0 }
		Mock scoop { $global:LASTEXITCODE = 0 }
		Mock choco { $global:LASTEXITCODE = 0 }
		Mock Resolve-PackageManagers { @() }
		Mock Show-PackageSummary { }
		Mock Get-WinGetPinnedIds { }
		Mock Invoke-PackageManagerCommand { '{"apps":[{"Name":"git","Info":""}]}' }
		# One app with an update, one without.
		Mock Get-WinGetInstalledApps {
			[pscustomobject]@{ Id = 'Old.App'; Version = '1.0'; Source = 'winget'; UpdateAvailable = $true }
			[pscustomobject]@{ Id = 'Current.App'; Version = '1.0'; Source = 'winget'; UpdateAvailable = $false }
		}
		Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Updated'; ExitCode = 0; Reason = ''; Unelevated = $false } }
	}

	It "updates each installed app winget lists an update for, whether or not a WinuX list has it" {
		Mock Resolve-PackageManagers { @('WinGet') }

		Upgrade-All

		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Old.App' -and $Action -eq 'Upgrade' }
	}

	It "leaves an app with a winget pin alone, one added by hand included" {
		Mock Resolve-PackageManagers { @('WinGet') }
		Mock Get-WinGetPinnedIds { 'Old.App' }

		$results = @(Upgrade-All -PassThru)

		Should -Invoke Invoke-WinGetPackage -Times 0
		$results.Outcome | Should -Be 'Pinned'
	}

	It "goes on with the next app after one failed, and returns every result with -PassThru" {
		Mock Resolve-PackageManagers { @('WinGet') }
		Mock Get-WinGetInstalledApps {
			foreach ($id in 'First.App', 'Second.App') { [pscustomobject]@{ Id = $id; Version = '1.0'; Source = 'winget'; UpdateAvailable = $true } }
		}
		Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Failed'; ExitCode = 5; Reason = 'why'; Unelevated = $false } } -ParameterFilter { $AppId -eq 'First.App' }

		$results = @(Upgrade-All -PassThru)

		$results.Outcome | Should -Be @('Failed', 'Updated')
		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Show-PackageSummary -Times 0
	}

	It "does not call an app winget cannot update a failed upgrade" {
		Mock Resolve-PackageManagers { @('WinGet') }
		Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'NotSupported'; ExitCode = -1978334956; Reason = 'why'; Unelevated = $false } }

		Upgrade-All

		Should -Invoke Write-LogError -Times 0
	}

	It "also updates the apps Scoop installed for the whole computer, when there are any" {
		Mock Resolve-PackageManagers { @('Scoop') }
		Mock Invoke-PackageManagerCommand { '{"apps":[{"Name":"git","Info":"Global install"}]}' }

		Upgrade-All

		Should -Invoke scoop -Times 2 -Exactly
		Should -Invoke scoop -ParameterFilter { $args -contains '--global' } -Times 1 -Exactly
	}

	It "leaves a blank line between the title and what Scoop or Chocolatey prints" {
		Mock Resolve-PackageManagers { @('WinGet', 'Scoop', 'Chocolatey') }

		Upgrade-All

		Should -Invoke Write-LogTitle -Times 2 -Exactly -ParameterFilter { $Message -like 'Upgrading all*' -and $BlankLineAfter }
		Should -Invoke Write-LogTitle -Times 1 -Exactly -ParameterFilter { $Message -eq 'Upgrading all WinGet Software' -and -not $BlankLineAfter }
	}

	It "keeps what a manager prints out of the results" {
		Mock Resolve-PackageManagers { @('Scoop', 'Chocolatey') }
		Mock scoop { $global:LASTEXITCODE = 0; 'noise' }
		Mock choco { $global:LASTEXITCODE = 0; 'noise' }

		@(Upgrade-All -PassThru) | Should -BeNullOrEmpty
	}

	It "does nothing when no package managers are in play" {
		{ Upgrade-All } | Should -Not -Throw

		Should -Invoke Test-AdminPrivileges -Times 1
		Should -Invoke Get-PinnedApps -Times 0
		Should -Invoke Invoke-WinGetPackage -Times 0
	}

	It "upgrades only the managers Resolve-PackageManagers returns" {
		Mock Resolve-PackageManagers { @('WinGet') }

		Upgrade-All

		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
		Should -Invoke choco -Times 0
		Should -Invoke scoop -Times 0
	}

	It "passes an explicit -PackageManager through to the resolver" {
		Mock Resolve-PackageManagers { @('Chocolatey') } -ParameterFilter { $PackageManager -contains 'Chocolatey' }

		Upgrade-All -PackageManager 'Chocolatey'

		Should -Invoke choco -ParameterFilter { $args -contains 'upgrade' } -Times 1 -Exactly
		Should -Invoke Invoke-WinGetPackage -Times 0
	}

	It "accepts more than one manager" {
		Mock Resolve-PackageManagers { @('WinGet', 'Chocolatey') }

		Upgrade-All -PackageManager @('WinGet', 'Chocolatey')

		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
		Should -Invoke choco -ParameterFilter { $args -contains 'upgrade' } -Times 1 -Exactly
	}

	It "reconciles pins before upgrading, for every manager alike" -ForEach @(
		@{ Manager = 'WinGet' }
		@{ Manager = 'Scoop' }
		@{ Manager = 'Chocolatey' }
	) {
		$expected = $Manager
		Mock Resolve-PackageManagers { @($expected) }

		Upgrade-All

		Should -Invoke Sync-AppPins -ParameterFilter { $PackageManager -eq $expected } -Times 1 -Exactly
	}

	It "skips a manager's upgrade when its pin reconciliation fails, and still upgrades the next" {
		# e.g. a stalled `choco pin list` that Invoke-PackageManagerCommand stopped: the bulk upgrade must not
		# run on pins that were never confirmed, nor wait on the same stuck choco.
		Mock Resolve-PackageManagers { @('Chocolatey', 'Scoop') }
		Mock Sync-AppPins { throw 'stalled' } -ParameterFilter { $PackageManager -eq 'Chocolatey' }

		Upgrade-All

		Should -Invoke choco -ParameterFilter { $args -contains 'upgrade' } -Times 0
		Should -Invoke scoop -ParameterFilter { $args -contains 'update' } -Times 1 -Exactly
		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "skips a manager whose CLI is not installed instead of failing on it" {
		Mock Resolve-PackageManagers { @('Chocolatey') }
		Mock Get-Command { $null } -ParameterFilter { $Name -eq 'choco' }

		Upgrade-All

		Should -Invoke choco -Times 0
		Should -Invoke Write-LogError -Times 0
	}

	It "runs the plain bulk update for Scoop and leaves pin handling to Sync-AppPins" {
		Mock Resolve-PackageManagers { @('Scoop') }

		Upgrade-All

		# No app-list juggling any more: the hold recorded by Sync-AppPins is what makes
		# `scoop update *` skip a pinned app, so the pin holds for a hand-run update too.
		Should -Invoke scoop -ParameterFilter { $args -contains 'update' -and $args -contains '*' } -Times 1 -Exactly
		Should -Invoke scoop -ParameterFilter { $args -contains 'export' } -Times 0
		Should -Invoke Get-PinnedApps -Times 0
	}

	It "reports success on a zero exit code" {
		Mock Resolve-PackageManagers { @('Scoop') }

		Upgrade-All

		Should -Invoke Write-LogSuccess -Times 1 -Exactly
		Should -Invoke Write-LogError -Times 0
	}

	It "reports the failing exit code when a manager's upgrade fails" {
		Mock Resolve-PackageManagers { @('Scoop') }
		Mock scoop { $global:LASTEXITCODE = 3 }

		Upgrade-All

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "does not carry one manager's failure over to the next" {
		Mock Resolve-PackageManagers { @('WinGet', 'Scoop') }
		Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Failed'; ExitCode = 3; Reason = 'why'; Unelevated = $false } }

		Upgrade-All

		# WinGet failed, Scoop succeeded - the per-iteration reset is what keeps Scoop from
		# inheriting WinGet's exit code.
		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}
}
