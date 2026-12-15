#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Reset-FancyZonesDesktopAssignment.ps1"

	# Stubbed so Mock can attach in a dot-sourced unit and without the VirtualDesktop module.
	# No test reads or clears a real window's marker or switches a real desktop.
	function Get-FancyZonesWindowAssignment { param([IntPtr]$WindowHandle) }
	function Clear-FancyZonesWindowAssignment { param([IntPtr]$WindowHandle) }
	function Get-CurrentVirtualDesktopIndex { }
	function Get-VirtualDesktopCount { }
	function Switch-VirtualDesktop { param([int]$Index, [int]$TimeoutMs, [int]$MaxAttempts) }
}

Describe "Reset-FancyZonesDesktopAssignment" {
	BeforeEach {
		Mock Write-LogDebug { }
		Mock Get-FancyZonesWindowAssignment { [uint64]0 }
		Mock Clear-FancyZonesWindowAssignment { $true }
		Mock Get-CurrentVirtualDesktopIndex { 1 }
		Mock Get-VirtualDesktopCount { 3 }
		Mock Switch-VirtualDesktop { $true }
	}

	It "changes nothing when no window carries a marker" {
		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11, [IntPtr]12) -DesktopIndex 1

		$result.Cleared | Should -Be 0
		$result.SwitchedAway | Should -BeFalse
		Should -Invoke Clear-FancyZonesWindowAssignment -Times 0 -Exactly
		Should -Invoke Switch-VirtualDesktop -Times 0 -Exactly
	}

	It "clears only the windows that carry a marker" {
		Mock Get-FancyZonesWindowAssignment { [uint64]4 } -ParameterFilter { $WindowHandle -eq [IntPtr]12 }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11, [IntPtr]12) -DesktopIndex 0
		$result.Cleared | Should -Be 1
		Should -Invoke Clear-FancyZonesWindowAssignment -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]12 }
	}

	It "moves off the showing desktop to the one before it so the caller enters it fresh" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 1

		$result.SwitchedAway | Should -BeTrue
		Should -Invoke Switch-VirtualDesktop -Times 1 -Exactly -ParameterFilter { $Index -eq 0 }
	}

	It "moves to the second desktop when the showing desktop is the first" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Get-CurrentVirtualDesktopIndex { 0 }

		$null = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 0

		Should -Invoke Switch-VirtualDesktop -Times 1 -Exactly -ParameterFilter { $Index -eq 1 }
	}

	It "does not switch when the desktop is not the one showing - the caller's switch enters it fresh" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Get-CurrentVirtualDesktopIndex { 0 }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 2

		$result.Cleared | Should -Be 1
		$result.SwitchedAway | Should -BeFalse
		Should -Invoke Switch-VirtualDesktop -Times 0 -Exactly
	}

	It "still clears but stays put when there is only one desktop" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Get-CurrentVirtualDesktopIndex { 0 }
		Mock Get-VirtualDesktopCount { 1 }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 0

		$result.Cleared | Should -Be 1
		$result.SwitchedAway | Should -BeFalse
		Should -Invoke Switch-VirtualDesktop -Times 0 -Exactly
	}

	It "reports no switch instead of throwing when the desktop cannot be read" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Get-CurrentVirtualDesktopIndex { throw 'virtual desktop COM unavailable' }

		{ $script:resetResult = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 0 } | Should -Not -Throw
		$script:resetResult.Cleared | Should -Be 1
		$script:resetResult.SwitchedAway | Should -BeFalse
	}

	It "reports no switch when the switch away fails" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Switch-VirtualDesktop { $false }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 1

		$result.Cleared | Should -Be 1
		$result.SwitchedAway | Should -BeFalse
		Should -Invoke Switch-VirtualDesktop -Times 1 -Exactly
	}

	It "does not count a window whose marker could not be cleared, and stays put when none was" {
		Mock Get-FancyZonesWindowAssignment { [uint64]1 }
		Mock Clear-FancyZonesWindowAssignment { $false }

		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @([IntPtr]11) -DesktopIndex 1

		$result.Cleared | Should -Be 0
		$result.SwitchedAway | Should -BeFalse
		Should -Invoke Switch-VirtualDesktop -Times 0 -Exactly
	}

	It "accepts an empty window list" {
		$result = Reset-FancyZonesDesktopAssignment -WindowHandle @() -DesktopIndex 0
		$result.Cleared | Should -Be 0
	}
}
