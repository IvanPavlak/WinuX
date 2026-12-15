#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Test-WindowTitleMatch.ps1"
	. "$ModuleRoot\System\Functions\Get-BrowserTitlePattern.ps1"
	. "$ModuleRoot\Window\Functions\Sync-BrowserLayoutTab.ps1"
	# Dot-sourced only so the mocks below are built from their parameter blocks: they read and
	# change real windows.
	. "$ModuleRoot\Window\Functions\Resolve-LayoutTokens.ps1"
	. "$ModuleRoot\Window\Functions\Get-WindowHandle.ps1"
	. "$ModuleRoot\Window\Functions\Get-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Select-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Clear-WindowCache.ps1"

	function ConvertTo-TestTab {
		param([string[]]$Names, [int]$SelectedIndex = 0)
		$index = 0
		@($Names | ForEach-Object {
				[PSCustomObject]@{ Index = $index; Name = $_; IsSelected = ($index -eq $SelectedIndex); InTabGroup = $false; Element = $null }
				$index++
			})
	}

	# The browser configuration comes in as parameters, the way Set-WorkspaceWindowLayout
	# passes it.
	function Invoke-TestSync {
		param([array]$LayoutEntries, [System.Collections.Generic.HashSet[IntPtr]]$ExcludeHandles)
		$syncParams = @{
			LayoutEntries       = $LayoutEntries
			Browsers            = $script:Browsers
			BrowserProcessNames = @{ Firefox = 'firefox'; Chrome = 'chrome' }
			TabReadMilliseconds = 0
		}
		if ($ExcludeHandles) { $syncParams['ExcludeHandles'] = $ExcludeHandles }
		Sync-BrowserLayoutTab @syncParams
	}
}

Describe "Sync-BrowserLayoutTab" {
	BeforeEach {
		$script:Browsers = @{
			Firefox = @{ Exe = 'C:\Tools\firefox.exe'; TabAware = $true }
			Chrome  = @{ Exe = 'C:\Tools\chrome.exe'; TabAware = $false }
		}

		Mock Resolve-LayoutTokens { $LayoutEntry }
		Mock Get-WindowHandle {
			@(
				[PSCustomObject]@{ Handle = [IntPtr]10; ProcessName = 'firefox'; Title = 'Inbox - Mozilla Firefox' }
				[PSCustomObject]@{ Handle = [IntPtr]20; ProcessName = 'Code'; Title = 'MyProject - Visual Studio Code' }
			)
		}
		Mock Get-BrowserTab { ConvertTo-TestTab -Names @('Inbox', 'MyOrg/MyRepo: A sample repository') }
		Mock Select-BrowserTab { $true }
		Mock Clear-WindowCache { }
		Mock Write-LogDebug { }
	}

	It "selects the tab an entry names when no window title matches it" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyOrg/MyRepo*' })

		$result.Selected | Should -Be 1
		$result.Unmatched.Count | Should -Be 0
		$result.TabAwareProcessNames | Should -Be @('firefox')
		Should -Invoke Select-BrowserTab -Times 1 -Exactly -ParameterFilter { $Tab.Name -like 'MyOrg/MyRepo*' }
		Should -Invoke Clear-WindowCache -Times 1 -Exactly
	}

	It "serves an entry whose process is the Browser token or a regex of browsers" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = '(chrome|firefox)'; WindowTitle = '*MyRepo*' })

		$result.Selected | Should -Be 1
	}

	It "reads nothing when a window title already matches the entry" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*Inbox*' })

		$result.Selected | Should -Be 0
		Should -Invoke Get-BrowserTab -Times 0
		Should -Invoke Clear-WindowCache -Times 0
	}

	It "still selects the tab when only a window of another program carries the title" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyProject*' })

		Should -Invoke Get-BrowserTab -Times 1 -Exactly
		$result.Unmatched.WindowTitle | Should -Be @('*MyProject*')
	}

	It "never changes a window whose title serves another entry of the layout" {
		$entries = @(
			@{ ProcessName = 'firefox'; WindowTitle = '*Inbox*' }
			@{ ProcessName = 'firefox'; WindowTitle = '*MyOrg/MyRepo*' }
		)

		$result = Invoke-TestSync -LayoutEntries $entries

		Should -Invoke Select-BrowserTab -Times 0
		$result.Unmatched.WindowTitle | Should -Be @('*MyOrg/MyRepo*')
		$result.Unmatched[0].Browsers | Should -Be @('Firefox')
	}

	It "says when an unmatched entry's tab is open in a window that serves another entry" {
		# One window holds both entries' tabs and shows the first: the second needs a window of its own.
		$entries = @(
			@{ ProcessName = 'firefox'; WindowTitle = '*Inbox*' }
			@{ ProcessName = 'firefox'; WindowTitle = '*MyOrg/MyRepo*' }
		)

		$result = Invoke-TestSync -LayoutEntries $entries

		$result.Unmatched[0].ServedElsewhere | Should -BeTrue
	}

	It "lets a window serve one entry only" {
		# Neither entry shows; both tabs sit in one window. The first entry takes it; selecting the
		# second there would leave the first entry's window showing the wrong tab.
		Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]30; ProcessName = 'firefox'; Title = 'Other page - Mozilla Firefox' }) }
		Mock Get-BrowserTab { ConvertTo-TestTab -Names @('Other page', 'Setup Guide - Docs', 'MyOrg/MyRepo: A sample repository') }
		$entries = @(
			@{ ProcessName = 'firefox'; WindowTitle = '*Setup Guide*' }
			@{ ProcessName = 'firefox'; WindowTitle = '*MyOrg/MyRepo*' }
		)

		$result = Invoke-TestSync -LayoutEntries $entries

		$result.Selected | Should -Be 1
		Should -Invoke Select-BrowserTab -Times 1 -Exactly -ParameterFilter { $Tab.Name -like 'Setup Guide*' }
		$result.Unmatched.WindowTitle | Should -Be @('*MyOrg/MyRepo*')
		$result.Unmatched[0].ServedElsewhere | Should -BeTrue
	}

	It "never reads a window of the browser whose title is not the browser's own" {
		# A browser popup (picture-in-picture, a translate bubble) is a window of the same process.
		Mock Get-WindowHandle {
			@(
				[PSCustomObject]@{ Handle = [IntPtr]31; ProcessName = 'firefox'; Title = 'Picture-in-Picture' }
				[PSCustomObject]@{ Handle = [IntPtr]10; ProcessName = 'firefox'; Title = 'Inbox - Mozilla Firefox' }
			)
		}

		Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyOrg/MyRepo*' }) | Out-Null

		Should -Invoke Get-BrowserTab -Times 0 -ParameterFilter { $WindowHandle -eq [IntPtr]31 }
	}

	It "reports the entry's process with an unmatched entry" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*OtherRepo*' })

		$result.Unmatched[0].ProcessNames | Should -Contain 'firefox'
	}

	It "reports an entry no tab matches" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*OtherRepo*' })

		$result.Selected | Should -Be 0
		$result.Unmatched.WindowTitle | Should -Be @('*OtherRepo*')
		$result.Unmatched[0].ServedElsewhere | Should -BeFalse
		Should -Invoke Select-BrowserTab -Times 0
	}

	It "does nothing when no browser is tab-aware" {
		$script:Browsers.Firefox.TabAware = $false

		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' })

		$result.TabAwareProcessNames.Count | Should -Be 0
		Should -Invoke Get-WindowHandle -Times 0
		Should -Invoke Get-BrowserTab -Times 0
	}

	It "ignores entries of other processes and untitled entries" {
		$entries = @(
			@{ ProcessName = 'Code'; WindowTitle = '*MyRepo*' }
			@{ ProcessName = 'firefox'; WindowTitle = '$null' }
			@{ ProcessName = 'chrome'; WindowTitle = '*MyRepo*' }
		)

		$result = Invoke-TestSync -LayoutEntries $entries

		$result.Unmatched.Count | Should -Be 0
		Should -Invoke Get-WindowHandle -Times 0
	}

	It "never reads an excluded window" {
		$excluded = [System.Collections.Generic.HashSet[IntPtr]]::new()
		[void]$excluded.Add([IntPtr]10)

		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' }) -ExcludeHandles $excluded

		Should -Invoke Get-BrowserTab -Times 0
		$result.Unmatched.Count | Should -Be 1
	}

	It "reports a window whose tab strip could not be read" {
		Mock Get-BrowserTab { }

		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' })

		$result.UnreadableHandles | Should -Be @([IntPtr]10)
		$result.Unmatched.Count | Should -Be 1
	}

	It "reports no unreadable window when every read worked" {
		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' })

		$result.UnreadableHandles.Count | Should -Be 0
	}

	It "reads no configuration of its own" {
		Mock Get-ConfigSetting { throw 'Sync-BrowserLayoutTab must take the browser configuration as parameters' }

		{ Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' }) } | Should -Not -Throw
	}

	It "reports the entry unmatched when the tab cannot be selected" {
		Mock Select-BrowserTab { $false }

		$result = Invoke-TestSync -LayoutEntries @(@{ ProcessName = 'firefox'; WindowTitle = '*MyRepo*' })

		$result.Selected | Should -Be 0
		$result.Unmatched.Count | Should -Be 1
	}
}
