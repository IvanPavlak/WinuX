#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Refresh-BrowserTabs.ps1"
	# Dot-sourced only so the mocks below are built from their parameter blocks: they read real
	# tabs, change the foreground window and send real keys.
	. "$ModuleRoot\Window\Functions\Get-WindowHandle.ps1"
	. "$ModuleRoot\Window\Functions\Get-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Select-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Confirm-WindowForeground.ps1"
	. "$ModuleRoot\Window\Functions\Send-KeyStroke.ps1"
}

Describe "Refresh-BrowserTabs" {
	BeforeEach {
		Mock Get-WindowHandle { $null }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogDebug { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Start-Sleep { }
		# A key goes out only when the window is confirmed in front; the mock stands for a window that is.
		Mock Send-KeyStroke { $true }
		Mock Confirm-WindowForeground { $true }
	}

	It "reports no browser tabs when no browser windows are found" {
		{ Refresh-BrowserTabs } | Should -Not -Throw
		Should -Invoke Get-WindowHandle -Times 4
		Should -Invoke Write-LogTitle -Times 1
		Should -Invoke Write-LogWarning -Times 1
		Should -Invoke Send-KeyStroke -Times 0
	}

	Context "One browser window with three tabs, the second active" {
		BeforeEach {
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]10; Title = 'Tab B - Mozilla Firefox' }) } -ParameterFilter { $ProcessName -eq 'firefox' }
			Mock Get-BrowserTab {
				@(0..2 | ForEach-Object { [PSCustomObject]@{ Index = $_; Name = "Tab $_"; IsSelected = ($_ -eq 1); InTabGroup = $false; Element = $null } })
			}
			$script:SelectedNames = [System.Collections.Generic.List[string]]::new()
			Mock Select-BrowserTab { $script:SelectedNames.Add($Tab.Name); $true }
		}

		It "hard-refreshes every tab and restores the tab that was active" {
			Refresh-BrowserTabs

			Should -Invoke Send-KeyStroke -Times 3 -Exactly -ParameterFilter { $KeySequence -eq '^+r' }
			# Every tab once, then the originally active one.
			$script:SelectedNames | Should -Be @('Tab 0', 'Tab 1', 'Tab 2', 'Tab 1')
		}

		It "falls back to the first tab when the active one cannot be selected again" {
			$script:SelectCalls = 0
			Mock Select-BrowserTab {
				$script:SelectCalls++
				$script:SelectedNames.Add($Tab.Name)
				# The fourth call is the restore of the active tab.
				$script:SelectCalls -ne 4
			}

			Refresh-BrowserTabs

			$script:SelectedNames[-1] | Should -Be 'Tab 0'
		}

		It "cycles with Ctrl+Tab and restores the active tab by number when no tab can be selected" {
			Mock Select-BrowserTab { $false }

			Refresh-BrowserTabs

			# Ctrl+1 to start, a refresh per tab, Ctrl+Tab to each further tab, Ctrl+2 to restore.
			Should -Invoke Send-KeyStroke -Times 1 -Exactly -ParameterFilter { $KeySequence -eq '^1' }
			Should -Invoke Send-KeyStroke -Times 3 -Exactly -ParameterFilter { $KeySequence -eq '^+r' }
			Should -Invoke Send-KeyStroke -Times 2 -Exactly -ParameterFilter { $KeySequence -eq '^{TAB}' }
			Should -Invoke Send-KeyStroke -Times 1 -Exactly -ParameterFilter { $KeySequence -eq '^2' }
		}

		It "passes its window with every key, so focus is confirmed for each one" {
			Mock Select-BrowserTab { $false }

			Refresh-BrowserTabs

			Should -Invoke Send-KeyStroke -Times 7 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]10 }
			Should -Invoke Send-KeyStroke -Times 0 -ParameterFilter { $WindowHandle -ne [IntPtr]10 }
		}

		It "stops refreshing a window once it loses focus and sends no further key" {
			$script:SentKeys = 0
			# The second refresh finds another app in front.
			Mock Send-KeyStroke { $script:SentKeys++; $script:SentKeys -lt 2 }

			{ Refresh-BrowserTabs } | Should -Not -Throw

			Should -Invoke Send-KeyStroke -Times 2 -Exactly
			Should -Invoke Write-LogDebug -ParameterFilter { $Message -like '*could not be brought back*' -and $Style -eq 'Warning' }
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like 'Stopped refreshing `[1`] window(s)*' }
		}

		It "sends no key to a window it cannot focus" {
			Mock Confirm-WindowForeground { $false }

			Refresh-BrowserTabs

			Should -Invoke Send-KeyStroke -Times 0
			Should -Invoke Get-BrowserTab -Times 0
		}
	}
}
