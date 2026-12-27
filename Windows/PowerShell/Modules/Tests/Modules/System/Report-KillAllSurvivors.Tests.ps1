#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Report-KillAllSurvivors.ps1"
	# Discovery and pattern matching are module siblings; loaded so Mock can attach - the tests
	# never let the discovery touch the real desktop.
	. "$FunctionsPath\Get-VisibleWindowProcess.ps1"
	. "$FunctionsPath\Test-WindowTitleMatch.ps1"
	. "$FunctionsPath\Resolve-VisibleWindowExclusions.ps1"

	# The locks of the machine running the suite must not decide a test.
	function Get-LockedWindow { param([object[]]$Lock) }

	# Windows as Get-VisibleWindowProcess returns them, one per title, handles counted from 1.
	function New-TestWindow {
		param([string[]]$Title)
		$handle = 0
		foreach ($text in $Title) {
			$handle++
			[PSCustomObject]@{ Handle = $handle; Title = $text }
		}
	}

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Report-KillAllSurvivors" {
	BeforeEach {
		Mock Write-Host { }
		Mock Write-LogWarning { }
		Mock Write-LogList { }
		Mock Get-VisibleWindowProcess { @() }
		Mock Get-LockedWindow { }

		$global:Configuration = @{
			Universal = @{
				VisibleWindowExclusions = @("WindowsTerminal", "MyWidgetApp")
			}
		}
	}

	It "returns nothing and prints nothing when the desktop is clean" {
		$result = @(Report-KillAllSurvivors)

		$result.Count | Should -Be 0
		Should -Invoke Write-LogWarning -Times 0
		Should -Invoke Write-LogList -Times 0
	}

	It "does not count the configured exclusions as survivors" {
		Mock Get-VisibleWindowProcess {
			@(
				[PSCustomObject]@{ ProcessName = "WindowsTerminal"; Id = 1; Windows = @(New-TestWindow "pwsh") },
				[PSCustomObject]@{ ProcessName = "MyWidgetApp"; Id = 2; Windows = @(New-TestWindow "MyWidgetApp") }
			)
		}

		@(Report-KillAllSurvivors).Count | Should -Be 0
		Should -Invoke Write-LogWarning -Times 0
	}

	It "counts a normally spared app as a survivor of a -Everything run" {
		$global:Configuration.KillAll = @{ EverythingExclusions = @("WindowsTerminal") }
		Mock Get-VisibleWindowProcess {
			@(
				[PSCustomObject]@{ ProcessName = "WindowsTerminal"; Id = 1; Windows = @(New-TestWindow "pwsh") },
				[PSCustomObject]@{ ProcessName = "MyWidgetApp"; Id = 2; Windows = @(New-TestWindow "MyWidgetApp") }
			)
		}

		$result = @(Report-KillAllSurvivors -Everything)

		$result.ProcessName | Should -Be @("MyWidgetApp")
	}

	It "reports every remaining window, one line each, and returns them" {
		Mock Get-VisibleWindowProcess {
			@(
				[PSCustomObject]@{ ProcessName = "firefox"; Id = 10; Windows = @(New-TestWindow "Close all tabs?", "Mail - Mozilla Firefox") },
				[PSCustomObject]@{ ProcessName = "Code"; Id = 11; Windows = @(New-TestWindow "Save changes?") }
			)
		}

		$result = @(Report-KillAllSurvivors)

		$result.Count | Should -Be 3
		$result[0].ProcessName | Should -Be "firefox"
		$result[0].Title | Should -Be "Close all tabs?"
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "^3 window\(s\) survived" }
		Should -Invoke Write-LogList -Times 1 -Exactly -ParameterFilter {
			@($Items).Count -eq 3 -and @($Items)[2] -match "Save changes\? \(Code, PID 11\)"
		}
	}

	It "does not count windows the run was told to keep" {
		Mock Get-VisibleWindowProcess {
			@([PSCustomObject]@{ ProcessName = "chrome"; Id = 20; Windows = @(New-TestWindow "YouTube - Google Chrome", "Docs - Google Chrome") })
		}

		$result = @(Report-KillAllSurvivors -Exclude "*YouTube*")

		# The kept window is expected; its sibling is a genuine survivor.
		$result.Count | Should -Be 1
		$result[0].Title | Should -Be "Docs - Google Chrome"
	}

	It "does not count a locked window, but does count its siblings" {
		Mock Get-VisibleWindowProcess {
			@([PSCustomObject]@{ ProcessName = "chrome"; Id = 20; Windows = @(New-TestWindow "YouTube - Google Chrome", "Docs - Google Chrome") })
		}
		Mock Get-LockedWindow { [PSCustomObject]@{ Handle = 1; ProcessId = 20; ProcessName = "chrome"; Title = "YouTube - Google Chrome" } }

		$result = @(Report-KillAllSurvivors)

		$result.Count | Should -Be 1
		$result[0].Title | Should -Be "Docs - Google Chrome"
	}

	It "matches exclusion patterns against the process name as well as the title" {
		Mock Get-VisibleWindowProcess {
			@([PSCustomObject]@{ ProcessName = "obsidian"; Id = 30; Windows = @(New-TestWindow "Notes") })
		}

		@(Report-KillAllSurvivors -Exclude "obsidian").Count | Should -Be 0
	}
}
