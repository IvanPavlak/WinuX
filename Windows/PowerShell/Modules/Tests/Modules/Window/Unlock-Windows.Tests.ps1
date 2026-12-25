#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Unlock-Windows.ps1"
	. "$FunctionsPath\Test-WindowLockMatch.ps1"
	. (Join-Path $ModuleRoot "System\Functions\Test-WindowTitleMatch.ps1")
	. (Join-Path $ModuleRoot "Helper\Functions\Get-UniqueLabel.ps1")

	function Get-WindowLock { }
	function Get-LockedWindow { param([object[]]$Lock) }
	function Save-WindowLock { param([object[]]$Lock) }
	function Resolve-Selection { param($InputObject, $OptionList, $MenuTitle, $PromptMessage, [switch]$AllowEmptyPromptResponse, [switch]$AllowMultipleSelections) }
}

Describe "Unlock-Windows" {
	BeforeEach {
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogList { }
		Mock Get-WindowLock {
			[PSCustomObject]@{ Name = 'YouTube'; Pattern = 'YouTube'; Until = 'Login'; Windows = @() }
			[PSCustomObject]@{ Name = 'Mail'; Pattern = ''; Until = 'Session'; Windows = @() }
		}
		# The picked window shows something else by now.
		Mock Get-LockedWindow {
			if ($Lock[0].Name -eq 'Mail') { [PSCustomObject]@{ Handle = 11; ProcessId = 1; ProcessName = 'firefox'; Title = 'Calendar' } }
		}
		$script:saved = $null
		Mock Save-WindowLock { $script:saved = @($Lock) }
		Mock Resolve-Selection { }
	}

	It "says so when nothing is locked" {
		Mock Get-WindowLock { }

		Unlock-Windows -All

		Should -Invoke Save-WindowLock -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "releases everything with -All" {
		Unlock-Windows -All

		$script:saved.Count | Should -Be 0
		Should -Invoke Save-WindowLock -Times 1 -Exactly
	}

	It "releases a lock by <Case>" -ForEach @(
		@{ Case = 'its name'; Name = 'youtube'; Remaining = 'Mail' }
		@{ Case = 'the title its window has now'; Name = 'Calendar'; Remaining = 'YouTube' }
		@{ Case = 'the process of its window'; Name = 'firefox'; Remaining = 'YouTube' }
	) {
		Unlock-Windows $Name

		$script:saved.Name | Should -Be @($Remaining)
	}

	It "warns and changes nothing when no lock matches" {
		Unlock-Windows "Podcast"

		Should -Invoke Save-WindowLock -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match 'Podcast' }
	}

	It "offers the locks with their end and releases the picked one" {
		Mock Resolve-Selection { 'Mail (until its shell closes)' }

		Unlock-Windows

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter {
			($OptionList -join '|') -eq 'YouTube (until you sign out)|Mail (until its shell closes)'
		}
		$script:saved.Name | Should -Be @('YouTube')
	}

	It "releases nothing when the menu is cancelled" {
		Mock Resolve-Selection { $null }

		Unlock-Windows

		Should -Invoke Save-WindowLock -Times 0
	}

	It "does not claim success when the locks cannot be saved" {
		Mock Save-WindowLock { throw "disk full" }

		Unlock-Windows -All

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}
}
