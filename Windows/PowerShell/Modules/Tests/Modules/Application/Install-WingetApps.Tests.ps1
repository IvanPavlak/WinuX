#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineSpecificPaths = $global:MachineSpecificPaths

	$AppFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
	. "$AppFunctionsPath\Install-WingetApps.ps1"
	# Dot-source the machine-scope gate so the Machine-column filtering resolves even in
	# sessions whose imported Bootstrap module predates the Test-MachineTypeScope export.
	. (Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions\Test-MachineTypeScope.ps1")
	# Same reason for the layered CSV reader the installer now reads through.
	. (Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions\Import-AppCsv.ps1")
	# Dot-sourced so they exist to Mock: every short winget call goes through them, so they are the
	# seam observed here, never winget itself.
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Invoke-PackageManagerCommand.ps1")
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Get-WinGetPinnedIds.ps1")
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Get-WinGetInstalledApps.ps1")
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Invoke-WinGetPackage.ps1")
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Show-PackageSummary.ps1")
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineSpecificPaths = $script:OriginalMachineSpecificPaths
}

Describe "Install-WingetApps" {
	BeforeEach {
		Mock Write-Host { }
		Mock Test-AdminPrivileges { }
		Mock DetermineMachineType { 'Laptop' }
		Mock Invoke-PackageManagerCommand { @() }
		Mock Get-WinGetPinnedIds { @() }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Show-PackageSummary { }
		Mock Get-WinGetInstalledApps { }
		Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Installed'; ExitCode = 0; Reason = ''; Unelevated = $false } }

		$global:MachineSpecificPaths = @{ Projects = @{ Self = @{ Root = $TestDrive } } }
		$global:Configuration = @{ BootstrapConfig = @{ DataFiles = @{ WinGetApps = 'winget.csv' } } }
	}

	It "installs only the apps whose row matches the machine" {
		$csv = @'
App,Machine,Version,Scope,Interactive,Source
Git.Git,Laptop,Latest,d,n,w
XP9KHM4BK9FZ7Q,PC,Latest,d,n,s
'@
		Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv

		Install-WinGetApps

		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Git.Git' -and $Action -eq 'Install' -and $Source -eq 'winget' }
	}

	It "reports unknown machine tokens via Write-LogError and skips the row" {
		$global:Configuration.ValidMachineTypes = @('PC', 'Laptop', 'Work', 'Test')
		Mock Write-LogError { }
		$csv = @'
App,Machine,Version,Scope,Interactive,Source
Git.Git,Labtop,Latest,d,n,w
'@
		Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv

		Install-WinGetApps

		Should -Invoke Write-LogError -ParameterFilter { $Message -like '*Labtop*' }
		Should -Invoke Invoke-WinGetPackage -Times 0
	}

	Context "pins" {
		BeforeEach {
			$csv = @'
App,Machine,Version,Scope,Interactive,Source
Git.Git,All,Latest,d,n,w
Pinned.App,All,1.2.3,d,n,w
'@
			Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv
		}

		It "reads the pins of the Latest apps in one call, never the version-locked ones" {
			Install-WinGetApps

			Should -Invoke Get-WinGetPinnedIds -Times 1 -Exactly -ParameterFilter { ($AppId -join ',') -eq 'Git.Git' }
		}

		It "removes a leftover pin from an app back to Latest before installing it" {
			Mock Get-WinGetPinnedIds { 'Git.Git' }

			Install-WinGetApps

			Should -Invoke Invoke-PackageManagerCommand -Times 1 -Exactly -ParameterFilter {
				$PackageManager -eq 'WinGet' -and $Arguments[0] -eq 'pin' -and $Arguments -contains 'remove' -and $Arguments -contains 'Git.Git'
			}
		}

		It "removes no pin when none is left over" {
			Install-WinGetApps

			Should -Invoke Invoke-PackageManagerCommand -Times 0 -ParameterFilter { $Arguments -contains 'remove' }
		}

		It "still installs every app when the pin listing stalls" {
			# A stalled read leaves the pins as they are; it must not stop the installs.
			Mock Get-WinGetPinnedIds { throw 'stalled' }

			Install-WinGetApps

			Should -Invoke Invoke-PackageManagerCommand -Times 0 -ParameterFilter { $Arguments -contains 'remove' }
			Should -Invoke Invoke-WinGetPackage -Times 2 -Exactly
		}
	}

	Context "what is already on the machine" {
		BeforeEach {
			$csv = @'
App,Machine,Version,Scope,Interactive,Source
Missing.App,All,Latest,m,n,w
Current.App,All,Latest,m,n,w
Old.App,All,Latest,m,n,w
Pinned.Old,All,1.2.3,d,n,w
Pinned.Missing,All,1.2.3,u,n,w
'@
			Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv
			Mock Get-WinGetInstalledApps {
				[pscustomobject]@{ Id = 'current.app'; Version = '2.0'; Source = 'winget'; UpdateAvailable = $false }
				[pscustomobject]@{ Id = 'Old.App'; Version = '1.0'; Source = 'winget'; UpdateAvailable = $true }
				[pscustomobject]@{ Id = 'Pinned.Old'; Version = '1.0'; Source = 'winget'; UpdateAvailable = $true }
			}
		}

		It "installs a missing app in the scope of its row, at the pinned version if there is one" {
			Install-WinGetApps

			Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Missing.App' -and $Action -eq 'Install' -and $Scope -eq 'machine' -and -not $Version }
			Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Pinned.Missing' -and $Action -eq 'Install' -and $Scope -eq 'user' -and $Version -eq '1.2.3' }
		}

		It "updates an installed app where it is, never installing a second copy in the scope of its row" {
			Install-WinGetApps

			Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Old.App' -and $Action -eq 'Upgrade' -and -not $Scope }
			Should -Invoke Invoke-WinGetPackage -Times 0 -ParameterFilter { $AppId -eq 'Old.App' -and $Action -eq 'Install' }
		}

		It "runs nothing for a current app, nor for a pinned one that is installed at another version" {
			Install-WinGetApps

			Should -Invoke Invoke-WinGetPackage -Times 0 -ParameterFilter { $AppId -in 'Current.App', 'Pinned.Old' }
		}

		It "warns about an installed app winget cannot update, and calls only a real failure FAILED" {
			Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'NotSupported'; ExitCode = -1978335090; Reason = 'why'; Unelevated = $false } } -ParameterFilter { $AppId -eq 'Old.App' }
			Install-WinGetApps
			Should -Invoke Write-LogError -Times 0
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*cannot update*Old.App*' }

			Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Failed'; ExitCode = -1978335090; Reason = 'why'; Unelevated = $false } } -ParameterFilter { $AppId -eq 'Old.App' }
			Install-WinGetApps
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*Update FAILED*Old.App*' }
		}

		It "returns one result per app with -PassThru, and leaves the summary to the caller" {
			$results = @(Install-WinGetApps -PassThru)

			$results.Count | Should -Be 5
			($results | Where-Object App -EQ 'Current.App').Outcome | Should -Be 'Current'
			($results | Where-Object App -EQ 'Pinned.Old').Outcome | Should -Be 'Pinned'
			Should -Invoke Show-PackageSummary -Times 0
		}

		It "removes a leftover pin before it reads the updates, since winget lists none for a pinned app" {
			$script:Order = [System.Collections.Generic.List[string]]::new()
			Mock Get-WinGetPinnedIds { 'Old.App' }
			Mock Invoke-PackageManagerCommand { $script:Order.Add('unpin') } -ParameterFilter { $Arguments -contains 'remove' }
			Mock Get-WinGetInstalledApps { $script:Order.Add('read') }

			Install-WinGetApps

			$script:Order | Should -Be @('unpin', 'read')
		}

		It "installs only what a lookup finds missing when the installed apps cannot be read" {
			Mock Get-WinGetInstalledApps { throw 'stalled' }
			Mock Invoke-PackageManagerCommand { $global:LASTEXITCODE = if ($Arguments -contains 'Missing.App') { 1 } else { 0 } } -ParameterFilter { $Arguments[0] -eq 'list' }

			$results = @(Install-WinGetApps -PassThru)

			Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
			Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Missing.App' -and $Action -eq 'Install' }
			($results | Where-Object App -EQ 'Old.App').Outcome | Should -Be 'Failed'
		}
	}

	Context "presence check after a non-zero install exit code" {
		BeforeEach {
			$csv = @'
App,Machine,Version,Scope,Interactive,Source
Git.Git,All,Latest,d,n,w
'@
			Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv
			Mock Write-LogError { }
			Mock Write-LogSuccess { }
			Mock Invoke-WinGetPackage { [pscustomobject]@{ Manager = 'WinGet'; App = $AppId; Action = $Action; Outcome = 'Failed'; ExitCode = 1; Reason = 'why'; Unelevated = $false } }
		}

		It "counts the app as installed when winget list finds it" {
			Mock Invoke-PackageManagerCommand { $global:LASTEXITCODE = 0 } -ParameterFilter { $Arguments[0] -eq 'list' }

			Install-WinGetApps

			Should -Invoke Write-LogError -Times 0 -ParameterFilter { $Message -like '*Install FAILED*' }
		}

		It "reports the install as failed when winget list does not find the app" {
			Mock Invoke-PackageManagerCommand { $global:LASTEXITCODE = 1 } -ParameterFilter { $Arguments[0] -eq 'list' }

			Install-WinGetApps

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*Install FAILED*Git.Git*' }
		}

		It "reports the install as failed when the check itself stalls" {
			Mock Invoke-PackageManagerCommand { throw 'stalled' } -ParameterFilter { $Arguments[0] -eq 'list' }

			Install-WinGetApps

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*Install FAILED*Git.Git*' }
		}
	}

	It "goes on to the installs when priming a source agreement stalls" {
		$csv = @'
App,Machine,Version,Scope,Interactive,Source
Git.Git,All,Latest,d,n,w
'@
		Set-Content -Path (Join-Path $TestDrive 'winget.csv') -Value $csv
		Mock Invoke-PackageManagerCommand { throw 'stalled' } -ParameterFilter { $Arguments[0] -eq 'search' }

		Install-WinGetApps

		Should -Invoke Invoke-PackageManagerCommand -Times 2 -Exactly -ParameterFilter { $Arguments[0] -eq 'search' }
		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly
		Should -Invoke Invoke-WinGetPackage -Times 1 -Exactly -ParameterFilter { $AppId -eq 'Git.Git' -and $Action -eq 'Install' -and $Source -eq 'winget' }
	}
}
