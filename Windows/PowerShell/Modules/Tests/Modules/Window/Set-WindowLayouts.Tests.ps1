#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Set-WindowLayouts.ps1"
	# The claim set every ownership rule below is expressed through; the function builds an
	# all-claimable one itself when none is passed.
	. "$FunctionsPath\New-WindowClaimSet.ps1"

	# The pre-snap inset source, stubbed so Mock can attach in a dot-sourced unit and so these
	# cases never read the live session configuration. It has its own suite.
	function Get-WindowInsetPercent { }
	# The desktop lookup the duplicate-key claim prefers candidates by; stubbed for the same
	# reason (the real one needs the VirtualDesktop module). Its own suite covers it.
	function Get-WindowDesktopIndex { param([IntPtr]$WindowHandle) }
}

Describe "Set-WindowLayouts" {
	BeforeEach {
		Mock Get-WindowInsetPercent { 0.05 }
		Mock Initialize-PositionedWindowTracking { }
		Mock Test-Path { $false }
		Mock Write-Error { }
		Mock Resolve-LayoutTokens { param([hashtable]$LayoutEntry) $LayoutEntry }
	}

	It "returns when ConfigPath does not exist" {
		Set-WindowLayouts -ConfigPath "C:\\Missing\\layout.psd1"

		Should -Invoke Initialize-PositionedWindowTracking -Times 1
		Should -Invoke Test-Path -Times 1
		Should -Invoke Write-Error -Times 1
	}

	Context "Claims.SkipExisting (alongside eligibility)" {
		# In alongside mode only the windows THIS open created may be laid out. Ineligible
		# candidates are dropped before any entry can claim one, so an entry left with nothing
		# reports "Not Found" - a countable shortfall - instead of silently placing nothing and
		# leaving the caller to believe the layout was complete.
		#
		# The entries below carry no Zone and no X/Y/Width/Height, so the positioning branch is
		# skipped entirely and the result status is all these tests need to observe.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
		}

		BeforeAll {
			$script:browserEntry = @(@{ ProcessName = 'chrome' })
		}

		It "reports Not Found when every candidate window existed before the workspace opened" {
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]0xA1001; Title = 'New Tab - Google Chrome'; ProcessName = 'chrome' })
			}

			$existing = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existing.Add([IntPtr]0xA1001)

			$results = @(Set-WindowLayouts -LayoutConfig $browserEntry -Claims (New-WindowClaimSet -Existing $existing -SkipExisting))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Not Found'
		}

		It "configures a window that this open created" {
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]0xA1002; Title = 'New Tab - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4242 })
			}

			$existing = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existing.Add([IntPtr]0xA1001)

			$results = @(Set-WindowLayouts -LayoutConfig $browserEntry -Claims (New-WindowClaimSet -Existing $existing -SkipExisting))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Configured'
		}

		It "counts a pre-existing window normally when SkipExisting is not set" {
			# Control: the exclusion is alongside-only. A normal open legitimately re-uses
			# windows that were already on screen.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]0xA1001; Title = 'New Tab - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4242 })
			}

			$existing = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existing.Add([IntPtr]0xA1001)

			$results = @(Set-WindowLayouts -LayoutConfig $browserEntry -Claims (New-WindowClaimSet -Existing $existing))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Configured'
		}

		It "leaves an eligible window for a later duplicate entry instead of losing it to an earlier one" {
			# Two identical entries, two candidate windows, one of them pre-existing. The
			# ineligible window must not be claimed-then-skipped by the first entry: that
			# consumed the entry, produced no result, and left the handle unclaimed for the
			# second entry to lose itself on in exactly the same way.
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]0xA2001; Title = 'New Tab - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4242 }
					[PSCustomObject]@{ Handle = [IntPtr]0xA2002; Title = 'New Tab - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4243 }
				)
			}

			$existing = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existing.Add([IntPtr]0xA2001)

			$duplicateEntries = @(@{ ProcessName = 'chrome' }, @{ ProcessName = 'chrome' })
			$results = @(Set-WindowLayouts -LayoutConfig $duplicateEntries -Claims (New-WindowClaimSet -Existing $existing -SkipExisting))

			$results.Count | Should -Be 2
			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 1
			@($results | Where-Object { $_.Status -eq 'Not Found' }).Count | Should -Be 1
		}
	}

	Context "Claims.Protected (plain-open preservation)" {
		# A preserved alongside workspace's window matches layout regexes exactly like any
		# other ("Browser" matches any browser window). It must be dropped from the candidate
		# list before claiming - a starved entry reports "Not Found" instead of stealing the
		# preserved window - and the per-window backstop must refuse one that arrives by a
		# path bypassing the filter.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
		}

		BeforeAll {
			$script:protectedBrowserEntry = @(@{ ProcessName = 'chrome' })

			function New-ProtectedSet {
				param([int[]]$Handle)
				$set = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
				foreach ($item in $Handle) { [void]$set.Add([IntPtr]$item) }
				New-WindowClaimSet -Protected $set
			}
		}

		It "reports Not Found when the only candidate is a protected window" {
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]0xC1001; Title = 'YouTube - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4242 })
			}

			$results = @(Set-WindowLayouts -LayoutConfig $protectedBrowserEntry -Claims (New-ProtectedSet 0xC1001))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Not Found'
		}

		It "still claims an unprotected sibling next to a protected one" {
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]0xC1001; Title = 'YouTube - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4242 }
					[PSCustomObject]@{ Handle = [IntPtr]0xC1002; Title = 'GitHub - Google Chrome'; ProcessName = 'chrome'; ProcessId = 4243 }
				)
			}

			$results = @(Set-WindowLayouts -LayoutConfig $protectedBrowserEntry -Claims (New-ProtectedSet 0xC1001))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Configured'
			$results[0].Handle | Should -Be ([IntPtr]0xC1002)
		}

		It "never claims a protected window recovered by the wait-phase handle fallback" {
			# ExpectedWindowState's handle-recovery fallback resurrects windows the title search
			# missed - the exclusion (filter first, move-loop backstop behind it) must refuse a
			# protected window arriving by that route too.
			Mock Get-WindowHandle {
				param($ProcessName, $WindowTitle)
				if ($WindowTitle) { return $null }
				@([PSCustomObject]@{ Handle = [IntPtr]0xC1001; Title = 'Drifted Title'; ProcessName = 'chrome'; ProcessId = 4242 })
			}
			$expectedState = @{ ([IntPtr]0xC1001) = [PSCustomObject]@{ Title = 'YouTube - Google Chrome' } }
			$titleEntry = @(@{ ProcessName = 'chrome'; WindowTitle = 'YouTube.*' })

			$results = @(Set-WindowLayouts -LayoutConfig $titleEntry -ExpectedWindowState $expectedState `
					-Claims (New-ProtectedSet 0xC1001))

			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 0
		}
	}

	Context "SingleZone plumbing (zone-based positioning)" {
		# A single-zone layout (Zone = "Fullscreen" on the one-zone "Zero" grid) must reach
		# Add-PositionedWindow with -SingleZone so Snap-AllWindows places the window directly
		# instead of steering FancyZones' relative Win+Arrow, which has no neighbouring zone
		# to resolve to on a single-zone grid.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-MonitorSpecs {
				[PSCustomObject]@{
					Primary = [PSCustomObject]@{ X = 0; Y = 0; WorkX = 0; WorkY = 0; WorkWidth = 2000; WorkHeight = 1000 }
				}
			}
			Mock Move-WindowToVirtualDesktop { $true }
			# The window is reported already at the adjusted (inset) bounds, so the
			# post-positioning verification passes and Add-PositionedWindow is reached.
			Mock Get-InsetWindowBounds {
				[PSCustomObject]@{ AdjustedX = 100; AdjustedY = 50; AdjustedWidth = 1800; AdjustedHeight = 900; ZoneCenterX = 1000; ZoneCenterY = 500 }
			}
			Mock Resize-Windows { $script:LastResizeWindowsResult = [PSCustomObject]@{ ResizedCount = 1 } }
			# The pass's read-back of its moved windows (its own context covers it).
			Mock Wait-Until { $true }
			Mock Add-PositionedWindow { }
			Mock Get-WindowHandle {
				@([PSCustomObject]@{
						Handle = [IntPtr]0xB1001; Title = 'Claude'; ProcessName = 'claude'; ProcessId = 4242
						Left = 100; Top = 50; Width = 1800; Height = 900
					})
			}

			$script:LastMoveWindowToVirtualDesktopResult = $null
		}

		BeforeAll {
			$script:fullscreenEntry = @(@{ ProcessName = 'claude'; DesktopNumber = 2; Zone = 'Fullscreen'; Monitor = 'Primary' })
			$script:zeroMonitorConfig = @{ Primary = @{ VirtualDesktopLayouts = @{ 2 = 'Zero' } } }
			$script:dummyMonitorInfo = @([PSCustomObject]@{ DeviceName = '\\.\DISPLAY1' })
		}

		It "tracks the window with -SingleZone when the resolved layout has one zone" {
			Mock Get-FancyZone {
				[PSCustomObject]@{ X = 0; Y = 0; Width = 2000; Height = 1000; ZoneIndex = 0; ZoneName = 'Fullscreen'; TotalZoneCount = 1 }
			}

			$null = Set-WindowLayouts -LayoutConfig $fullscreenEntry -MonitorInfo $dummyMonitorInfo -MonitorConfig $zeroMonitorConfig

			Should -Invoke Add-PositionedWindow -Times 1 -Exactly -ParameterFilter {
				$SingleZone -eq $true -and $DesktopNumber -eq 2 -and $ExpectedX -eq 0 -and $ExpectedWidth -eq 2000
			}
		}

		It "tracks the window without -SingleZone when the resolved layout has multiple zones" {
			Mock Get-FancyZone {
				[PSCustomObject]@{ X = 0; Y = 0; Width = 2000; Height = 1000; ZoneIndex = 0; ZoneName = 'Left'; TotalZoneCount = 2 }
			}

			$null = Set-WindowLayouts -LayoutConfig $fullscreenEntry -MonitorInfo $dummyMonitorInfo -MonitorConfig $zeroMonitorConfig

			Should -Invoke Add-PositionedWindow -Times 1 -Exactly -ParameterFilter { -not $SingleZone }
		}
	}

	Context "Per-desktop pipelining filters (Claims.Candidates, Claims.Excluded, KeepPositionedWindows)" {
		# Same shape as the alongside-eligibility cases: no Zone and no coordinates, so the
		# positioning branch is skipped and the result rows are all that matters. A catch-all
		# entry matches BOTH windows of its process, which is exactly why these filters are
		# enforced on the candidate list rather than left to the title regex.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]0xB1001; Title = 'Docs - Google Chrome'; ProcessName = 'chrome' }
					[PSCustomObject]@{ Handle = [IntPtr]0xB1002; Title = 'Mail - Google Chrome'; ProcessName = 'chrome' }
				)
			}
			$script:chromeEntry = @(@{ ProcessName = 'chrome' })
		}

		It "claims only the windows inside the claim set's candidates" {
			$candidates = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$candidates.Add([IntPtr]0xB1002)

			$results = @(Set-WindowLayouts -LayoutConfig $script:chromeEntry -Claims (New-WindowClaimSet -Candidates $candidates))

			$configured = @($results | Where-Object { $_.Status -eq 'Configured' })
			$configured.Count | Should -Be 1
			$configured[0].Handle | Should -Be ([IntPtr]0xB1002)
		}

		It "reports Not Found when no candidate window is eligible, after a single search" {
			$candidates = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$candidates.Add([IntPtr]0xB1003)

			$results = @(Set-WindowLayouts -LayoutConfig $script:chromeEntry -Claims (New-WindowClaimSet -Candidates $candidates))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Not Found'
			# A per-desktop pass never runs the 0.5 s + 1 s ladder: a miss means the window is
			# not stable yet, and the pass after the wait places it.
			Should -Invoke Start-Sleep -Times 0 -Exactly
		}

		It "never claims a window in the claim set's excluded set" {
			$excluded = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$excluded.Add([IntPtr]0xB1001)

			$results = @(Set-WindowLayouts -LayoutConfig $script:chromeEntry -Claims (New-WindowClaimSet -Excluded $excluded))

			$configured = @($results | Where-Object { $_.Status -eq 'Configured' })
			$configured.Count | Should -Be 1
			$configured[0].Handle | Should -Be ([IntPtr]0xB1002)
		}

		It "claims every match when neither filter is given" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:chromeEntry)

			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 2
		}

		It "counts duplicate keys over the whole layout while processing only the -DesktopNumbers entries" {
			# The same catch-all key on desktops 1 and 2: processing desktop 2 alone must still claim
			# exactly ONE window - a subset of one entry would have "applied the layout to all".
			$layout = @(
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
				@{ ProcessName = 'chrome'; DesktopNumber = 2 }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout -DesktopNumbers 2)

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Configured'
			$results[0].DesktopNumber | Should -Be 2
			$results[0].EntryKey | Should -Be '2|||chrome|'
		}

		It "skips the entries named in -SkipEntryKeys and still counts them as duplicates" {
			$layout = @(
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
				@{ ProcessName = 'chrome'; DesktopNumber = 2 }
			)
			$placed = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$placed.Add([IntPtr]0xB1001)

			$results = @(Set-WindowLayouts -LayoutConfig $layout -SkipEntryKeys '2|||chrome|' -Claims (New-WindowClaimSet -Excluded $placed))

			# Only desktop 1's entry runs, as a duplicate-key entry, and claims the one unplaced window.
			$results.Count | Should -Be 1
			$results[0].DesktopNumber | Should -Be 1
			$results[0].Handle | Should -Be ([IntPtr]0xB1002)
		}

		It "puts the entry key on every result row, Not Found included" {
			$candidates = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$candidates.Add([IntPtr]0xB1003)

			$results = @(Set-WindowLayouts -LayoutConfig @(@{ ProcessName = 'chrome'; DesktopNumber = 3 }) -Claims (New-WindowClaimSet -Candidates $candidates))

			$results[0].Status | Should -Be 'Not Found'
			$results[0].EntryKey | Should -Be '3|||chrome|'
		}

		It "leaves the positioned-window tracking alone with -KeepPositionedWindows" {
			$null = Set-WindowLayouts -LayoutConfig $script:chromeEntry -KeepPositionedWindows

			Should -Invoke Initialize-PositionedWindowTracking -Times 0 -Exactly
		}

		It "resets the positioned-window tracking by default" {
			$null = Set-WindowLayouts -LayoutConfig $script:chromeEntry

			Should -Invoke Initialize-PositionedWindowTracking -Times 1 -Exactly
		}
	}

	Context "Duplicate-key claiming prefers a candidate already on the entry's desktop" {
		# Two catch-all entries for the same process on desktops 1 and 2, two windows the wait's
		# early move has already put on those desktops - but enumerated in the OPPOSITE order.
		# Claiming in enumeration order would move each window to the other's desktop.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]0xB1001; Title = 'Docs - Google Chrome'; ProcessName = 'chrome' }
					[PSCustomObject]@{ Handle = [IntPtr]0xB1002; Title = 'Mail - Google Chrome'; ProcessName = 'chrome' }
				)
			}
			# 0-based desktop indexes: window 1 sits on desktop 2, window 2 on desktop 1.
			Mock Get-WindowDesktopIndex {
				if ($WindowHandle -eq [IntPtr]0xB1001) { 1 } else { 0 }
			}
			$script:twoDesktopLayout = @(
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
				@{ ProcessName = 'chrome'; DesktopNumber = 2 }
			)
		}

		It "claims for each entry the window already on its desktop" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:twoDesktopLayout)

			$configured = @($results | Where-Object { $_.Status -eq 'Configured' })
			$configured.Count | Should -Be 2
			($configured | Where-Object { $_.DesktopNumber -eq 1 }).Handle | Should -Be ([IntPtr]0xB1002)
			($configured | Where-Object { $_.DesktopNumber -eq 2 }).Handle | Should -Be ([IntPtr]0xB1001)
		}

		It "resolves each candidate's desktop once per run" {
			$null = Set-WindowLayouts -LayoutConfig $script:twoDesktopLayout

			Should -Invoke Get-WindowDesktopIndex -Times 2 -Exactly
		}

		It "keeps every candidate in the pool when none is on the entry's desktop" {
			Mock Get-WindowDesktopIndex { 7 }

			$results = @(Set-WindowLayouts -LayoutConfig $script:twoDesktopLayout)

			$configured = @($results | Where-Object { $_.Status -eq 'Configured' })
			$configured.Count | Should -Be 2
			@($configured.Handle | Sort-Object -Unique).Count | Should -Be 2
		}

		It "keeps a candidate whose desktop cannot be resolved in the pool" {
			Mock Get-WindowDesktopIndex { throw 'RPC server unavailable' }

			$results = @(Set-WindowLayouts -LayoutConfig $script:twoDesktopLayout)

			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 2
		}
	}

	Context "AbandonedEntries (no retry ladder for entries the wait abandoned)" {
		# The three-attempt search ladder (0.5 s, then 1 s) rides out transient title drift on a
		# window that exists. An entry the wait abandoned has no window and no process, so the
		# ladder only delayed the pass by 1.5 s per such entry.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-WindowHandle { @() }
			$script:ghostEntry = @(@{ ProcessName = 'ghost' })
		}

		It "searches once and never sleeps for an entry the wait abandoned, and still reports it Not Found" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:ghostEntry -AbandonedEntries @(@{ ProcessName = 'ghost' }))

			$results.Count | Should -Be 1
			$results[0].Status | Should -Be 'Not Found'
			Should -Invoke Start-Sleep -Times 0 -Exactly
			Should -Invoke Get-WindowHandle -Times 1 -Exactly
		}

		It "keeps the three-attempt ladder for an entry that was not abandoned" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:ghostEntry -AbandonedEntries @(@{ ProcessName = 'other' }))

			$results[0].Status | Should -Be 'Not Found'
			Should -Invoke Start-Sleep -Times 2 -Exactly
			Should -Invoke Get-WindowHandle -Times 3 -Exactly
		}
	}

	Context "Several entries of one process, layout order and slots" {
		# Entries without a Zone or coordinates skip positioning, so the result rows are all these
		# cases observe. The window search honours -ProcessName (a regex, as the real
		# Get-WindowHandle treats it) and -WindowTitle separately - Set-WindowLayouts never passes both.
		BeforeAll {
			function New-TestWindow {
				param([int64]$Handle, [string]$Title, [string]$Process = 'Code')
				[PSCustomObject]@{ Handle = [IntPtr]$Handle; Title = $Title; ProcessName = $Process; ProcessId = 4242 }
			}
		}

		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Move-WindowToVirtualDesktop { $true }
			Mock Get-WindowDesktopIndex { 0 }
			$script:windowPool = @()
			Mock Get-WindowHandle {
				param($ProcessName, $WindowTitle)
				@($script:windowPool | Where-Object {
						if ($WindowTitle) { $_.Title -match $WindowTitle } else { $_.ProcessName -match "^(?:$ProcessName)$" }
					})
			}
		}

		It "processes entries by desktop, then file order, and stamps every Configured row with its LayoutOrder and Slot" {
			$script:windowPool = @(
				foreach ($index in 1..6) { New-TestWindow -Handle (0xE000 + $index) -Title "App $index" -Process "app$index" }
			)
			$layout = @(
				@{ ProcessName = 'app2'; DesktopNumber = 2 }
				@{ ProcessName = 'app1'; DesktopNumber = 1 }
				@{ ProcessName = 'app3'; DesktopNumber = 1 }
				@{ ProcessName = 'app4'; DesktopNumber = 1 }
				@{ ProcessName = 'app5'; DesktopNumber = 2 }
				@{ ProcessName = 'app6'; DesktopNumber = 1 }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			@($results | ForEach-Object { $_.ProcessName }) | Should -Be @('app1', 'app3', 'app4', 'app6', 'app2', 'app5')
			@($results | ForEach-Object { $_.LayoutOrder }) | Should -Be @(0, 1, 2, 3, 4, 5)
			# Slot = the ordinal among the entries of the same desktop, monitor and zone.
			@($results | ForEach-Object { $_.Slot }) | Should -Be @(1, 2, 3, 4, 1, 2)
		}

		It "never gives a window an earlier entry placed to a later, different entry" {
			$script:windowPool = @(New-TestWindow -Handle 0xE101 -Title 'Alpha - Visual Studio Code')
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
				@{ ProcessName = 'Code'; WindowTitle = '(Alpha|Beta)' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			$results.Count | Should -Be 2
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha' }).Handle | Should -Be ([IntPtr]0xE101)
			($results | Where-Object { $_.EntryKey -eq '1|||Code|(Alpha|Beta)' }).Status | Should -Be 'Not Found'
		}

		It "keeps the untitled catch-all off every window a titled sibling matches, even when it comes first" {
			$script:windowPool = @(
				New-TestWindow -Handle 0xE201 -Title 'Alpha - Visual Studio Code'
				New-TestWindow -Handle 0xE202 -Title 'Other - Visual Studio Code'
			)
			$layout = @(
				@{ ProcessName = 'Code' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha - Visual Studio Code$' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			$catchAll = @($results | Where-Object { $_.EntryKey -eq '1|||Code|' })
			$catchAll.Count | Should -Be 1
			$catchAll[0].Status | Should -Be 'Configured'
			$catchAll[0].Handle | Should -Be ([IntPtr]0xE202)
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha - Visual Studio Code$' }).Handle | Should -Be ([IntPtr]0xE201)
		}

		It "reports the catch-all Not Found when every window of its process belongs to a titled sibling" {
			$script:windowPool = @(New-TestWindow -Handle 0xE301 -Title 'Alpha - Visual Studio Code')
			$layout = @(
				@{ ProcessName = 'Code' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha - Visual Studio Code$' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			($results | Where-Object { $_.EntryKey -eq '1|||Code|' }).Status | Should -Be 'Not Found'
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha - Visual Studio Code$' }).Handle | Should -Be ([IntPtr]0xE301)
		}

		It "never lets a titled entry whose title misses fall back to a window matching another entry's title" {
			$script:windowPool = @(New-TestWindow -Handle 0xE401 -Title 'Beta - Visual Studio Code')
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
				@{ ProcessName = 'Code'; WindowTitle = 'Beta' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha' }).Status | Should -Be 'Not Found'
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Beta' }).Handle | Should -Be ([IntPtr]0xE401)
		}

		It "still falls back to the sole window of the process that no other entry's title matches" {
			$script:windowPool = @(
				New-TestWindow -Handle 0xE501 -Title 'Beta - Visual Studio Code'
				New-TestWindow -Handle 0xE502 -Title 'Drifted caption - Visual Studio Code'
			)
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
				@{ ProcessName = 'Code'; WindowTitle = 'Beta' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha' }).Handle | Should -Be ([IntPtr]0xE502)
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Beta' }).Handle | Should -Be ([IntPtr]0xE501)
		}

		It "never lets the title-miss fallback land on a window an earlier entry already claimed" {
			# '(Code)' is another process key than 'Code' - not a sibling - but matches the same window.
			$script:windowPool = @(New-TestWindow -Handle 0xE601 -Title 'Untitled - Visual Studio Code')
			$layout = @(
				@{ ProcessName = '(Code)' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout)

			($results | Where-Object { $_.EntryKey -eq '1|||(Code)|' }).Handle | Should -Be ([IntPtr]0xE601)
			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha' }).Status | Should -Be 'Not Found'
		}

		It "never recovers a window an earlier entry claimed through the wait's pre-captured handles" {
			$script:windowPool = @(New-TestWindow -Handle 0xE701 -Title 'Untitled - Visual Studio Code')
			$expectedState = @{ ([IntPtr]0xE701) = [PSCustomObject]@{ Title = 'Alpha - Visual Studio Code' } }
			$layout = @(
				@{ ProcessName = '(Code)' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout -ExpectedWindowState $expectedState)

			($results | Where-Object { $_.EntryKey -eq '1|||Code|Alpha' }).Status | Should -Be 'Not Found'
			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 1
		}

		It "pins a duplicate entry to the window recorded for its desktop|monitor|zone|slot key" {
			$script:windowPool = @(
				New-TestWindow -Handle 0xE801 -Title 'Docs - Google Chrome' -Process 'chrome'
				New-TestWindow -Handle 0xE802 -Title 'Mail - Google Chrome' -Process 'chrome'
			)
			$layout = @(
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
			)
			$pinned = @{
				'1|||1' = @{ Handle = [int64]0xE802; ProcessName = 'chrome' }
				'1|||2' = @{ Handle = [int64]0xE801; ProcessName = 'chrome' }
			}

			$results = @(Set-WindowLayouts -LayoutConfig $layout -Claims (New-WindowClaimSet -PinnedMap $pinned))

			($results | Where-Object { $_.Slot -eq 1 }).Handle | Should -Be ([IntPtr]0xE802)
			($results | Where-Object { $_.Slot -eq 2 }).Handle | Should -Be ([IntPtr]0xE801)
		}

		It "ignores a pin keyed without a slot" {
			$script:windowPool = @(
				New-TestWindow -Handle 0xE901 -Title 'Docs - Google Chrome' -Process 'chrome'
				New-TestWindow -Handle 0xE902 -Title 'Mail - Google Chrome' -Process 'chrome'
			)
			$layout = @(
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
				@{ ProcessName = 'chrome'; DesktopNumber = 1 }
			)
			$pinned = @{ '1||' = @{ Handle = [int64]0xE902; ProcessName = 'chrome' } }

			$results = @(Set-WindowLayouts -LayoutConfig $layout -Claims (New-WindowClaimSet -PinnedMap $pinned))

			# No valid pin and no zone geometry: the first candidate, as without any pin.
			($results | Where-Object { $_.Slot -eq 1 }).Handle | Should -Be ([IntPtr]0xE901)
		}
	}

	Context "Batched placement (every move issued, then one read-back)" {
		# A pass moves every window first and reads them back together, instead of a fixed settle
		# and a cached read after each move: the pass costs about its slowest window, not the sum.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-MonitorSpecs {
				[PSCustomObject]@{
					Primary = [PSCustomObject]@{ X = 0; Y = 0; WorkX = 0; WorkY = 0; WorkWidth = 2000; WorkHeight = 1000 }
				}
			}
			Mock Move-WindowToVirtualDesktop { $true }
			Mock Get-InsetWindowBounds {
				[PSCustomObject]@{ AdjustedX = 100; AdjustedY = 50; AdjustedWidth = 1800; AdjustedHeight = 900; ZoneCenterX = 1000; ZoneCenterY = 500 }
			}
			Mock Get-FancyZone {
				[PSCustomObject]@{ X = 0; Y = 0; Width = 2000; Height = 1000; ZoneIndex = 0; ZoneName = $ZoneName; TotalZoneCount = 2 }
			}
			$script:placementSteps = [System.Collections.Generic.List[string]]::new()
			Mock Resize-Windows {
				$script:placementSteps.Add("move $([int64]$WindowHandle)")
				$script:LastResizeWindowsResult = [PSCustomObject]@{ ResizedCount = 1 }
			}
			Mock Wait-Until { $script:placementSteps.Add('read-back'); $true }
			Mock Add-PositionedWindow { $script:placementSteps.Add("track $([int64]$WindowHandle)") }
			$script:batchWindows = @(
				[PSCustomObject]@{ Handle = [IntPtr]0xA001; Title = 'One'; ProcessName = 'one'; ProcessId = 1; Left = 100; Top = 50; Width = 1800; Height = 900 }
				[PSCustomObject]@{ Handle = [IntPtr]0xA002; Title = 'Two'; ProcessName = 'two'; ProcessId = 2; Left = 100; Top = 50; Width = 1800; Height = 900 }
				[PSCustomObject]@{ Handle = [IntPtr]0xA003; Title = 'Three'; ProcessName = 'three'; ProcessId = 3; Left = 100; Top = 50; Width = 1800; Height = 900 }
			)
			Mock Get-WindowHandle {
				param($ProcessName, $WindowTitle)
				@($script:batchWindows | Where-Object { $_.ProcessName -eq $ProcessName })
			}
			$script:LastMoveWindowToVirtualDesktopResult = $null
			$script:batchLayout = @(
				@{ ProcessName = 'one'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Left' }
				@{ ProcessName = 'two'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Right' }
				@{ ProcessName = 'three'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Right' }
			)
			$script:batchMonitorConfig = @{ Primary = @{ VirtualDesktopLayouts = @{ 1 = 'Two' } } }
			$script:batchMonitorInfo = @([PSCustomObject]@{ DeviceName = '\\.\DISPLAY1' })
		}

		It "moves every window, reads them back once, then tracks each in layout order" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:batchLayout -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig)

			$script:placementSteps | Should -Be @(
				"move $(0xA001)", "move $(0xA002)", "move $(0xA003)",
				'read-back',
				"track $(0xA001)", "track $(0xA002)", "track $(0xA003)"
			)
			@($results | Where-Object { $_.Status -eq 'Configured' }).Count | Should -Be 3
			($results | ForEach-Object { [int64]$_.Handle }) | Should -Be @(0xA001, 0xA002, 0xA003)
		}

		It "pays no fixed settle after a move that reads back in place" {
			$null = Set-WindowLayouts -LayoutConfig $script:batchLayout -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig

			Should -Invoke Start-Sleep -Times 0 -Exactly
			Should -Invoke Wait-Until -Times 1 -Exactly
		}

		It "reads back only the windows that moved, and says when the read-back hits its ceiling" {
			Mock Resize-Windows {
				$script:placementSteps.Add("move $([int64]$WindowHandle)")
				$moved = if ([int64]$WindowHandle -eq 0xA002) { 0 } else { 1 }
				$script:LastResizeWindowsResult = [PSCustomObject]@{ ResizedCount = $moved }
			}
			Mock Wait-Until { $false }

			$null = Set-WindowLayouts -LayoutConfig $script:batchLayout -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig

			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*read-back hit its*ceiling with 2 moved window(s)*' }
		}

		It "skips the read-back when no window moved" {
			Mock Resize-Windows { $script:LastResizeWindowsResult = [PSCustomObject]@{ ResizedCount = 0 } }

			$null = Set-WindowLayouts -LayoutConfig $script:batchLayout -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig

			Should -Invoke Wait-Until -Times 0 -Exactly
		}

		It "retries a window that still reads elsewhere only after the whole pass was read back" {
			Mock Wait-Until { $script:placementSteps.Add('read-back'); $false }
			$script:batchWindows = @(
				[PSCustomObject]@{ Handle = [IntPtr]0xA001; Title = 'One'; ProcessName = 'one'; ProcessId = 1; Left = 900; Top = 600; Width = 1800; Height = 900 }
			)

			$null = Set-WindowLayouts -LayoutConfig @($script:batchLayout[0]) -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig

			$script:placementSteps | Should -Be @("move $(0xA001)", 'read-back', "move $(0xA001)")
			Should -Invoke Add-PositionedWindow -Times 0 -Exactly
		}

		It "keeps a Not Found row in its layout position among the placed rows" {
			$layout = @(
				$script:batchLayout[0]
				@{ ProcessName = 'missing'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Left' }
				$script:batchLayout[1]
			)

			$results = @(Set-WindowLayouts -LayoutConfig $layout -MonitorInfo $script:batchMonitorInfo -MonitorConfig $script:batchMonitorConfig)

			@($results | ForEach-Object { $_.ProcessName }) | Should -Be @('one', 'missing', 'two')
			@($results | ForEach-Object { $_.Status }) | Should -Be @('Configured', 'Not Found', 'Configured')
		}
	}

	Context "Layout order through zone positioning" {
		# Same harness as the SingleZone cases: every window already sits at the inset bounds, so
		# the post-positioning verification passes and Add-PositionedWindow is reached.
		BeforeEach {
			Mock Test-LogVerbose { $false }
			Mock Write-LogDebug { }
			Mock Clear-WindowCache { }
			Mock Start-Sleep { }
			Mock Get-MonitorSpecs {
				[PSCustomObject]@{
					Primary = [PSCustomObject]@{ X = 0; Y = 0; WorkX = 0; WorkY = 0; WorkWidth = 2000; WorkHeight = 1000 }
				}
			}
			Mock Move-WindowToVirtualDesktop { $true }
			Mock Get-InsetWindowBounds {
				[PSCustomObject]@{ AdjustedX = 100; AdjustedY = 50; AdjustedWidth = 1800; AdjustedHeight = 900; ZoneCenterX = 1000; ZoneCenterY = 500 }
			}
			Mock Resize-Windows { $script:LastResizeWindowsResult = [PSCustomObject]@{ ResizedCount = 1 } }
			# The pass's read-back of its moved windows (its own context covers it).
			Mock Wait-Until { $true }
			Mock Add-PositionedWindow { }
			Mock Get-FancyZone {
				[PSCustomObject]@{ X = 0; Y = 0; Width = 2000; Height = 1000; ZoneIndex = 0; ZoneName = $ZoneName; TotalZoneCount = 2 }
			}
			$script:zoneWindows = @(
				[PSCustomObject]@{ Handle = [IntPtr]0xF001; Title = 'Alpha - Visual Studio Code'; ProcessName = 'Code'; ProcessId = 1; Left = 100; Top = 50; Width = 1800; Height = 900 }
				[PSCustomObject]@{ Handle = [IntPtr]0xF002; Title = 'Beta - Visual Studio Code'; ProcessName = 'Code'; ProcessId = 1; Left = 100; Top = 50; Width = 1800; Height = 900 }
				[PSCustomObject]@{ Handle = [IntPtr]0xF003; Title = 'Slack'; ProcessName = 'slack'; ProcessId = 2; Left = 100; Top = 50; Width = 1800; Height = 900 }
			)
			Mock Get-WindowHandle {
				param($ProcessName, $WindowTitle)
				@($script:zoneWindows | Where-Object {
						if ($WindowTitle) { $_.Title -match $WindowTitle } else { $_.ProcessName -eq $ProcessName }
					})
			}
			$script:LastMoveWindowToVirtualDesktopResult = $null
			$script:stackedLayout = @(
				@{ ProcessName = 'slack'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Right' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Left' }
				@{ ProcessName = 'Code'; WindowTitle = 'Beta'; DesktopNumber = 1; Monitor = 'Primary'; Zone = 'Left' }
			)
			$script:twoZoneMonitorConfig = @{ Primary = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
			$script:dummyMonitorInfo = @([PSCustomObject]@{ DeviceName = '\\.\DISPLAY1' })
		}

		It "tracks every placed window with its entry's LayoutOrder" {
			$null = Set-WindowLayouts -LayoutConfig $script:stackedLayout -MonitorInfo $script:dummyMonitorInfo -MonitorConfig $script:twoZoneMonitorConfig

			Should -Invoke Add-PositionedWindow -Times 3 -Exactly
			Should -Invoke Add-PositionedWindow -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]0xF003 -and $LayoutOrder -eq 0 }
			Should -Invoke Add-PositionedWindow -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]0xF001 -and $LayoutOrder -eq 1 }
			Should -Invoke Add-PositionedWindow -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]0xF002 -and $LayoutOrder -eq 2 }
		}

		It "numbers the slots of entries sharing a zone in file order and starts each zone at 1" {
			$results = @(Set-WindowLayouts -LayoutConfig $script:stackedLayout -MonitorInfo $script:dummyMonitorInfo -MonitorConfig $script:twoZoneMonitorConfig)

			$configured = @($results | Where-Object { $_.Status -eq 'Configured' })
			$configured.Count | Should -Be 3
			($configured | Where-Object { $_.Handle -eq [IntPtr]0xF003 }).Slot | Should -Be 1
			($configured | Where-Object { $_.Handle -eq [IntPtr]0xF001 }).Slot | Should -Be 1
			($configured | Where-Object { $_.Handle -eq [IntPtr]0xF002 }).Slot | Should -Be 2
			($configured | Where-Object { $_.Handle -eq [IntPtr]0xF002 }).ZoneName | Should -Be 'Left'
		}
	}
}
