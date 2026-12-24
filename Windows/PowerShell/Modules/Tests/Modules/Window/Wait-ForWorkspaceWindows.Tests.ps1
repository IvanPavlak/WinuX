#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Wait-ForWorkspaceWindows.ps1"
	. (Join-Path $ModuleRoot "Helper\Functions\Get-WindowsTerminalWindow.ps1")
	# The claim set the wait derives its pre-existing and excluded sets from.
	. "$FunctionsPath\New-WindowClaimSet.ps1"
	. (Join-Path $ModuleRoot "Helper\Functions\New-WaitClock.ps1")
	. (Join-Path $ModuleRoot "Tests\Modules\Support\FakeWaitClock.ps1")
}

Describe "Wait-ForWorkspaceWindows" {
	BeforeEach {
		Mock Resolve-LayoutTokens { param([hashtable]$LayoutEntry) $LayoutEntry }
		Mock Clear-WindowCache { }
		# Virtual time: poll sleeps, the stability floor, the grace period and the timeout all run
		# on the fake clock, so a test asserts how long the wait took without waiting for it.
		$script:clock = New-FakeWaitClock
		Mock New-WaitClock { $script:clock }
	}

	It "rejects empty layout input" {
		{ Wait-ForWorkspaceWindows -LayoutConfig @() } | Should -Throw
		Should -Invoke Clear-WindowCache -Times 0
	}

	Context "End-of-wait summary" {
		BeforeEach {
			Mock Write-LogDebug { }
			$script:quickWindow = [PSCustomObject]@{ Handle = [IntPtr]100; Title = "Quick"; ProcessName = "Quick"; Left = 0; Top = 0; Width = 800; Height = 600 }
			$script:slowWindow = [PSCustomObject]@{ Handle = [IntPtr]200; Title = "Slow"; ProcessName = "Slow"; Left = 0; Top = 0; Width = 800; Height = 600 }
			# The slow window appears only after the wait has polled a few times.
			$script:polls = 0
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'Quick') { return @($script:quickWindow) }
				if ($ProcessName -eq 'Slow') { $script:polls++; if ($script:polls -ge 4) { return @($script:slowWindow) } }
				@()
			}
		}

		It "writes one line per entry with when it was found and when it held still, marking the slowest" {
			$result = Wait-ForWorkspaceWindows -LayoutConfig @(@{ ProcessName = 'Quick' }, @{ ProcessName = 'Slow' }) -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.02 -FocusWindows:$false

			$result.Success | Should -BeTrue
			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like 'Wait summary (all stable after *' }
			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*[[]Quick[]] found at +*stable at +*[[]Quick[]]*' -and $Message -notlike '*slowest*' }
			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*[[]Slow[]] found at +*stable at +*[[]Slow[]]*<= slowest' }
		}

		It "reports an entry that never held still as such when the wait times out" {
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'Quick') { return @($script:quickWindow) }
				if ($ProcessName -eq 'Slow') {
					# Present, but retitled on every poll, so never stable.
					$script:polls++
					return @([PSCustomObject]@{ Handle = [IntPtr]200; Title = "Slow $($script:polls)"; ProcessName = "Slow"; Left = 0; Top = 0; Width = 800; Height = 600 })
				}
				@()
			}

			$result = Wait-ForWorkspaceWindows -LayoutConfig @(@{ ProcessName = 'Quick' }, @{ ProcessName = 'Slow' }) -TimeoutSeconds 1 -MinimumStableDurationSeconds 0.3 -PollIntervalSeconds 0.05 -FocusWindows:$false

			$result.Success | Should -BeFalse
			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like 'Wait summary (timed out after *' }
			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*[[]Slow[]] found at +*never stable*' }
		}
	}

	Context "Stability floor and fail-fast" {
		BeforeEach {
			$script:stableAppWindow = [PSCustomObject]@{
				Handle      = [IntPtr]100
				Title       = "App Main Window"
				ProcessName = "App"
				Left        = 10
				Top         = 10
				Width       = 800
				Height      = 600
			}

			Mock Get-WindowHandle {
				if ($ProcessName -eq 'App') { @($script:stableAppWindow) } else { @() }
			}
		}

		It "returns success without an extra collective settle once windows are individually stable (CollectiveStabilitySeconds defaults to 0)" {
			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(@{ ProcessName = 'App' }) `
				-TimeoutSeconds 10 `
				-MinimumStableDurationSeconds 0

			$result.Success | Should -BeTrue
			$result.WindowStates.Count | Should -Be 1
			# Individual stability tracking already resets on any change - the old
			# sequential collective phase added a guaranteed +1s to every open.
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 1.5
		}

		It "honors an explicit CollectiveStabilitySeconds settle when requested" {
			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(@{ ProcessName = 'App' }) `
				-TimeoutSeconds 10 `
				-MinimumStableDurationSeconds 0 `
				-CollectiveStabilitySeconds 0.4

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 0.4
		}

		It "abandons an entry whose process never appears instead of burning the whole timeout" {
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'pwsh' }) }

			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(
					@{ ProcessName = 'App' }
					@{ ProcessName = 'GhostProcessNeverRuns' }
				) `
				-TimeoutSeconds 30 `
				-MinimumStableDurationSeconds 0 `
				-ProcessAbsentGraceSeconds 1

			# The dead entry is abandoned after the grace period and the loop exits as soon
			# as everything else is stable - nowhere near the 30s timeout.
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 10
			$result.Success | Should -BeFalse
			@($result.Abandoned) | Should -Contain 'GhostProcessNeverRuns'
			@($result.AbandonedEntries)[0].ProcessName | Should -Be 'GhostProcessNeverRuns'
			# The stable window's state snapshot is still returned for downstream fallbacks.
			$result.WindowStates.Count | Should -Be 1
		}

		It "takes a process name that is not valid regex as an exact name, and abandons it when it is not running" {
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'pwsh' }) }

			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(
					@{ ProcessName = 'App' }
					@{ ProcessName = 'editor++' }
				) `
				-TimeoutSeconds 30 `
				-MinimumStableDurationSeconds 0 `
				-ProcessAbsentGraceSeconds 1

			@($result.Abandoned) | Should -Contain 'editor++'
		}

		It "finds the window of a process whose name is not valid regex" {
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'editor++') { @([PSCustomObject]@{ Handle = [IntPtr]300; Title = 'new 1 - Editor++'; ProcessName = 'editor++'; Left = 0; Top = 0; Width = 800; Height = 600 }) } else { @() }
			}

			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(@{ ProcessName = 'editor++'; WindowTitle = '*Editor++' }) `
				-TimeoutSeconds 10 `
				-MinimumStableDurationSeconds 0

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 5
		}

		It "does not abandon a running process whose name is not valid regex" {
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'editor++' }) }

			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(@{ ProcessName = 'editor++' }) `
				-TimeoutSeconds 2 `
				-MinimumStableDurationSeconds 0 `
				-ProcessAbsentGraceSeconds 1

			@($result.Abandoned).Count | Should -Be 0
		}

		It "never abandons an entry whose process is alive (only window/title still pending)" {
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'SlowApp' }) }

			$result = Wait-ForWorkspaceWindows `
				-LayoutConfig @(@{ ProcessName = 'SlowApp' }) `
				-TimeoutSeconds 2 `
				-MinimumStableDurationSeconds 0 `
				-ProcessAbsentGraceSeconds 1

			# Times out (window never appears) but is NOT abandoned - the process exists,
			# so the window may still be coming.
			$result.Success | Should -BeFalse
			@($result.Abandoned).Count | Should -Be 0
		}
	}

	Context "Per-desktop readiness (-OnDesktopReady)" {
		BeforeEach {
			$script:appWindow = [PSCustomObject]@{ Handle = [IntPtr]100; Title = 'App Main Window'; ProcessName = 'App'; Left = 10; Top = 10; Width = 800; Height = 600 }
			$script:slowWindow = [PSCustomObject]@{ Handle = [IntPtr]200; Title = 'Slow Main Window'; ProcessName = 'Slow'; Left = 20; Top = 20; Width = 800; Height = 600 }
			# Ordering is driven by the hand-over itself, never by the wall clock: a millisecond
			# deadline races the first poll under a loaded parallel suite run, and a first poll
			# landing after it completes every desktop at once. By default the slow window
			# appears only after a desktop has been handed over; $true makes it appear right away.
			$script:slowAppearsImmediately = $false
			# Slow polls answered empty after the hand-over before the slow window appears.
			$script:slowPollsAfterHandover = 0
			# When set, the App window disappears from enumeration once it has been handed over.
			$script:appVanishesAfterHandover = $false

			Mock Get-WindowHandle {
				$handedOver = @($script:readyFired).Count -gt 0
				if ($ProcessName -eq 'App') {
					if ($script:appVanishesAfterHandover -and $handedOver) { return @() }
					return @($script:appWindow)
				}
				if ($ProcessName -eq 'Slow') {
					if ($script:slowAppearsImmediately) { return @($script:slowWindow) }
					if (-not $handedOver) { return @() }
					if ($script:slowPollsAfterHandover -gt 0) { $script:slowPollsAfterHandover--; return @() }
					return @($script:slowWindow)
				}
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'App' }, [PSCustomObject]@{ ProcessName = 'Slow' }) }

			$script:readyFired = @()
			$script:onDesktopReady = {
				param($desktopNumber, $entries, $stableHandles, $abandonedEntries)
				$script:readyFired += [PSCustomObject]@{ Desktop = $desktopNumber; Count = @($entries).Count; Handle = @($entries)[0].Window.Handle; Entry = @($entries)[0].LayoutEntry; StableHandles = @($stableHandles); Abandoned = @($abandonedEntries) }
			}
			$script:layout = @(
				@{ ProcessName = 'App'; DesktopNumber = 1 }
				@{ ProcessName = 'Slow'; DesktopNumber = 2 }
			)
		}

		It "fires once for a desktop whose entries are all stable while another desktop still loads" {
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnDesktopReady $script:onDesktopReady

			$result.Success | Should -BeTrue
			$script:readyFired.Count | Should -Be 1
			$script:readyFired[0].Desktop | Should -Be 1
			$script:readyFired[0].Count | Should -Be 1
			$script:readyFired[0].Handle | Should -Be ([IntPtr]100)
			$script:readyFired[0].Entry.ProcessName | Should -Be 'App'
			# Every window stable in that poll comes along as the candidate set - here App alone,
			# since Slow had not appeared yet.
			@($script:readyFired[0].StableHandles) | Should -Be @([IntPtr]100)
			# Desktop 2 completed in the poll that completed the wait - never handed over.
			@($result.ReadyDesktops) | Should -Be @(1)
		}

		It "does not fire when every desktop completes in the same poll" {
			$script:slowAppearsImmediately = $true

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnDesktopReady $script:onDesktopReady

			$result.Success | Should -BeTrue
			$script:readyFired.Count | Should -Be 0
			@($result.ReadyDesktops).Count | Should -Be 0
		}

		It "treats a handed-over entry as ready for the rest of the wait, whatever its window does next" {
			# The caller moves and snaps the handed-over window, so it may look changed or even be
			# gone from a later enumeration; the wait must complete on the OTHER desktop alone.
			# Several polls see App gone and Slow still missing before Slow completes the wait.
			$script:appVanishesAfterHandover = $true
			$script:slowPollsAfterHandover = 3

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 3 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnDesktopReady $script:onDesktopReady

			# Success means the wait completed before its timeout - it did not stall on App.
			$result.Success | Should -BeTrue
			$script:readyFired.Count | Should -Be 1
		}

		It "lets an abandoned entry on the desktop count as done for the desktop's readiness" {
			$script:layout = @(
				@{ ProcessName = 'App'; DesktopNumber = 1 }
				@{ ProcessName = 'Ghost'; DesktopNumber = 1 }
				@{ ProcessName = 'Slow'; DesktopNumber = 2 }
			)
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 6 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -ProcessAbsentGraceSeconds 1 -OnDesktopReady $script:onDesktopReady

			# Ghost is abandoned after the grace period; desktop 1 is then ready with App alone.
			$script:readyFired.Count | Should -Be 1
			$script:readyFired[0].Desktop | Should -Be 1
			$script:readyFired[0].Count | Should -Be 1
			@($result.Abandoned).Count | Should -Be 1
			# The abandoned entry travels as a layout entry: with the callback (fourth argument),
			# so the per-desktop layout pass skips its not-found ladder, and in the result.
			@($script:readyFired[0].Abandoned).Count | Should -Be 1
			@($script:readyFired[0].Abandoned)[0].ProcessName | Should -Be 'Ghost'
			@($result.AbandonedEntries).Count | Should -Be 1
			@($result.AbandonedEntries)[0].ProcessName | Should -Be 'Ghost'
		}

		It "keeps the per-entry OnWindowStable callback alongside the desktop callback" {
			$script:stableFired = 0
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnWindowStable { $script:stableFired++ } -OnDesktopReady $script:onDesktopReady

			$result.Success | Should -BeTrue
			$script:stableFired | Should -Be 2
			$script:readyFired.Count | Should -Be 1
		}
	}

	Context "Stability credit and excluded windows" {
		# Two trims that leave the stability rules alone. A window that existed before the open
		# has nothing to stabilize (plain mode) or is another workspace's and never matches
		# (alongside, protected). Windows the launch actions created earn the floor as before.
		BeforeEach {
			$script:appWindow = [PSCustomObject]@{ Handle = [IntPtr]100; Title = 'App Main Window'; ProcessName = 'App'; Left = 10; Top = 10; Width = 800; Height = 600 }
			$script:extraAppWindows = @()
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'App') { return @(@($script:appWindow) + @($script:extraAppWindows)) }
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'App' }) }
			$script:layout = @(@{ ProcessName = 'App'; DesktopNumber = 1 })
		}

		It "counts a pre-existing window as stable on first sight instead of observing it for the stability floor" {
			$preExisting = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$preExisting.Add([IntPtr]100)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 3 -PollIntervalSeconds 0.05 -Claims (New-WindowClaimSet -Existing $preExisting)

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 2
			$result.WindowStates.ContainsKey([IntPtr]100) | Should -BeTrue
		}

		It "still observes a window outside the pre-existing set for the whole floor" {
			$preExisting = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$preExisting.Add([IntPtr]999)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 1 -PollIntervalSeconds 0.05 -Claims (New-WindowClaimSet -Existing $preExisting)

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 0.9
		}

		It "gives a window the launch actions created no credit for the time it was visible before the wait started" {
			# An application's first window can be replaced seconds after launch (VS Code hands
			# its window from the launcher to the main process, same title and size); only the
			# floor catches that, so nothing but the pre-open capture earns credit.
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 1 -PollIntervalSeconds 0.05

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 0.9
		}

		It "never matches an excluded window, and abandons an entry only such windows match after the grace period" {
			# A protected window is what the claim set excludes from the wait in plain mode.
			$excluded = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$excluded.Add([IntPtr]100)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -ProcessAbsentGraceSeconds 1 -Claims (New-WindowClaimSet -Protected $excluded)

			$result.Success | Should -BeFalse
			@($result.Abandoned).Count | Should -Be 1
			@($result.AbandonedEntries)[0].ProcessName | Should -Be 'App'
			$result.WindowStates.ContainsKey([IntPtr]100) | Should -BeFalse
			# The grace period, not the timeout.
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 5
		}

		It "matches the new window that appears next to an excluded one" {
			$excluded = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$excluded.Add([IntPtr]100)
			$script:extraAppWindows = @([PSCustomObject]@{ Handle = [IntPtr]300; Title = 'App New Window'; ProcessName = 'App'; Left = 0; Top = 0; Width = 800; Height = 600 })
			$script:stableHandle = $null

			# An alongside open's pre-existing window: excluded from the wait, never pre-existing.
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -Claims (New-WindowClaimSet -Existing $excluded -SkipExisting) -OnWindowStable { param($entry, $window) $script:stableHandle = $window.Handle }

			$result.Success | Should -BeTrue
			$script:stableHandle | Should -Be ([IntPtr]300)
		}
	}

	Context "Entry matching for the early move and the desktop hand-over" {
		# Get-WindowHandle matches process OR title. A title pattern that happens to match a
		# window of ANOTHER process ("\bSEUP\b" against "seup-ui - Visual Studio Code") must not
		# make that window the entry's match: the early move carried VS Code to the browser's
		# desktop after its own pass had placed it, and the open needed a second attempt.
		BeforeEach {
			$script:codeWindow = [PSCustomObject]@{ Handle = [IntPtr]300; Title = 'seup-ui - Visual Studio Code'; ProcessName = 'Code'; Left = 0; Top = 0; Width = 800; Height = 600 }
			$script:browserWindows = @()
			Mock Get-WindowHandle {
				# The OR match: the Code window matches the browser entry's title, browser windows
				# match its process.
				if ($ProcessName -match 'firefox') { return @(@($script:codeWindow) + @($script:browserWindows)) }
				if ($ProcessName -eq 'Code') { return @($script:codeWindow) }
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'firefox' }, [PSCustomObject]@{ ProcessName = 'Code' }) }
			$script:moved = @()
			$script:onStable = { param($entry, $window) $script:moved += [PSCustomObject]@{ Process = $entry.ProcessName; Handle = $window.Handle } }
			$script:readyFired = @()
			$script:onDesktopReady = { param($desktopNumber, $entries, $stableHandles, $abandoned) $script:readyFired += [PSCustomObject]@{ Desktop = $desktopNumber; Handles = @($stableHandles) } }
		}

		It "never matches an entry to a window of another process, whatever the title says" {
			$layout = @(@{ ProcessName = 'firefox'; WindowTitle = '.*\bSEUP\b.*'; DesktopNumber = 4 })

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 1.5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -ProcessAbsentGraceSeconds 0 -OnWindowStable $script:onStable

			$result.Success | Should -BeFalse
			$script:moved.Count | Should -Be 0
		}

		It "still counts a window of the entry's process by process alone for the wait while its title is loading, without an early move" {
			$script:browserWindows = @([PSCustomObject]@{ Handle = [IntPtr]301; Title = 'Problem loading page - Mozilla Firefox'; ProcessName = 'firefox'; Left = 0; Top = 0; Width = 800; Height = 600 })
			$layout = @(@{ ProcessName = 'firefox'; WindowTitle = '.*Slack.*'; DesktopNumber = 5 })

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			# The title never matched, so the window is left to the layout pass after the wait.
			$script:moved.Count | Should -Be 0
		}

		It "hands a desktop over only when its titled entries match by title, not merely by process" {
			# Desktop 5: a titled browser entry stable on a browser window whose title does not
			# match it yet. Desktop 1: the Code entry. The Slow entry keeps the wait going.
			$script:browserWindows = @([PSCustomObject]@{ Handle = [IntPtr]301; Title = 'Problem loading page - Mozilla Firefox'; ProcessName = 'firefox'; Left = 0; Top = 0; Width = 800; Height = 600 })
			Mock Get-WindowHandle {
				if ($ProcessName -match 'firefox') { return @(@($script:codeWindow) + @($script:browserWindows)) }
				if ($ProcessName -eq 'Code') { return @($script:codeWindow) }
				if ($ProcessName -eq 'Slow' -and @($script:readyFired).Count -gt 0) { return @([PSCustomObject]@{ Handle = [IntPtr]302; Title = 'Slow'; ProcessName = 'Slow'; Left = 0; Top = 0; Width = 800; Height = 600 }) }
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'firefox' }, [PSCustomObject]@{ ProcessName = 'Code' }, [PSCustomObject]@{ ProcessName = 'Slow' }) }
			$layout = @(
				@{ ProcessName = 'Code'; DesktopNumber = 1 }
				@{ ProcessName = 'firefox'; WindowTitle = '.*Slack.*'; DesktopNumber = 5 }
				@{ ProcessName = 'Slow'; DesktopNumber = 2 }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnDesktopReady $script:onDesktopReady

			$result.Success | Should -BeTrue
			@($script:readyFired | Where-Object { $_.Desktop -eq 1 }).Count | Should -Be 1
			@($script:readyFired | Where-Object { $_.Desktop -eq 5 }).Count | Should -Be 0
			# The browser window is stable, so it is still a legitimate claim for the desktop-1 pass.
			@($script:readyFired[0].Handles) | Should -Contain ([IntPtr]301)
		}

		It "hands the desktop over once the titled entry's window carries the title" {
			$script:browserWindows = @([PSCustomObject]@{ Handle = [IntPtr]301; Title = 'MyOrg - Slack - Mozilla Firefox'; ProcessName = 'firefox'; Left = 0; Top = 0; Width = 800; Height = 600 })
			Mock Get-WindowHandle {
				if ($ProcessName -match 'firefox') { return @(@($script:codeWindow) + @($script:browserWindows)) }
				if ($ProcessName -eq 'Slow' -and @($script:readyFired).Count -gt 0) { return @([PSCustomObject]@{ Handle = [IntPtr]302; Title = 'Slow'; ProcessName = 'Slow'; Left = 0; Top = 0; Width = 800; Height = 600 }) }
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'firefox' }, [PSCustomObject]@{ ProcessName = 'Slow' }) }
			$layout = @(
				@{ ProcessName = 'firefox'; WindowTitle = '.*Slack.*'; DesktopNumber = 5 }
				@{ ProcessName = 'Slow'; DesktopNumber = 2 }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -OnDesktopReady $script:onDesktopReady

			$result.Success | Should -BeTrue
			@($script:readyFired | Where-Object { $_.Desktop -eq 5 }).Count | Should -Be 1
		}
	}

	Context "A titled entry holds out for its title (-TitleGraceSeconds)" {
		# A splash screen is a window of the application's process and holds still long enough to
		# pass for the real one. The windows on screen depend on the virtual time.
		BeforeEach {
			$script:splash = [PSCustomObject]@{ Handle = [IntPtr]501; Title = 'App'; ProcessName = 'App'; Left = 0; Top = 0; Width = 540; Height = 270 }
			$script:main = [PSCustomObject]@{ Handle = [IntPtr]502; Title = 'App 1.2'; ProcessName = 'App'; Left = 0; Top = 0; Width = 1600; Height = 900 }
			$script:mainAppearsMs = 3000
			$script:splashStays = $false
			Mock Get-WindowHandle {
				$mainIsThere = $script:clock.ElapsedMs() -ge $script:mainAppearsMs
				$present = @()
				if (-not $mainIsThere -or $script:splashStays) { $present += $script:splash }
				if ($mainIsThere) { $present += $script:main }
				$present
			}
			$script:layout = @(@{ ProcessName = 'App'; WindowTitle = 'App \d.*' })
			$script:moved = @()
			$script:onStable = { param($entry, $window) $script:moved += $window.Handle }
		}

		It "does not end on the splash screen but on the window that carries the title" {
			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			@($result.WindowStates.Keys) | Should -Be @([IntPtr]502)
			$script:moved | Should -Be @([IntPtr]502)
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 4
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 4.5
		}

		It "takes the window that carries the title while the splash screen is still listed first" {
			$script:splashStays = $true

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			$script:moved | Should -Be @([IntPtr]502)
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 4.5
		}

		It "counts a window whose title never matches once the grace period is over, without an early move" {
			$script:mainAppearsMs = [long]::MaxValue

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			@($result.WindowStates.Keys) | Should -Be @([IntPtr]501)
			$script:moved.Count | Should -Be 0
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 15
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 15.5
		}

		It "measures the grace period from the first window of the entry, not from the start of the wait" {
			Mock Get-WindowHandle { if ($script:clock.ElapsedMs() -ge 5000) { $script:splash } }

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -ProcessAbsentGraceSeconds 0

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 20
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 20.5
		}

		It "does not wait for a window that carries the title but never grows to a usable size" {
			$script:mainAppearsMs = 0
			$script:splashStays = $true
			$script:main.Width = 10
			$script:main.Height = 10

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60

			$result.Success | Should -BeTrue
			@($result.WindowStates.Keys) | Should -Be @([IntPtr]501)
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 15.5
		}

		It "never holds out past half of the timeout, so such a window cannot turn into a timeout" {
			$script:mainAppearsMs = [long]::MaxValue

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 6

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeGreaterOrEqual 3
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 3.5
		}

		It "counts the window right away when the grace period is 0" {
			# The splash screen is listed first, and with no grace period the title gives no preference.
			$script:mainAppearsMs = 0
			$script:splashStays = $true

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -TitleGraceSeconds 0

			$result.Success | Should -BeTrue
			@($result.WindowStates.Keys) | Should -Be @([IntPtr]501)
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 1.5
		}

		It "does not hold back a window that existed before the open" {
			$script:mainAppearsMs = [long]::MaxValue

			$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 60 -Claims (New-WindowClaimSet -Existing @([IntPtr]501))

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 0.5
		}

		It "does not hold back <Name>" -ForEach @(
			@{ Name = 'an untitled entry'; Process = 'App'; Title = $null }
			@{ Name = 'a browser entry'; Process = 'firefox'; Title = '.*Slack.*' }
		) {
			$script:mainAppearsMs = [long]::MaxValue
			$script:splash.ProcessName = $Process
			$entry = @{ ProcessName = $Process }
			if ($Title) { $entry.WindowTitle = $Title }

			$result = Wait-ForWorkspaceWindows -LayoutConfig @($entry) -TimeoutSeconds 60 -FocusWindows:$false

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 1.5
		}
	}

	Context "Entries sharing one process under different titles" {
		# Two VS Code folders, or a titled VS Code entry next to an untitled catch-all: each entry
		# waits for its OWN window, and no two of them settle on the same one. Get-WindowHandle
		# answers with every window of the process, as its process-OR-title match does.
		BeforeAll {
			function New-CodeWindow {
				param([int]$Handle, [string]$Title, [string]$Process = 'Code')
				[PSCustomObject]@{ Handle = [IntPtr]$Handle; Title = $Title; ProcessName = $Process; Left = 0; Top = 0; Width = 800; Height = 600 }
			}
		}

		BeforeEach {
			$script:codeWindows = @()
			$script:browserWindows = @()
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'Code') { return @($script:codeWindows) }
				if ($ProcessName -eq 'firefox') { return @($script:browserWindows) }
				@()
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'Code' }, [PSCustomObject]@{ ProcessName = 'firefox' }) }
			$script:stableOn = @{}
			$script:onStable = {
				param($entry, $window)
				$entryLabel = if ($entry.WindowTitle) { [string]$entry.WindowTitle } else { '<catch-all>' }
				$script:stableOn[$entryLabel] = $window.Handle
			}
		}

		It "settles a titled entry on its own window and the catch-all on a window no sibling title matches" {
			# Enumeration lists the titled window first; the catch-all comes first in the layout.
			$script:codeWindows = @(
				New-CodeWindow -Handle 401 -Title 'Alpha - Visual Studio Code'
				New-CodeWindow -Handle 402 -Title 'Other - Visual Studio Code'
			)
			$layout = @(
				@{ ProcessName = 'Code' }
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha - Visual Studio Code$' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			$script:stableOn['<catch-all>'] | Should -Be ([IntPtr]402)
			$script:stableOn['Alpha - Visual Studio Code$'] | Should -Be ([IntPtr]401)
		}

		It "never counts a window of the process whose title is not the titled entry's own" {
			# Only the catch-all's window exists: the titled entry keeps waiting (and times out).
			$script:codeWindows = @(New-CodeWindow -Handle 411 -Title 'Other - Visual Studio Code')
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha - Visual Studio Code$' }
				@{ ProcessName = 'Code' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 1 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeFalse
			$script:stableOn.ContainsKey('Alpha - Visual Studio Code$') | Should -BeFalse
			$script:stableOn['<catch-all>'] | Should -Be ([IntPtr]411)
			# The process is alive, so the titled entry is still pending, never abandoned.
			@($result.Abandoned).Count | Should -Be 0
		}

		It "never counts a window a titled sibling's title describes for the catch-all" {
			$script:codeWindows = @(New-CodeWindow -Handle 421 -Title 'Alpha - Visual Studio Code')
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha - Visual Studio Code$' }
				@{ ProcessName = 'Code' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 1 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeFalse
			$script:stableOn['Alpha - Visual Studio Code$'] | Should -Be ([IntPtr]421)
			$script:stableOn.ContainsKey('<catch-all>') | Should -BeFalse
		}

		It "gives two titled entries of one process two distinct windows" {
			# Both titles match the first window ('Alpha' is in 'Alpha Beta'); the second entry
			# must take the other window instead of sharing it.
			$script:codeWindows = @(
				New-CodeWindow -Handle 431 -Title 'Alpha Beta - Visual Studio Code'
				New-CodeWindow -Handle 432 -Title 'Beta - Visual Studio Code'
			)
			$layout = @(
				@{ ProcessName = 'Code'; WindowTitle = 'Alpha' }
				@{ ProcessName = 'Code'; WindowTitle = 'Beta' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			$script:stableOn['Alpha'] | Should -Be ([IntPtr]431)
			$script:stableOn['Beta'] | Should -Be ([IntPtr]432)
		}

		It "keeps browser entries counting any window of their process, shared or not" {
			# Browser titles resolve while the page loads; the wait leaves them to the layout pass.
			$script:browserWindows = @(New-CodeWindow -Handle 441 -Title 'Problem loading page - Mozilla Firefox' -Process 'firefox')
			$layout = @(
				@{ ProcessName = 'firefox'; WindowTitle = '.*Slack.*' }
				@{ ProcessName = 'firefox'; WindowTitle = '.*Mail.*' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 5 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			# Neither title matches the shared window, so neither entry moves it early.
			$script:stableOn.Count | Should -Be 0
		}
	}

	Context "Which browser window a titled browser entry tracks" {
		# A titled browser entry matches every window of its browser, in z-order. A blank window
		# that never leaves its generic title, or a reordering of the windows, must not keep the
		# entry from the window that already shows its page.
		BeforeAll {
			function New-BrowserWindow {
				param([int]$Handle, [string]$Title)
				[PSCustomObject]@{ Handle = [IntPtr]$Handle; Title = $Title; ProcessName = 'firefox'; Left = 0; Top = 0; Width = 800; Height = 600 }
			}
		}

		BeforeEach {
			$script:browserWindows = @()
			$script:rotate = $false
			$script:enumerations = 0
			Mock Get-WindowHandle {
				if ($ProcessName -ne 'firefox') { return @() }
				$all = @($script:browserWindows)
				if (-not $script:rotate -or $all.Count -lt 2) { return $all }
				# Every enumeration lists the windows in another z-order, the way focusing, moving
				# and snapping reorder them while the wait runs.
				$shift = $script:enumerations++ % $all.Count
				@($all[$shift..($all.Count - 1)]) + @(if ($shift -gt 0) { $all[0..($shift - 1)] })
			}
			Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'firefox' }) }
			$script:stableOn = @{}
			$script:onStable = { param($entry, $window) $script:stableOn[[string]$entry.WindowTitle] = $window.Handle }
		}

		It "tracks the window carrying the entry's title when a blank window and another group's window are above it" {
			$script:browserWindows = @(
				New-BrowserWindow -Handle 501 -Title 'Mozilla Firefox'
				New-BrowserWindow -Handle 503 -Title 'Other Page - Mozilla Firefox'
				New-BrowserWindow -Handle 502 -Title 'MyOrg/MyRepo - Mozilla Firefox'
			)
			$layout = @(@{ ProcessName = 'firefox'; WindowTitle = '.*MyRepo.*' })

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 3 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			$script:stableOn['.*MyRepo.*'] | Should -Be ([IntPtr]502)
		}

		It "gives each entry its own titled window and settles within the floor while the z-order keeps changing" {
			$script:rotate = $true
			$script:browserWindows = @(
				New-BrowserWindow -Handle 511 -Title 'Mozilla Firefox'
				New-BrowserWindow -Handle 512 -Title 'MyOrg/MyRepo - Mozilla Firefox'
				New-BrowserWindow -Handle 513 -Title 'Inbox - Mail - Mozilla Firefox'
			)
			$layout = @(
				@{ ProcessName = 'firefox'; WindowTitle = '.*MyRepo.*' }
				@{ ProcessName = 'firefox'; WindowTitle = '.*Mail.*' }
			)

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 1 -PollIntervalSeconds 0.1 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			$script:stableOn['.*MyRepo.*'] | Should -Be ([IntPtr]512)
			$script:stableOn['.*Mail.*'] | Should -Be ([IntPtr]513)
			# The reordering no longer restarts the stability clock: the floor, not the timeout.
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 2
		}

		It "keeps the window it already tracks while no window carries its title yet" {
			# Neither window carries the entry's title; the reordering must not swap the tracked
			# handle and restart the clock on every poll.
			$script:rotate = $true
			$script:browserWindows = @(
				New-BrowserWindow -Handle 521 -Title 'Problem loading page - Mozilla Firefox'
				New-BrowserWindow -Handle 522 -Title 'Other Page - Mozilla Firefox'
			)
			$layout = @(@{ ProcessName = 'firefox'; WindowTitle = '.*MyRepo.*' })

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 1 -PollIntervalSeconds 0.1 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeTrue
			($script:clock.ElapsedMs() / 1000) | Should -BeLessThan 2
		}

		It "still does not count a window that has only its generic title" {
			$script:browserWindows = @(New-BrowserWindow -Handle 531 -Title 'Mozilla Firefox')
			$layout = @(@{ ProcessName = 'firefox'; WindowTitle = '.*MyRepo.*' })

			$result = Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 1 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

			$result.Success | Should -BeFalse
			$script:stableOn.ContainsKey('.*MyRepo.*') | Should -BeFalse
		}

		Context "Early move of two browser groups on different desktops" {
			# Entry B's own window is still blank while entry A's window has loaded, so B tracks
			# A's window by process. The early move must wait for B's own title: moving A's window
			# to B's desktop costs two desktop moves, and B's real window would never move early.
			BeforeEach {
				$script:windowA = New-BrowserWindow -Handle 541 -Title 'MyOrg/MyRepo - Mozilla Firefox'
				$script:windowB = New-BrowserWindow -Handle 542 -Title 'Mozilla Firefox'
				$script:browserWindows = @($script:windowA, $script:windowB)
				$script:firefoxEnumerations = 0
				# Slow keeps the wait going until B's window has taken its title and settled.
				$script:slowWindow = [PSCustomObject]@{ Handle = [IntPtr]549; Title = 'Slow'; ProcessName = 'Slow'; Left = 0; Top = 0; Width = 800; Height = 600 }
				Mock Get-WindowHandle {
					if ($ProcessName -eq 'firefox') {
						$script:firefoxEnumerations++
						if ($script:firefoxEnumerations -ge 8) { $script:windowB.Title = 'Inbox - Mail - Mozilla Firefox' }
						return @($script:browserWindows)
					}
					if ($ProcessName -eq 'Slow' -and $script:firefoxEnumerations -ge 16) { return @($script:slowWindow) }
					@()
				}
				Mock Get-Process { @([PSCustomObject]@{ ProcessName = 'firefox' }, [PSCustomObject]@{ ProcessName = 'Slow' }) }
				$script:fired = @()
				$script:onStable = { param($entry, $window) $script:fired += [PSCustomObject]@{ Title = [string]$entry.WindowTitle; Handle = $window.Handle } }
				$script:layout = @(
					@{ ProcessName = 'firefox'; WindowTitle = '.*MyRepo.*'; DesktopNumber = 4 }
					@{ ProcessName = 'firefox'; WindowTitle = '.*Mail.*'; DesktopNumber = 5 }
					@{ ProcessName = 'Slow'; DesktopNumber = 1 }
				)
			}

			It "never fires the early move for an entry on another group's loaded window" {
				$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

				$result.Success | Should -BeTrue
				@($script:fired | Where-Object { $_.Title -eq '.*Mail.*' -and $_.Handle -eq [IntPtr]541 }).Count | Should -Be 0
				@($script:fired | Where-Object { $_.Title -eq '.*MyRepo.*' }).Handle | Should -Be @([IntPtr]541)
			}

			It "fires the early move for the entry on its own window once that window takes its title" {
				$result = Wait-ForWorkspaceWindows -LayoutConfig $script:layout -TimeoutSeconds 10 -MinimumStableDurationSeconds 0 -PollIntervalSeconds 0.05 -FocusWindows:$false -OnWindowStable $script:onStable

				$result.Success | Should -BeTrue
				@($script:fired | Where-Object { $_.Title -eq '.*Mail.*' }).Handle | Should -Be @([IntPtr]542)
			}
		}
	}
}
