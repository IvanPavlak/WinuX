#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Terminate-AllProcessesByName.ps1"
	. "$FunctionsPath\Get-ProcessLineage.ps1"
	# Loaded so Mock can attach - the tests never let it enumerate the real desktop.
	. "$FunctionsPath\Get-VisibleWindowProcess.ps1"
	. "$FunctionsPath\Resolve-VisibleWindowExclusions.ps1"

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
		# The IDs in here are made up: never wait for whatever really has them.
		Mock Wait-Process { }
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
				if ($Id) { return $script:appProcesses | Where-Object { $_.Id -in $Id -and $_.Id -notin $script:stoppedIds } }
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

	Context "When Everything is specified" {
		BeforeEach {
			# None of them has a window: an app hidden in the tray is found by name only.
			$script:running = @(
				[PSCustomObject]@{ ProcessName = "Code"; Id = 1; MainWindowTitle = ""; Parent = $null }
				[PSCustomObject]@{ ProcessName = "MyLauncher"; Id = 2; MainWindowTitle = ""; Parent = $null }
				[PSCustomObject]@{ ProcessName = "WindowsTerminal"; Id = 3; MainWindowTitle = ""; Parent = $null }
				[PSCustomObject]@{ ProcessName = "MyOtherApp"; Id = 4; MainWindowTitle = ""; Parent = $null }
			)
			Mock Get-Process {
				if ($Id) { return $script:running | Where-Object { $_.Id -in $Id -and $_.Id -notin $script:stoppedIds } }
				$script:running | Where-Object { $_.ProcessName -in $Name }
			}
			$script:stoppedIds = @()
			Mock Stop-Process { $script:stoppedIds += @($Id) }
			Mock Write-LogWarning { }
			$global:Configuration.Universal.VisibleWindowExclusions = @("WindowsTerminal", "MyLauncher")
			$global:Configuration.KillAll = @{ EverythingExclusions = @("windowsterminal") }
		}

		It "Should also terminate the normally spared apps, but not what survives it" {
			Terminate-AllProcessesByName -Everything

			$script:stoppedIds | Should -Be @(1, 2)
		}

		It "Should leave the normally spared apps alone without it" {
			Terminate-AllProcessesByName

			$script:stoppedIds | Should -Be @(1)
		}

		It "Should terminate them even when no process names are configured" {
			$global:Configuration.Universal.TerminateProcessNames = @()

			Terminate-AllProcessesByName -Everything

			$script:stoppedIds | Should -Be @(2)
		}

		It "Should keep what survives it even when it is a configured process name" {
			$global:Configuration.KillAll = @{ EverythingExclusions = @("windowsterminal", "code") }

			Terminate-AllProcessesByName -Everything

			$script:stoppedIds | Should -Be @(2)
		}

		It "Should still spare one with a locked window" {
			Mock Get-LockedWindow { [PSCustomObject]@{ Handle = 9; ProcessId = 2; ProcessName = "MyLauncher"; Title = "Launcher" } }

			Terminate-AllProcessesByName -Everything

			$script:stoppedIds | Should -Be @(1)
		}

		It "Should leave them alone when no list says what survives" {
			# The normally spared names include the terminal running the cleanup.
			$global:Configuration.KillAll = @{ }

			Terminate-AllProcessesByName -Everything

			$script:stoppedIds | Should -Be @(1)
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "KillAll\.EverythingExclusions" }
		}
	}

	Context "After terminating" {
		BeforeEach {
			$script:running = @(
				[PSCustomObject]@{ ProcessName = "MyAgent"; Id = 1; MainWindowTitle = ""; Parent = $null }
				[PSCustomObject]@{ ProcessName = "MyLauncher"; Id = 2; MainWindowTitle = ""; Parent = $null }
				[PSCustomObject]@{ ProcessName = "MyLauncher"; Id = 3; MainWindowTitle = "Launcher"; Parent = $null }
			)
			# Which of them ignore the stop, as an app does that runs as administrator.
			$script:refusingIds = @()
			$script:stoppedIds = @()
			Mock Stop-Process { $script:stoppedIds += @($Id | Where-Object { $_ -notin $script:refusingIds }) }
			Mock Get-Process {
				if ($Id) { return $script:running | Where-Object { $_.Id -in $Id -and $_.Id -notin $script:stoppedIds } }
				$script:running | Where-Object { $_.ProcessName -in $Name }
			}
			Mock Write-LogWarning { }
			Mock Write-LogSuccess { }
			Mock Write-LogList { }
			$global:Configuration.Universal.TerminateProcessNames = @("MyAgent", "MyLauncher")
		}

		It "Should wait for the processes and declare success when all are gone" {
			$result = Terminate-AllProcessesByName -PassThru

			$result | Should -BeNullOrEmpty
			Should -Invoke Wait-Process -Times 1 -Exactly -ParameterFilter { "$Id" -eq "1 2 3" }
			Should -Invoke Write-LogSuccess -Times 1 -Exactly
			Should -Invoke Write-LogWarning -Times 0
		}

		It "Should report a process that is still running instead of declaring success" {
			$script:refusingIds = @(2)

			$result = @(Terminate-AllProcessesByName -PassThru)

			$result.Count | Should -Be 1
			$result[0].ProcessName | Should -Be "MyLauncher"
			$result[0].Id | Should -Be 2
			Should -Invoke Write-LogSuccess -Times 0
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "1 named process\(es\) could not be terminated" }
			Should -Invoke Write-LogList -Times 1 -Exactly -ParameterFilter { @($Items).Count -eq 1 -and $Items -match "MyLauncher \[PID => 2\]" }
		}

		It "Should not report a process that was meant to stay" {
			Mock Get-LockedWindow { [PSCustomObject]@{ Handle = 9; ProcessId = 3; ProcessName = "MyLauncher"; Title = "Launcher" } }

			Terminate-AllProcessesByName -PassThru | Should -BeNullOrEmpty

			$script:stoppedIds | Should -Be @(1, 2)
			Should -Invoke Write-LogSuccess -Times 1 -Exactly
			Should -Invoke Write-LogWarning -Times 0
		}

		It "Should return nothing without -PassThru" {
			$script:refusingIds = @(2)

			Terminate-AllProcessesByName | Should -BeNullOrEmpty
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
			Should -Invoke Get-Process -Times 2 -Exactly -ParameterFilter { $Name }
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
