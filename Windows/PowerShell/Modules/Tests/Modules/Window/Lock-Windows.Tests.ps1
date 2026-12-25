#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Lock-Windows.ps1"
	. "$FunctionsPath\Test-WindowLockMatch.ps1"
	. (Join-Path $ModuleRoot "System\Functions\Test-WindowTitleMatch.ps1")
	. (Join-Path $ModuleRoot "Helper\Functions\Get-UniqueLabel.ps1")

	function Get-LockableWindow { }
	function Get-WindowLock { }
	function Save-WindowLock { param([object[]]$Lock) }
	function Resolve-Selection { param($InputObject, $OptionList, $MenuTitle, $PromptMessage, [switch]$AllowEmptyPromptResponse, [switch]$AllowMultipleSelections) }

	function New-TestWindow {
		param($Handle, $Title, $ProcessName = 'firefox')
		[PSCustomObject]@{ Handle = [int64]$Handle; ProcessId = 1; ProcessName = $ProcessName; Title = $Title }
	}
}

Describe "Lock-Windows" {
	BeforeEach {
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogList { }
		Mock Get-LockableWindow {
			New-TestWindow -Handle 11 -Title 'Mail'
			New-TestWindow -Handle 12 -Title 'New Tab'
			New-TestWindow -Handle 13 -Title 'New Tab'
			New-TestWindow -Handle 14 -Title 'A song - YouTube'
		}
		Mock Get-WindowLock { }
		$script:saved = $null
		Mock Save-WindowLock { $script:saved = @($Lock) }
		Mock Resolve-Selection { }
	}

	Context "With a name" {
		It "locks the matching windows until sign-out by default" {
			Lock-Windows "YouTube"

			$script:saved.Count | Should -Be 1
			$script:saved[0].Name | Should -Be 'YouTube'
			$script:saved[0].Pattern | Should -Be 'YouTube'
			$script:saved[0].Until | Should -Be 'Login'
			$script:saved[0].ShellId | Should -Be $PID
			$script:saved[0].Windows.Handle | Should -Be @(14)
			Should -Invoke Resolve-Selection -Times 0
			Should -Invoke Write-LogWarning -Times 0
		}

		It "makes one lock per name and passes -Until on" {
			Lock-Windows -Windows "YouTube", "Mail" -Until Session

			$script:saved.Name | Should -Be @('YouTube', 'Mail')
			$script:saved.Until | Should -Be @('Session', 'Session')
		}

		It "keeps the lock and warns when nothing matches yet" {
			Lock-Windows "Podcast"

			$script:saved[0].Pattern | Should -Be 'Podcast'
			$script:saved[0].Windows.Count | Should -Be 0
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match 'Podcast' }
		}

		It "replaces the lock on the same name and keeps the others" {
			Mock Get-WindowLock {
				[PSCustomObject]@{ Name = 'youtube'; Pattern = 'youtube'; Until = 'Login'; Windows = @() }
				[PSCustomObject]@{ Name = 'Mail'; Pattern = ''; Until = 'Login'; Windows = @(New-TestWindow -Handle 11 -Title 'Mail') }
			}

			Lock-Windows "YouTube" -Until Session

			$script:saved.Name | Should -Be @('Mail', 'YouTube')
			$script:saved[1].Until | Should -Be 'Session'
		}
	}

	Context "With the menu" {
		It "offers every window on a row of its own" {
			Lock-Windows

			Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter {
				$AllowMultipleSelections -and $AllowEmptyPromptResponse -and
				($OptionList -join '|') -eq 'Mail (firefox)|New Tab (firefox)|New Tab (firefox) #2|A song - YouTube (firefox)'
			}
		}

		It "locks exactly the picked window, without a text" {
			Mock Resolve-Selection { 'New Tab (firefox) #2' }

			Lock-Windows

			$script:saved.Count | Should -Be 1
			$script:saved[0].Pattern | Should -BeNullOrEmpty
			$script:saved[0].Windows.Handle | Should -Be @(13)
		}

		It "replaces the lock of a window that is picked again" {
			Mock Resolve-Selection { 'Mail (firefox)' }
			Mock Get-WindowLock { [PSCustomObject]@{ Name = 'Old title'; Pattern = ''; Until = 'Login'; Windows = @(New-TestWindow -Handle 11 -Title 'Old title') } }

			Lock-Windows -Until Session

			$script:saved.Count | Should -Be 1
			$script:saved[0].Until | Should -Be 'Session'
		}

		It "locks nothing when the menu is cancelled" {
			Mock Resolve-Selection { $null }

			Lock-Windows

			Should -Invoke Save-WindowLock -Times 0
		}

		It "shows no menu when there is no window" {
			Mock Get-LockableWindow { }

			Lock-Windows

			Should -Invoke Resolve-Selection -Times 0
			Should -Invoke Save-WindowLock -Times 0
			Should -Invoke Write-LogWarning -Times 1 -Exactly
		}
	}

	It "does not claim success when the locks cannot be saved" {
		Mock Save-WindowLock { throw "disk full" }

		Lock-Windows "YouTube"

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}
}
