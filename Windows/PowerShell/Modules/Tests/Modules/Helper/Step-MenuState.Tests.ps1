#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-MenuRow.ps1"
	. "$ModuleRoot\Helper\Functions\Step-MenuState.ps1"

	# Presses keys on a menu of five options. A key is a ConsoleKey name; "'text" types text.
	function Invoke-MenuKeys {
		param([string[]]$Keys, [switch]$Multiple, [int]$Default = -1, [int]$Count = 5, [int[]]$Depth, [int[]]$Open, [switch]$EnterOpensGroup)

		$state = [PSCustomObject]@{
			Count = $Count; Multiple = [bool]$Multiple; Default = $Default; Highlight = $Default; Ticked = @(); Text = ''; Done = $false; Depth = $Depth; Open = $Open; StartOpen = $Open; EnterOpensGroup = [bool]$EnterOpensGroup
		}
		foreach ($key in $Keys) {
			$presses = if ($key.StartsWith("'")) {
				foreach ($character in $key.Substring(1).ToCharArray()) { [ConsoleKeyInfo]::new($character, [ConsoleKey]::None, $false, $false, $false) }
			}
			else {
				$character = switch ($key) { 'Enter' { "`r" } 'Escape' { [char]27 } 'Backspace' { "`b" } 'Spacebar' { ' ' } default { [char]0 } }
				[ConsoleKeyInfo]::new($character, [ConsoleKey]$key, $false, $false, $false)
			}
			foreach ($press in $presses) { $state = Step-MenuState -State $state -Key $press -PageSize 2 }
		}
		return $state
	}
}

Describe "Step-MenuState" {
	Context "Moving the highlight" {
		It "ends at <Expected> after <Keys> from default <Default>" -ForEach @(
			@{ Keys = @('DownArrow'); Default = -1; Expected = 0 }
			@{ Keys = @('UpArrow'); Default = -1; Expected = 4 }
			@{ Keys = @('DownArrow', 'DownArrow'); Default = -1; Expected = 1 }
			@{ Keys = @('DownArrow'); Default = 4; Expected = 0 }
			@{ Keys = @('UpArrow'); Default = 0; Expected = 4 }
			@{ Keys = @('Home'); Default = 3; Expected = 0 }
			@{ Keys = @('End'); Default = 0; Expected = 4 }
			@{ Keys = @('PageDown'); Default = 0; Expected = 2 }
			@{ Keys = @('PageDown'); Default = 3; Expected = 4 }
			@{ Keys = @('PageUp'); Default = 4; Expected = 2 }
			@{ Keys = @('PageUp'); Default = 1; Expected = 0 }
			@{ Keys = @('PageDown'); Default = -1; Expected = 0 }
			@{ Keys = @('PageUp'); Default = -1; Expected = 4 }
			@{ Keys = @('F5', 'LeftArrow', 'Tab'); Default = 2; Expected = 2 }
		) {
			(Invoke-MenuKeys -Keys $Keys -Default $Default).Highlight | Should -Be $Expected
		}

		It "stays without a highlight in an empty menu" {
			(Invoke-MenuKeys -Keys 'DownArrow', 'End' -Count 0).Highlight | Should -Be -1
		}

		It "clears typed text" {
			$state = Invoke-MenuKeys -Keys "'12", 'DownArrow'
			$state.Text | Should -BeExactly ''
			$state.Highlight | Should -Be 0
		}
	}

	Context "Ticking" {
		It "ticks and unticks the highlighted option" {
			$state = Invoke-MenuKeys -Multiple -Keys 'DownArrow', 'Spacebar', 'DownArrow', 'Spacebar', 'DownArrow', 'Spacebar', 'UpArrow', 'Spacebar'
			@($state.Ticked | Sort-Object) | Should -Be @(0, 2)
		}

		It "ticks again after the last tick was taken away" {
			$state = Invoke-MenuKeys -Multiple -Keys 'DownArrow', 'Spacebar', 'Spacebar', 'DownArrow', 'Spacebar'
			$state.Ticked.Count | Should -Be 1
			$state.Ticked[0] | Should -Be 1
		}

		It "does nothing in a menu that takes one, or without a highlight" {
			(Invoke-MenuKeys -Keys 'DownArrow', 'Spacebar').Ticked.Count | Should -Be 0
			$state = Invoke-MenuKeys -Multiple -Keys 'Spacebar'
			$state.Ticked.Count | Should -Be 0
			$state.Text | Should -BeExactly ''
		}
	}

	# 0 A, 1 A.1, 2 A.1.1, 3 A.2, 4 B, 5 B.1, 6 C
	Context "Groups" {
		It "<Name>" -ForEach @(
			@{ Name = 'skips what is inside a closed group'; Keys = @('DownArrow', 'DownArrow'); Open = @(); At = 4; Now = @() }
			@{ Name = 'wraps to the last option shown'; Keys = @('UpArrow', 'UpArrow'); Open = @(); At = 4; Now = @() }
			@{ Name = 'opens with Right and stays on the group'; Keys = @('DownArrow', 'RightArrow'); Open = @(); At = 0; Now = @(0) }
			@{ Name = 'moves into an opened group'; Keys = @('DownArrow', 'RightArrow', 'DownArrow'); Open = @(); At = 1; Now = @(0) }
			@{ Name = 'leaves an open group alone on Right'; Keys = @('DownArrow', 'RightArrow'); Open = @(0); At = 0; Now = @(0) }
			@{ Name = 'does nothing on Right without a group'; Keys = @('End', 'RightArrow'); Open = @(); At = 6; Now = @() }
			@{ Name = 'closes with Left'; Keys = @('DownArrow', 'LeftArrow'); Open = @(0, 1); At = 0; Now = @(1) }
			@{ Name = 'goes to the group around on Left'; Keys = @('DownArrow', 'DownArrow', 'DownArrow', 'DownArrow', 'LeftArrow'); Open = @(0, 1); At = 0; Now = @(0, 1) }
			@{ Name = 'stays on a closed top group on Left'; Keys = @('DownArrow', 'LeftArrow'); Open = @(); At = 0; Now = @() }
			@{ Name = 'opens all with Tab while one is closed'; Keys = @('Tab'); Open = @(0); At = -1; Now = @(0, 1, 4) }
			@{ Name = 'closes all with Tab and goes to the top group'; Keys = @('DownArrow', 'DownArrow', 'DownArrow', 'Tab'); Open = @(0, 1, 4); At = 0; Now = @() }
			@{ Name = 'closes what was opened on Escape'; Keys = @('DownArrow', 'RightArrow', 'Escape', 'DownArrow', 'DownArrow'); Open = @(); At = 4; Now = @() }
			@{ Name = 'opens what was closed on Escape'; Keys = @('DownArrow', 'LeftArrow', 'Escape'); Open = @(0); At = -1; Now = @(0) }
			@{ Name = 'needs a highlight for Right and Left'; Keys = @('RightArrow', 'LeftArrow'); Open = @(); At = -1; Now = @() }
		) {
			$state = Invoke-MenuKeys -Keys $Keys -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open $Open
			$state.Highlight | Should -Be $At
			$null -eq $state.Open | Should -BeFalse -Because 'without a list every group shows'
			@($state.Open) | Should -Be $Now
		}

		It "keeps the ticks inside a group that is closed" {
			$state = Invoke-MenuKeys -Multiple -Keys 'DownArrow', 'DownArrow', 'Spacebar', 'LeftArrow', 'LeftArrow' -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open 0
			@($state.Open).Count | Should -Be 0
			@($state.Ticked) | Should -Be @(1)
		}

		It "<Name> where Enter opens a group" -ForEach @(
			@{ Name = 'opens a group with Enter'; Keys = @('DownArrow', 'Enter'); Done = $false; Now = @(0); Ticked = @() }
			@{ Name = 'closes it again with Enter'; Keys = @('DownArrow', 'Enter', 'Enter'); Done = $false; Now = @(); Ticked = @() }
			@{ Name = 'opens a group inside a group with Enter'; Keys = @('DownArrow', 'Enter', 'DownArrow', 'Enter'); Done = $false; Now = @(0, 1); Ticked = @() }
			@{ Name = 'takes an option with Enter'; Keys = @('End', 'Enter'); Done = $true; Now = @(); Ticked = @() }
			@{ Name = 'ticks a group'; Keys = @('DownArrow', 'Spacebar'); Done = $false; Now = @(); Ticked = @(0) }
			@{ Name = 'takes the ticked group with Enter on it'; Keys = @('DownArrow', 'Spacebar', 'Enter'); Done = $true; Now = @(); Ticked = @(0) }
			@{ Name = 'opens the group again once it is not ticked'; Keys = @('DownArrow', 'Spacebar', 'Spacebar', 'Enter'); Done = $false; Now = @(0); Ticked = @() }
			@{ Name = 'ticks an option'; Keys = @('End', 'Spacebar'); Done = $false; Now = @(); Ticked = @(6) }
			@{ Name = 'takes the ticked options with Enter on a group'; Keys = @('End', 'Spacebar', 'Home', 'Enter'); Done = $true; Now = @(); Ticked = @(6) }
			@{ Name = 'takes typed text with Enter'; Keys = @('DownArrow', "'C", 'Enter'); Done = $true; Now = @(); Ticked = @() }
			@{ Name = 'is done on Enter without a highlight'; Keys = @('Enter'); Done = $true; Now = @(); Ticked = @() }
		) {
			$state = Invoke-MenuKeys -Multiple -EnterOpensGroup -Keys $Keys -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open @()
			$state.Done | Should -Be $Done
			@($state.Open) | Should -Be $Now
			@($state.Ticked) | Should -Be $Ticked
		}

		It "takes and ticks a group where Enter does not open it" {
			(Invoke-MenuKeys -Keys 'DownArrow', 'Enter' -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open @()).Done | Should -BeTrue
			(Invoke-MenuKeys -Multiple -Keys 'DownArrow', 'Spacebar' -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open @()).Ticked | Should -Be @(0)
		}

		It "keeps typed text while the groups open" {
			(Invoke-MenuKeys -Keys "'1.1", 'Tab' -Count 7 -Depth 0, 1, 2, 1, 0, 1, 0 -Open @()).Text | Should -BeExactly '1.1'
		}
	}

	Context "Typing" {
		It "clears the highlight and the ticks" {
			$state = Invoke-MenuKeys -Multiple -Keys 'DownArrow', 'Spacebar', "'5"
			$state.Text | Should -BeExactly '5'
			$state.Highlight | Should -Be -1
			$state.Ticked.Count | Should -Be 0
		}

		It "takes a space once something is typed" {
			(Invoke-MenuKeys -Multiple -Keys "'1", 'Spacebar', "'2").Text | Should -BeExactly '1 2'
		}

		It "takes a character typed with AltGr" {
			$state = [PSCustomObject]@{ Count = 2; Multiple = $false; Default = -1; Highlight = -1; Ticked = @(); Text = ''; Done = $false }
			(Step-MenuState -State $state -Key ([ConsoleKeyInfo]::new('@', [ConsoleKey]::V, $false, $true, $true))).Text | Should -BeExactly '@'
		}

		It "takes back one character, and both halves of a surrogate pair" {
			(Invoke-MenuKeys -Keys "'12", 'Backspace').Text | Should -BeExactly '1'
			(Invoke-MenuKeys -Keys "'a$([char]::ConvertFromUtf32(0x1F600))", 'Backspace').Text | Should -BeExactly 'a'
		}
	}

	Context "Starting over" {
		It "returns to the default on <Name>" -ForEach @(
			@{ Name = 'Escape after moving'; Keys = @('DownArrow', 'Spacebar', 'Escape') }
			@{ Name = 'Escape after typing'; Keys = @("'12", 'Escape') }
			@{ Name = 'Backspace over the last character'; Keys = @("'1", 'Backspace') }
		) {
			$state = Invoke-MenuKeys -Multiple -Default 1 -Keys $Keys
			$state.Highlight | Should -Be 1
			$state.Text | Should -BeExactly ''
			$state.Ticked.Count | Should -Be 0
			$state.Done | Should -BeFalse
		}
	}

	Context "Finishing" {
		It "is done on Enter and keeps what was chosen" {
			$state = Invoke-MenuKeys -Keys 'DownArrow', 'Enter'
			$state.Done | Should -BeTrue
			$state.Highlight | Should -Be 0
		}

		It "is done on a pasted line end" {
			$state = Invoke-MenuKeys -Keys "'2`r"
			$state.Done | Should -BeTrue
			$state.Text | Should -BeExactly '2'
		}
	}

	It "leaves the given state alone" {
		$state = [PSCustomObject]@{ Count = 3; Multiple = $true; Default = -1; Highlight = 1; Ticked = @(0); Text = ''; Done = $false }
		$null = Step-MenuState -State $state -Key ([ConsoleKeyInfo]::new(' ', [ConsoleKey]::Spacebar, $false, $false, $false))
		$state.Ticked | Should -Be @(0)
	}
}
