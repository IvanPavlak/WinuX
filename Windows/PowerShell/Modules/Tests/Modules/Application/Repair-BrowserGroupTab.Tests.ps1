#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Get-BrowserTitlePattern.ps1"
	. "$ModuleRoot\Application\Functions\Find-BrowserTabForUrl.ps1"
	. "$ModuleRoot\Application\Functions\Get-BrowserTabAssignment.ps1"
	. "$ModuleRoot\Application\Functions\Get-BrowserTabRepairPlan.ps1"
	. "$ModuleRoot\Application\Functions\Repair-BrowserGroupTab.ps1"
	# Dot-sourced only so the mocks below are built from their parameter blocks: every one of
	# them touches real windows (UI Automation, focus, keystrokes).
	. "$ModuleRoot\Window\Functions\Get-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Select-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Move-BrowserTab.ps1"
	. "$ModuleRoot\Window\Functions\Confirm-WindowForeground.ps1"
	. "$ModuleRoot\Window\Functions\Get-WindowHandle.ps1"
	. "$ModuleRoot\Window\Functions\Clear-WindowCache.ps1"
	. "$ModuleRoot\Window\Functions\Get-WindowDesktopIndex.ps1"
	. "$ModuleRoot\Window\Functions\Get-CurrentVirtualDesktopIndex.ps1"
	. "$ModuleRoot\Window\Functions\Switch-VirtualDesktop.ps1"

	function ConvertTo-TestTab {
		param([string[]]$Names, [int]$SelectedIndex = 0)
		$index = 0
		@($Names | ForEach-Object {
				[PSCustomObject]@{ Index = $index; Name = $_; IsSelected = ($index -eq $SelectedIndex); InTabGroup = $false; Element = $null }
				$index++
			})
	}
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Repair-BrowserGroupTab" {
	BeforeEach {
		$global:Configuration = @{
			Universal            = @{
				Browsers = @{
					Firefox = @{ Exe = 'C:\Tools\firefox.exe'; NewTabArg = '-new-tab'; TabAware = $true }
				}
			}
			BrowserGroupMatching = @{
				BrowserProcessNames = @{ Firefox = 'firefox' }
				TabAware            = @{ TabReadMilliseconds = 0; NewTabLoadSeconds = 1 }
			}
		}
		$script:BrowserTabUnreadableProcessIds = $null

		# One Firefox window; its tab names live in $script:TabNames and change as the mocks act.
		$script:TabNames = @('One', 'Two', 'Three')
		$script:SelectedIndex = 0
		Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]10; ProcessId = 500; ProcessName = 'firefox'; Title = "$($script:TabNames[$script:SelectedIndex]) - Mozilla Firefox" }) }
		Mock Get-BrowserTab { ConvertTo-TestTab -Names $script:TabNames -SelectedIndex $script:SelectedIndex }
		Mock Find-BrowserTabForUrl {
			$wanted = ($Url -split '/')[-1]
			$indexes = @(for ($i = 0; $i -lt $TabName.Count; $i++) {
					if ($SkipIndex -notcontains $i -and $TabName[$i] -eq $wanted) { $i }
				})
			if ($All) { return , [int[]]$indexes }
			if ($indexes.Count -gt 0) { return $indexes[0] }
			return -1
		}
		Mock Confirm-WindowForeground { $true }
		Mock Start-Process { }
		Mock Select-BrowserTab { $script:SelectedIndex = $Tab.Index; $true }
		Mock Move-BrowserTab {
			$names = [System.Collections.Generic.List[string]]::new([string[]]$script:TabNames)
			$moving = $names[$FromIndex]
			$names.RemoveAt($FromIndex)
			$names.Insert($ToIndex, $moving)
			$script:TabNames = $names.ToArray()
			$true
		}
		Mock Start-Sleep { }
		Mock Clear-WindowCache { }
		Mock Get-WindowDesktopIndex { 0 }
		Mock Get-CurrentVirtualDesktopIndex { 0 }
		Mock Switch-VirtualDesktop { $true }
		Mock Write-LogDebug { }

		$script:Specs = @(
			[PSCustomObject]@{ Url = 'https://example.com/One' }
			[PSCustomObject]@{ Url = 'https://example.com/Two' }
			[PSCustomObject]@{ Url = 'https://example.com/Three' }
		)
	}

	It "reports Complete and touches nothing when the group is whole, in order and active" {
		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
		$result.WindowHandle | Should -Be ([IntPtr]10)
		Should -Invoke Start-Process -Times 0
		Should -Invoke Move-BrowserTab -Times 0
		Should -Invoke Select-BrowserTab -Times 0
		# The tabs read for the plan are current: no second read of the group's window.
		Should -Invoke Get-BrowserTab -Times 1 -Exactly
	}

	It "makes the group's first tab active when another tab of the window is" {
		$script:SelectedIndex = 2

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
		Should -Invoke Select-BrowserTab -Times 1 -Exactly -ParameterFilter { $Tab.Name -eq 'One' }
	}

	It "selects no tab when the group's first URL has none, instead of the window's last tab" {
		# An unconfirmed first URL has no tab: index -1 used to pick the last tab of the window.
		$script:SelectedIndex = 1
		Mock Get-BrowserTabRepairPlan { [PSCustomObject]@{ Status = 'Complete'; WindowHandle = [IntPtr]10; Assignment = @(-1, 1, 2); Missing = @(); Unconfirmed = @(0) } }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
		Should -Invoke Select-BrowserTab -Times 0
	}

	It "selects no tab after a repair when the group's first URL has none" {
		$script:TabNames = @('Other', 'Three')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }
		Mock Get-BrowserTabRepairPlan {
			$names = @($Windows[0].Tabs | ForEach-Object { $_.Name })
			$two = [array]::IndexOf($names, 'Two')
			[PSCustomObject]@{ Status = 'NeedsRepair'; WindowHandle = [IntPtr]10; Assignment = @(-1, $two, [array]::IndexOf($names, 'Three')); Missing = @(if ($two -lt 0) { 1 }); Unconfirmed = @(0) }
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		Should -Invoke Select-BrowserTab -Times 0
	}

	It "counts an opened URL as arrived when its page comes back unconfirmed" {
		# The page's title does not show the URL (a playlist titled "Watch later").
		$script:TabNames = @('One', 'Three')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Watch later' }
		Mock Get-BrowserTabRepairPlan {
			$names = @($Windows[0].Tabs | ForEach-Object { $_.Name })
			$arrived = $names -contains 'Watch later'
			[PSCustomObject]@{ Status = 'NeedsRepair'; WindowHandle = [IntPtr]10; Assignment = @(0, -1, [array]::IndexOf($names, 'Three')); Missing = @(if (-not $arrived) { 1 }); Unconfirmed = @(if ($arrived) { 1 }) }
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Not -Be 'Failed'
		$result.Opened | Should -Be 1
	}

	It "reads again when the final check's first read comes back without the opened tab" {
		# Just after a tab was opened and moved, a tab strip read can come back short for a moment.
		$script:TabNames = @('One', 'Three')
		$script:ReadsAfterMove = -1
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }
		Mock Move-BrowserTab {
			$names = [System.Collections.Generic.List[string]]::new([string[]]$script:TabNames)
			$moving = $names[$FromIndex]
			$names.RemoveAt($FromIndex)
			$names.Insert($ToIndex, $moving)
			$script:TabNames = $names.ToArray()
			$script:ReadsAfterMove = 0
			$true
		}
		Mock Get-BrowserTab {
			$names = @($script:TabNames)
			if ($script:ReadsAfterMove -ge 0) {
				$script:ReadsAfterMove++
				# The first reads after the move, the final check's first among them, come back without the new tab.
				if ($script:ReadsAfterMove -le 2) { $names = @($names | ForEach-Object { $_ | Where-Object { $_ -ne 'Two' } }) }
			}
			ConvertTo-TestTab -Names $names -SelectedIndex $script:SelectedIndex
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
	}

	It "reports only the URLs whose tab did not arrive" {
		$script:TabNames = @('One')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Failed'
		$result.Opened | Should -Be 1
		$result.Message | Should -Match 'example\.com/Three'
		$result.Message | Should -Not -Match 'example\.com/Two'
	}

	It "waits for the titles once per Open-Browser call, not once per group" {
		# A picture-in-picture window never carries the browser's title.
		Mock Get-WindowHandle {
			@([PSCustomObject]@{ Handle = [IntPtr]10; ProcessId = 500; ProcessName = 'firefox'; Title = "$($script:TabNames[$script:SelectedIndex]) - Mozilla Firefox" }
				[PSCustomObject]@{ Handle = [IntPtr]11; ProcessId = 500; ProcessName = 'firefox'; Title = 'Picture-in-Picture' })
		}
		$cache = @{}

		Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs -TabCache $cache | Out-Null
		Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs -TabCache $cache | Out-Null

		Should -Invoke Clear-WindowCache -Times 1 -Exactly
	}

	It "shows the desktop of a group's window on another desktop for the repair, then the one before" {
		# A browser opens a new tab only in a window of the desktop on screen.
		$script:TabNames = @('One', 'Three')
		$script:Order = [System.Collections.Generic.List[string]]::new()
		Mock Get-WindowDesktopIndex { 1 }
		Mock Switch-VirtualDesktop { $script:Order.Add("switch $Index"); $true }
		Mock Start-Process { $script:Order.Add('open'); $script:TabNames = @($script:TabNames) + 'Two' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		$script:Order | Should -Be @('switch 1', 'open', 'switch 0')
	}

	It "switches no desktop when the group's window is on the one on screen" {
		$script:TabNames = @('One', 'Three')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		Should -Invoke Switch-VirtualDesktop -Times 0
	}

	It "opens every missing URL with one browser start" {
		# A browser start costs far more than a tab: one start for all missing URLs.
		$script:TabNames = @('One')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' + 'Three' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		$result.Opened | Should -Be 2
		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { ($ArgumentList -join ' ') -eq '-new-tab https://example.com/Two -new-tab https://example.com/Three' }
	}

	It "looks at the windows again when one has a blank title, instead of skipping it" {
		# Firefox blanks a window's title for a moment after a tab switch.
		$script:Lists = 0
		Mock Get-WindowHandle {
			$script:Lists++
			$title = if ($script:Lists -eq 1) { '' } else { "$($script:TabNames[$script:SelectedIndex]) - Mozilla Firefox" }
			@([PSCustomObject]@{ Handle = [IntPtr]10; ProcessId = 500; ProcessName = 'firefox'; Title = $title })
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
		Should -Invoke Clear-WindowCache -Times 1 -Exactly
	}

	It "looks at the windows again when a title lacks the browser's name for a moment" {
		$script:Lists = 0
		Mock Get-WindowHandle {
			$script:Lists++
			$page = $script:TabNames[$script:SelectedIndex]
			$title = if ($script:Lists -eq 1) { $page } else { "$page - Mozilla Firefox" }
			@([PSCustomObject]@{ Handle = [IntPtr]10; ProcessId = 500; ProcessName = 'firefox'; Title = $title })
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
	}

	It "opens a missing URL in the group's window and moves it into place" {
		$script:TabNames = @('One', 'Three')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		$result.Opened | Should -Be 1
		$result.Moved | Should -Be 1
		$result.OrderComplete | Should -BeTrue
		$script:TabNames | Should -Be @('One', 'Two', 'Three')
		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$FilePath -eq 'C:\Tools\firefox.exe' -and $ArgumentList[0] -eq '-new-tab' -and $ArgumentList[1] -eq 'https://example.com/Two'
		}
		Should -Invoke Confirm-WindowForeground -ParameterFilter { $WindowHandle -eq [IntPtr]10 }
		Should -Invoke Move-BrowserTab -Times 1 -Exactly -ParameterFilter { $FromIndex -eq 2 -and $ToIndex -eq 1 }
	}

	It "reorders a misordered group to config order" {
		$script:TabNames = @('One', 'Three', 'Two', 'Extra')

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Repaired'
		$script:TabNames | Should -Be @('One', 'Two', 'Three', 'Extra')
		Should -Invoke Start-Process -Times 0
	}

	It "keeps trying to focus the group's window for about a second, not the default tenth" {
		# An app the workspace started a moment before can hold the foreground for a while.
		$script:TabNames = @('One', 'Three')
		Mock Start-Process { $script:TabNames = @($script:TabNames) + 'Two' }

		Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs | Out-Null

		Should -Invoke Confirm-WindowForeground -Times 1 -Exactly -ParameterFilter { $MaxAttempts -ge 8 -and $BaseSettleMs -ge 50 }
	}

	It "fails without sending anything when the window cannot be focused for a missing tab" {
		$script:TabNames = @('One', 'Three')
		Mock Confirm-WindowForeground { $false }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Failed'
		Should -Invoke Start-Process -Times 0
	}

	It "fails when the missing tab never arrives in the group's window" {
		$script:TabNames = @('One', 'Three')

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Failed'
		$result.Opened | Should -Be 0
		Should -Invoke Move-BrowserTab -Times 0
	}

	It "leaves the order as is rather than move a tab across a tab group" {
		$script:TabNames = @('One', 'Three', 'Two')
		Mock Get-BrowserTab {
			$tabs = ConvertTo-TestTab -Names $script:TabNames -SelectedIndex 0
			$tabs[1].InTabGroup = $true
			$tabs
		}

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Complete'
		$result.OrderComplete | Should -BeFalse
		Should -Invoke Move-BrowserTab -Times 0
	}

	It "stops reordering when a move does not take effect" {
		$script:TabNames = @('One', 'Three', 'Two')
		Mock Move-BrowserTab { $false }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.OrderComplete | Should -BeFalse
		Should -Invoke Move-BrowserTab -Times 1 -Exactly
	}

	It "reports NotOpen when no window of the browser holds the group" {
		$script:TabNames = @('Inbox')

		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs).Status | Should -Be 'NotOpen'
	}

	It "reports NotOpen when the browser has no window" {
		Mock Get-WindowHandle { @() }

		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs).Status | Should -Be 'NotOpen'
		Should -Invoke Get-BrowserTab -Times 0
	}

	It "never reads an excluded window" {
		$excluded = [System.Collections.Generic.HashSet[IntPtr]]::new()
		[void]$excluded.Add([IntPtr]10)

		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs -ExcludeHandles $excluded).Status | Should -Be 'NotOpen'
		Should -Invoke Get-BrowserTab -Times 0
	}

	It "ignores a window whose title is not the browser's own" {
		Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]11; ProcessId = 500; ProcessName = 'firefox'; Title = 'Picture-in-Picture' }) }

		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs).Status | Should -Be 'NotOpen'
		Should -Invoke Get-BrowserTab -Times 0
	}

	Context "A window whose tab strip cannot be read" {
		# A window opened straight onto another virtual desktop may have no accessibility tree yet.
		BeforeEach {
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]10; ProcessId = 500; ProcessName = 'firefox'; Title = 'Inbox - Mozilla Firefox' }
					[PSCustomObject]@{ Handle = [IntPtr]20; ProcessId = 500; ProcessName = 'firefox'; Title = "One $([char]0x2014) Mozilla Firefox" }
				)
			}
			$script:TabNames = @('Inbox')
			Mock Get-BrowserTab { if ($WindowHandle -eq [IntPtr]10) { ConvertTo-TestTab -Names $script:TabNames } }
		}

		It "still finds the group by the tab its title shows, and changes nothing" {
			$result = Repair-BrowserGroupTab -Browser Firefox -Specs @($script:Specs[0])

			$result.Status | Should -Be 'Complete'
			$result.WindowHandle | Should -Be ([IntPtr]20)
			$result.OrderComplete | Should -BeTrue
			Should -Invoke Select-BrowserTab -Times 0
			Should -Invoke Start-Process -Times 0
		}

		It "reports a partial group found by title as unchecked instead of repairing it" {
			$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

			$result.Status | Should -Be 'Complete'
			$result.OrderComplete | Should -BeFalse
			$result.Message | Should -BeLike '*could not be read*'
			Should -Invoke Start-Process -Times 0
			Should -Invoke Move-BrowserTab -Times 0
		}

		It "does not remember the browser as unreadable while another window reads" {
			[void](Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs)
			[void](Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs)

			Should -Invoke Get-BrowserTab -Times 4 -Exactly
		}
	}

	Context "The tab cache of one Open-Browser call" {
		It "reads each window once across the groups of the call" {
			$cache = @{}

			[void](Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs -TabCache $cache)
			[void](Repair-BrowserGroupTab -Browser Firefox -Specs @($script:Specs[0]) -TabCache $cache)

			Should -Invoke Get-BrowserTab -Times 1 -Exactly
		}

		It "reads a window again after changing it" {
			$cache = @{}
			$script:TabNames = @('One', 'Three', 'Two')

			[void](Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs -TabCache $cache)

			$cache.ContainsKey('10') | Should -BeFalse
		}
	}

	It "opens nothing for a URL an unrecognized tab of the same site may hold, and says so" {
		# Both URLs are on example.com; 'Message' matches neither.
		$script:TabNames = @('One', 'Message')

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs @($script:Specs[0], $script:Specs[1])

		$result.Status | Should -Be 'Complete'
		$result.Message | Should -BeLike '*https://example.com/Two*'
		Should -Invoke Start-Process -Times 0
		Should -Invoke Move-BrowserTab -Times 0
	}

	It "fails without throwing when the browser cannot be started for a missing tab" {
		$script:TabNames = @('One', 'Three')
		Mock Start-Process { throw 'The system cannot find the file specified' }

		$result = Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs

		$result.Status | Should -Be 'Failed'
		$result.Message | Should -BeLike '*could not start*'
	}

	It "reports Unreadable, then skips the read for the same browser process" {
		Mock Get-BrowserTab { }

		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs).Status | Should -Be 'Unreadable'
		(Repair-BrowserGroupTab -Browser Firefox -Specs $script:Specs).Status | Should -Be 'Unreadable'

		Should -Invoke Get-BrowserTab -Times 1 -Exactly
	}
}
