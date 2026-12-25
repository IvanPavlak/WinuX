#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Terminate-AllProcessesByName.ps1"
	. "$FunctionsPath\Get-ProcessLineage.ps1"
	# Loaded so Mock can attach - the tests never let it enumerate the real desktop.
	. "$FunctionsPath\Get-VisibleWindowProcess.ps1"

	# Stub Test-WindowTitleMatch since it's from the same module
	function Test-WindowTitleMatch { param($ProcessName, $WindowTitle, $Patterns) $false }

	# The locks of the machine running the suite must not decide a test.
	function Get-LockedWindow { param([object[]]$Lock) }

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Terminate-AllProcessesByName" {
	BeforeEach {
		Mock Write-Host { }
		Mock Stop-Process { }
		Mock Get-LockedWindow { }
		Mock Get-VisibleWindowProcess { @() }

		$global:Configuration = @{
			Universal = @{
				TerminateProcessNames = @("Code")
			}
		}
	}

	Context "When target processes are running" {
		It "Should terminate found processes" {
			$mockProcess = [PSCustomObject]@{ ProcessName = "Code"; Id = 1234; MainWindowTitle = "file.ps1 - VS Code" }
			Mock Get-Process { $mockProcess } -ParameterFilter { $Name -eq "Code" }
			Mock Get-Process { $null } -ParameterFilter { $Name -ne "Code" }

			Terminate-AllProcessesByName

			Should -Invoke Stop-Process -Times 1 -Exactly
		}
	}

	Context "When no target processes are running" {
		It "Should not call Stop-Process" {
			Mock Get-Process { $null }

			Terminate-AllProcessesByName

			Should -Invoke Stop-Process -Times 0
		}
	}

	Context "When Exclude patterns are provided" {
		It "Should skip processes matching exclusion patterns" {
			$mockProcess = [PSCustomObject]@{ ProcessName = "Code"; Id = 1234; MainWindowTitle = "Important Project - VS Code" }
			Mock Get-Process { $mockProcess } -ParameterFilter { $Name -eq "Code" }
			Mock Get-Process { $null } -ParameterFilter { $Name -ne "Code" }
			Mock Test-WindowTitleMatch { $true } -ParameterFilter { $Patterns -contains "*Important*" }

			Terminate-AllProcessesByName -Exclude "*Important*"

			Should -Invoke Stop-Process -Times 0
		}

		It "Should terminate processes that don't match exclusion patterns" {
			$mockProcess1 = [PSCustomObject]@{ ProcessName = "Code"; Id = 1; MainWindowTitle = "Excluded Project" }
			$mockProcess2 = [PSCustomObject]@{ ProcessName = "Code"; Id = 2; MainWindowTitle = "Other Project" }
			Mock Get-Process { @($mockProcess1, $mockProcess2) } -ParameterFilter { $Name -eq "Code" }
			Mock Get-Process { $null } -ParameterFilter { $Name -ne "Code" }
			Mock Test-WindowTitleMatch {
				param($ProcessName, $WindowTitle, $Patterns)
				$WindowTitle -eq "Excluded Project"
			}

			Terminate-AllProcessesByName -Exclude "*Excluded*"

			Should -Invoke Stop-Process -Times 1
		}
	}

	Context "When a process of a multi-process app owns a window that has to stay" {
		BeforeEach {
			# One app: a service above the process with the window, two helpers below it. And a second,
			# separate instance of the same program.
			$service = [PSCustomObject]@{ ProcessName = "MyService"; Id = 10; MainWindowTitle = ""; Parent = $null }
			$window = [PSCustomObject]@{ ProcessName = "MyEditor"; Id = 20; MainWindowTitle = "Scratch"; Parent = $service }
			$helper = [PSCustomObject]@{ ProcessName = "MyEditor"; Id = 21; MainWindowTitle = ""; Parent = $window }
			$subHelper = [PSCustomObject]@{ ProcessName = "MyEditor"; Id = 22; MainWindowTitle = ""; Parent = $helper }
			$other = [PSCustomObject]@{ ProcessName = "MyEditor"; Id = 30; MainWindowTitle = "Other"; Parent = $null }
			$script:appProcesses = @($service, $window, $helper, $subHelper, $other)

			Mock Get-Process {
				if ($Id) { return $script:appProcesses | Where-Object { $_.Id -in $Id } }
				$script:appProcesses | Where-Object { $_.ProcessName -in $Name }
			}
			$script:stoppedIds = @()
			Mock Stop-Process { $script:stoppedIds += @($Id) }
			$global:Configuration.Universal.TerminateProcessNames = @("MyService", "MyEditor")
		}

		It "Should spare the whole app when any of its windows matches -Exclude" {
			# The matching window is not the front one, so the process itself does not report its title.
			Mock Get-VisibleWindowProcess {
				@([PSCustomObject]@{ ProcessName = "MyEditor"; Id = 20; WindowTitles = @("Scratch", "Important Project"); MainWindowTitle = "Scratch" })
			}
			Mock Test-WindowTitleMatch { $WindowTitle -eq "Important Project" }

			Terminate-AllProcessesByName -Exclude "*Important*"

			$script:stoppedIds | Should -Be @(30)
		}

		It "Should spare the whole app when one of its windows is locked" {
			Mock Get-LockedWindow { [PSCustomObject]@{ Handle = 1; ProcessId = 20; ProcessName = "MyEditor"; Title = "Scratch" } }

			Terminate-AllProcessesByName

			$script:stoppedIds | Should -Be @(30)
		}

		It "Should not spare a listed app for having been started from a locked one" {
			$launcher = [PSCustomObject]@{ ProcessName = "MyLauncher"; Id = 5; MainWindowTitle = "Launcher"; Parent = $null }
			$script:appProcesses[4].Parent = $launcher
			$script:appProcesses += $launcher
			Mock Get-LockedWindow { [PSCustomObject]@{ Handle = 1; ProcessId = 5; ProcessName = "MyLauncher"; Title = "Launcher" } }

			Terminate-AllProcessesByName

			$script:stoppedIds | Sort-Object | Should -Be @(10, 20, 21, 22, 30)
		}
	}

	Context "Configuration-driven target list" {
		It "Should terminate every process name in the configured list" {
			$global:Configuration = @{
				Universal = @{
					TerminateProcessNames = @("Code", "notepad")
				}
			}
			Mock Get-Process { [PSCustomObject]@{ ProcessName = $Name; Id = 1; MainWindowTitle = "Window" } }

			Terminate-AllProcessesByName

			Should -Invoke Stop-Process -Times 2 -Exactly
			Should -Invoke Get-Process -Times 2 -Exactly
		}

		It "Should terminate nothing when no process names are configured" {
			$global:Configuration = @{ Universal = @{ } }
			Mock Get-Process { [PSCustomObject]@{ ProcessName = "Code"; Id = 1; MainWindowTitle = "Window" } }

			Terminate-AllProcessesByName

			Should -Invoke Stop-Process -Times 0
			Should -Invoke Get-Process -Times 0
		}

		It "Should terminate nothing when the configured list is empty" {
			$global:Configuration = @{
				Universal = @{
					TerminateProcessNames = @()
				}
			}
			Mock Get-Process { [PSCustomObject]@{ ProcessName = "Code"; Id = 1; MainWindowTitle = "Window" } }

			Terminate-AllProcessesByName

			Should -Invoke Stop-Process -Times 0
			Should -Invoke Get-Process -Times 0
		}
	}
}
