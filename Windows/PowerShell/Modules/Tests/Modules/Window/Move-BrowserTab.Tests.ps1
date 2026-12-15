#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Window\Functions\Move-BrowserTab.ps1"
	# Dot-sourced only so the mocks below are built from their parameter blocks: they read real
	# tabs, change the foreground window and send real keys.
	. "$ModuleRoot\Window\Functions\Get-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Select-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Confirm-WindowForeground.ps1"
	. "$ModuleRoot\Window\Functions\Send-KeyStroke.ps1"
	. "$ModuleRoot\Window\Functions\Reset-KeyboardModifiers.ps1"
}

Describe "Move-BrowserTab" {
	BeforeEach {
		# A simulated tab strip: the names in order, and which index is selected. The keystroke
		# mock moves the selected tab the way the browser does.
		$script:Strip = [System.Collections.Generic.List[string]]::new([string[]]@('A', 'B', 'C', 'D'))
		$script:Selected = 0
		$script:Blocked = $false
		Mock Get-BrowserTab {
			$index = 0
			@($script:Strip | ForEach-Object {
					[PSCustomObject]@{ Index = $index; Name = $_; IsSelected = ($index -eq $script:Selected); InTabGroup = $false; Element = $null }
					$index++
				})
		}
		Mock Select-BrowserTab { $script:Selected = $Tab.Index; $true }
		Mock Confirm-WindowForeground { $true }
		Mock Send-KeyStroke {
			if ($script:Blocked) { return }
			$step = switch ($KeySequence) { '^+{PGUP}' { -1 } '^+{PGDN}' { 1 } default { 0 } }
			$target = $script:Selected + $step
			if ($target -lt 0 -or $target -ge $script:Strip.Count) { return }
			$moving = $script:Strip[$script:Selected]
			$script:Strip.RemoveAt($script:Selected)
			$script:Strip.Insert($target, $moving)
			$script:Selected = $target
		}
		Mock Reset-KeyboardModifiers { }
		Mock Start-Sleep { }
		Mock Write-LogDebug { }
	}

	It "moves a tab towards the front with Ctrl+Shift+PgUp, one step per position" {
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 3 -ToIndex 1 | Should -BeTrue

		$script:Strip | Should -Be @('A', 'D', 'B', 'C')
		Should -Invoke Send-KeyStroke -Times 2 -Exactly -ParameterFilter { $KeySequence -eq '^+{PGUP}' }
		Should -Invoke Send-KeyStroke -Times 0 -ParameterFilter { $KeySequence -eq '^+{PGDN}' }
		# Focus is confirmed before every keystroke.
		Should -Invoke Confirm-WindowForeground -Times 2 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]10 }
	}

	It "moves a tab towards the back with Ctrl+Shift+PgDn" {
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 0 -ToIndex 2 | Should -BeTrue

		$script:Strip | Should -Be @('B', 'C', 'A', 'D')
		Should -Invoke Send-KeyStroke -Times 2 -Exactly -ParameterFilter { $KeySequence -eq '^+{PGDN}' }
	}

	It "selects the tab to move before the first keystroke" {
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 2 -ToIndex 0 | Should -BeTrue

		Should -Invoke Select-BrowserTab -Times 1 -Exactly -ParameterFilter { $Tab.Name -eq 'C' }
	}

	It "stops after one keystroke when the tab does not move" {
		$script:Blocked = $true

		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 3 -ToIndex 0 | Should -BeFalse

		Should -Invoke Send-KeyStroke -Times 1 -Exactly
		Should -Invoke Reset-KeyboardModifiers -Times 1 -Exactly
	}

	It "stops when the tab wanders instead of reaching its place" {
		# A browser that moves the tab the wrong way: the step budget ends the loop.
		Mock Send-KeyStroke {
			$moving = $script:Strip[$script:Selected]
			$target = if ($script:Selected -eq 3) { 2 } else { 3 }
			$script:Strip.RemoveAt($script:Selected)
			$script:Strip.Insert($target, $moving)
			$script:Selected = $target
		}

		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 3 -ToIndex 0 | Should -BeFalse

		# |3 - 0| + 2 steps at most.
		Should -Invoke Send-KeyStroke -Times 5 -Exactly
	}

	It "does nothing for a tab already in place" {
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 1 -ToIndex 1 | Should -BeTrue
		Should -Invoke Get-BrowserTab -Times 0
	}

	It "refuses an index outside the tab strip" {
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 5 -ToIndex 0 | Should -BeFalse
		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 0 -ToIndex 4 | Should -BeFalse
		Should -Invoke Select-BrowserTab -Times 0
	}

	It "stops when the tab to move cannot be selected" {
		Mock Select-BrowserTab { $false }

		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 2 -ToIndex 0 | Should -BeFalse
		Should -Invoke Send-KeyStroke -Times 0
	}

	It "sends no key when the window cannot be focused, and releases modifiers" {
		Mock Confirm-WindowForeground { $false }

		Move-BrowserTab -WindowHandle ([IntPtr]10) -FromIndex 2 -ToIndex 0 | Should -BeFalse
		Should -Invoke Send-KeyStroke -Times 0
		Should -Invoke Reset-KeyboardModifiers -Times 1 -Exactly
	}
}
