#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Get-LockedWindow.ps1"
	. "$FunctionsPath\Test-WindowLockMatch.ps1"
	. (Join-Path $ModuleRoot "System\Functions\Test-WindowTitleMatch.ps1")

	function Get-WindowLock { }
	function Get-LockableWindow { }
	function Test-WindowExists { param([IntPtr]$Handle, [int]$ProcessId) }

	function New-TestWindow {
		param($Handle, $Title, $ProcessName = 'firefox', $ProcessId = 1)
		[PSCustomObject]@{ Handle = [int64]$Handle; ProcessId = $ProcessId; ProcessName = $ProcessName; Title = $Title }
	}
}

Describe "Get-LockedWindow" {
	BeforeEach {
		Mock Get-LockableWindow {
			New-TestWindow -Handle 11 -Title 'Mail'
			New-TestWindow -Handle 12 -Title 'A song - YouTube'
		}
		Mock Test-WindowExists { $true }
	}

	It "looks at no window when nothing is locked" {
		Mock Get-WindowLock { }

		@(Get-LockedWindow).Count | Should -Be 0
		Should -Invoke Get-LockableWindow -Times 0
	}

	It "keeps a recorded window after its title changed, and returns the current title" {
		Mock Get-WindowLock { [PSCustomObject]@{ Name = 'Docs'; Pattern = ''; Windows = @(New-TestWindow -Handle 11 -Title 'Docs') } }

		$locked = @(Get-LockedWindow)

		$locked.Handle | Should -Be @(11)
		$locked[0].Title | Should -Be 'Mail'
		$locked[0].Lock.Name | Should -Be 'Docs'
	}

	It "covers a matching window that was opened after the lock" {
		Mock Get-WindowLock { [PSCustomObject]@{ Name = 'YouTube'; Pattern = 'YouTube'; Windows = @() } }

		@(Get-LockedWindow).Handle | Should -Be @(12)
	}

	It "keeps a window that is hidden in the tray under the title it was locked with" {
		Mock Get-WindowLock { [PSCustomObject]@{ Name = 'MyPlayer'; Pattern = ''; Windows = @(New-TestWindow -Handle 99 -Title 'MyPlayer' -ProcessName 'MyPlayer' -ProcessId 9) } }

		$locked = @(Get-LockedWindow)

		$locked.Handle | Should -Be @(99)
		$locked[0].Title | Should -Be 'MyPlayer'
	}

	It "drops a recorded window that was closed" {
		Mock Test-WindowExists { $false }
		Mock Get-WindowLock { [PSCustomObject]@{ Name = 'Docs'; Pattern = 'Docs'; Windows = @(New-TestWindow -Handle 11 -Title 'Docs') } }

		@(Get-LockedWindow).Count | Should -Be 0
	}

	It "returns a window that two locks cover once" {
		Mock Get-WindowLock {
			[PSCustomObject]@{ Name = 'YouTube'; Pattern = 'YouTube'; Windows = @(New-TestWindow -Handle 12 -Title 'YouTube') }
			[PSCustomObject]@{ Name = 'song'; Pattern = 'song'; Windows = @() }
		}

		@(Get-LockedWindow).Handle | Should -Be @(12)
	}
}
