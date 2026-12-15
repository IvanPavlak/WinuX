function Repair-BrowserGroupTab {
	<#
	.SYNOPSIS
		Brings a browser group's window to a known state: every URL open, in config order, first
		URL active.

	.DESCRIPTION
		The tab-aware already-open check Open-Browser runs for a browser whose
		`Universal.Browsers.<Name>.TabAware` is `$true`. A browser window's title shows only its
		active tab, so a title check cannot see a group whose tabs sit behind another tab, and
		cannot tell a complete group from a partial one. This function reads every tab instead:

		1. Reads the tabs of every window of the browser (Get-BrowserTab), skipping the windows in
		   `ExcludeHandles` and windows whose title is not the browser's own (Get-BrowserTitlePattern).
		   A window whose title is not the browser's own (Firefox rewrites it for a moment after a
		   tab switch) has the windows looked at again 150 ms later, so it is not skipped.
		   A window whose tab strip cannot be read (a browser builds it lazily, so a window that was
		   never shown, such as one opened straight onto another virtual desktop, may have none yet)
		   still takes part, as a window holding one tab: the page its title shows. It can be found
		   to hold the group that way, as the title check would find it, but is never changed.
		2. Asks Get-BrowserTabRepairPlan which window holds the group and what it lacks.
		3. Opens the missing URLs as new tabs of that window, with one browser start for all of them: the window is brought to the
		   foreground (focus confirmed with Confirm-WindowForeground, retried for about a second
		   since an app started a moment before can hold the foreground; a window on another virtual
		   desktop has its desktop shown first, since a browser opens a new tab only in a window
		   of the desktop on screen, and the desktop that was showing comes back at the end),
		   the browser is started with the
		   browser's `NewTabArg` and the URL, and the function waits, up to
		   `BrowserGroupMatching.TabAware.NewTabLoadSeconds`, for that window to hold a tab whose
		   title matches the URL.
		4. Moves the group's tabs to the front in config order (Move-BrowserTab). A move that would
		   cross a browser tab group, or that does not take effect (a pinned tab is in the way), ends
		   the reordering with a warning; the tabs stay where they are.
		5. Selects the group's first tab (Select-BrowserTab), so the window's title shows it and the
		   workspace layout can match the window by that title.

		No tab is ever closed. A URL the plan reports `Unconfirmed` (another URL of the same site
		matched and an unrecognized tab may be this one) is neither opened nor moved, and `Message`
		names it. The result's `Status` is:

		- `Complete`  - every URL was already open in the group's window; no tab was opened or
		                moved (step 5 may still have run). `OrderComplete` is $false when the
		                tabs are out of order and could not be moved, or when the window was found
		                by its title alone (its tabs could not be read, so they were not checked).
		- `Repaired`  - tabs were opened or moved; `OrderComplete` says whether the order is now
		                the config order.
		- `NotOpen`   - no window holds the group; the caller opens it as a new window.
		- `Failed`    - a missing tab could not be opened or did not arrive in the group's window,
		                or the final check found a URL missing. A window holding the group was found,
		                so the caller does not open the group again (that would duplicate it): it
		                warns with `Message`.
		- `Unreadable`- no window's tab strip could be read; the caller falls back to the title check
		                (Test-BrowserGroupAlreadyOpen). The browser's process ids are remembered for
		                the session, so later calls skip straight to the fallback until the browser
		                is restarted.

	.PARAMETER Browser
		Browser name, a key of `Universal.Browsers`.

	.PARAMETER Specs
		The group's URLs in config order: objects with `Url`, built by Open-Browser.

	.PARAMETER ExcludeHandles
		Window handles that are never read or changed (a preserved workspace's windows).

	.PARAMETER TabCache
		Optional hashtable shared by the calls of one Open-Browser run: window handle (as a
		string) to the tabs read from it, an empty array for a strip that could not be read. A
		window is read once per run instead of once per group; a window this function changes is
		dropped from the cache so the next call reads it again.

	.OUTPUTS
		PSCustomObject: Status, WindowHandle, Opened, Moved, OrderComplete, Message.

	.EXAMPLE
		Repair-BrowserGroupTab -Browser Firefox -Specs @([PSCustomObject]@{ Url = "https://example.com/" })
		Makes sure a Firefox window holds the example.com tab, opening it when it is missing.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[string]$Browser,

		[Parameter(Mandatory)]
		[object[]]$Specs,

		[Parameter()]
		[System.Collections.Generic.HashSet[IntPtr]]$ExcludeHandles,

		[Parameter()]
		[hashtable]$TabCache
	)

	$result = [PSCustomObject]@{
		Status        = 'NotOpen'
		WindowHandle  = $null
		Opened        = 0
		Moved         = 0
		OrderComplete = $true
		Message       = $null
	}

	$browserConfig = (Get-ConfigSetting -Path 'Universal.Browsers' -Default @{})[$Browser]
	$processNames = Get-ConfigSetting -Path 'BrowserGroupMatching.BrowserProcessNames' -Default @{}
	$tabAwareConfig = Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware' -Default @{}
	$processName = if ($processNames.ContainsKey($Browser)) { $processNames[$Browser] } else { $Browser.ToLower() }
	$titlePattern = Get-BrowserTitlePattern -BrowserName $Browser
	$readMilliseconds = if ($null -ne $tabAwareConfig.TabReadMilliseconds) { [int]$tabAwareConfig.TabReadMilliseconds } else { 1000 }
	$newTabLoadSeconds = if ($null -ne $tabAwareConfig.NewTabLoadSeconds) { [int]$tabAwareConfig.NewTabLoadSeconds } else { 10 }
	if ($null -eq $TabCache) {
		$TabCache = @{}
	}

	if (-not $script:BrowserTabUnreadableProcessIds) {
		$script:BrowserTabUnreadableProcessIds = [System.Collections.Generic.HashSet[int]]::new()
	}

	$processWindows = @(Get-WindowHandle -ProcessName $processName -ErrorAction SilentlyContinue | Where-Object {
			-not ($ExcludeHandles -and $ExcludeHandles.Contains($_.Handle))
		})
	# Firefox rewrites a window's title for a moment just after another tab was made active (blank,
	# or the page title without the browser's name): such a window would be skipped as not the
	# browser's own, and its group opened again as a duplicate window. When a window's title is
	# not the browser's own, look at the windows again once the titles have settled: once per
	# Open-Browser call (the shared TabCache), so a window that is never the browser's own (a
	# picture-in-picture player) costs the wait once, not once per group.
	if ($titlePattern -and -not $TabCache.ContainsKey('TitlesSettled') -and @($processWindows | Where-Object { [string]$_.Title -notmatch $titlePattern }).Count -gt 0) {
		$TabCache['TitlesSettled'] = $true
		Start-Sleep -Milliseconds 150
		Clear-WindowCache
		$processWindows = @(Get-WindowHandle -ProcessName $processName -ErrorAction SilentlyContinue | Where-Object {
				-not ($ExcludeHandles -and $ExcludeHandles.Contains($_.Handle))
			})
	}
	$windows = @($processWindows | Where-Object { -not $titlePattern -or [string]$_.Title -match $titlePattern })
	if ($windows.Count -eq 0) {
		return $result
	}

	$knownUnreadable = @($windows | Where-Object { -not $script:BrowserTabUnreadableProcessIds.Contains([int]$_.ProcessId) }).Count -eq 0
	if ($knownUnreadable) {
		$result.Status = 'Unreadable'
		return $result
	}

	$readWindows = [System.Collections.Generic.List[object]]::new()
	$titleOnlyWindows = [System.Collections.Generic.List[object]]::new()
	foreach ($window in $windows) {
		$cacheKey = [string]$window.Handle
		if (-not $TabCache.ContainsKey($cacheKey)) {
			$TabCache[$cacheKey] = @(Get-BrowserTab -WindowHandle $window.Handle -TimeoutMilliseconds $readMilliseconds)
		}
		$tabs = @($TabCache[$cacheKey])
		if ($tabs.Count -gt 0) {
			$readWindows.Add([PSCustomObject]@{ Handle = $window.Handle; Tabs = $tabs })
		}
		else {
			$titleOnlyWindows.Add($window)
		}
	}
	if ($readWindows.Count -eq 0) {
		foreach ($window in $windows) {
			[void]$script:BrowserTabUnreadableProcessIds.Add([int]$window.ProcessId)
		}
		$result.Status = 'Unreadable'
		return $result
	}

	# A window whose strip could not be read takes part with the one tab its title shows.
	$titleOnlyHandles = [System.Collections.Generic.HashSet[IntPtr]]::new()
	$planWindows = [System.Collections.Generic.List[object]]::new($readWindows)
	foreach ($window in $titleOnlyWindows) {
		$pageTitle = [string]$window.Title
		if ($titlePattern) {
			$pageTitle = $pageTitle -replace "\s*[—–-]\s*(?:$titlePattern)\s*$", ''
		}
		[void]$titleOnlyHandles.Add($window.Handle)
		$planWindows.Add([PSCustomObject]@{
				Handle = $window.Handle
				Tabs   = @([PSCustomObject]@{ Index = 0; Name = $pageTitle; IsSelected = $true; InTabGroup = $false; Element = $null })
			})
	}

	$plan = Get-BrowserTabRepairPlan -Windows $planWindows.ToArray() -Specs $Specs -Browser $Browser
	if ($plan.Status -eq 'NotOpen') {
		return $result
	}

	$handle = $plan.WindowHandle
	$cacheKey = [string]$handle
	$result.WindowHandle = $handle
	Write-LogDebug "  [Repair-BrowserGroupTab] Group window [$handle]: $($plan.Status), tab per URL => [$($plan.Assignment -join ', ')]"
	if (@($plan.Unconfirmed).Count -gt 0) {
		$unconfirmedUrls = @($plan.Unconfirmed | ForEach-Object { $Specs[$_].Url }) -join ', '
		$result.Message = "no tab recognized as [$unconfirmedUrls]; an unrecognized tab of the same site may be it, so none was opened"
	}

	# Found by its title alone: nothing about its other tabs is known, so nothing is changed.
	if ($titleOnlyHandles.Contains($handle)) {
		$result.Status = 'Complete'
		if ($plan.Status -ne 'Complete') {
			$result.OrderComplete = $false
			$result.Message = "tabs of its window could not be read - found by the window title, missing tabs and order not checked"
		}
		return $result
	}

	# Already whole and in order: the tabs just read are current, so only the selection is left.
	if ($plan.Status -eq 'Complete') {
		$groupTabs = @($TabCache[$cacheKey])
		# The first URL may have no tab (unconfirmed): index -1 would pick the last tab.
		$firstTab = if ($plan.Assignment[0] -ge 0) { $groupTabs[$plan.Assignment[0]] }
		if ($firstTab -and -not $firstTab.IsSelected) {
			$TabCache.Remove($cacheKey)
			if (-not (Select-BrowserTab -Tab $firstTab)) {
				Write-LogDebug "  [Repair-BrowserGroupTab] Could not select the group's first tab [$($firstTab.Name)]" -Style Warning
			}
		}
		$result.Status = 'Complete'
		return $result
	}

	# Everything below changes the window: later calls must read it again.
	$TabCache.Remove($cacheKey)

	# A browser opens a new tab in a window of the virtual desktop on screen, never in one on
	# another desktop: show the group's window's desktop for the repair, and come back after.
	$returnToDesktop = -1
	$windowDesktop = Get-WindowDesktopIndex -WindowHandle $handle
	if ($windowDesktop -ge 0) {
		$currentDesktop = try { Get-CurrentVirtualDesktopIndex } catch { -1 }
		if ($currentDesktop -ge 0 -and $currentDesktop -ne $windowDesktop -and (Switch-VirtualDesktop -Index $windowDesktop)) {
			$returnToDesktop = $currentDesktop
		}
	}

	try {
		# 3. Open the missing URLs in the group's window: one browser start for all of them (a start
		#    costs far more than a tab), then wait until each has arrived in that window.
		$missingSpecs = @($plan.Missing)
		if ($missingSpecs.Count -gt 0) {
			$tabCountBefore = @(Get-BrowserTab -WindowHandle $handle -TimeoutMilliseconds $readMilliseconds).Count

			# An app started a moment before (a workspace's own openers) can hold the foreground for
			# a while: keep trying for about a second before giving up.
			if (-not (Confirm-WindowForeground -WindowHandle $handle -BaseSettleMs 50 -MaxAttempts 8)) {
				$result.Status = 'Failed'
				$result.Message = "could not focus the group's window to open [$(@($missingSpecs | ForEach-Object { $Specs[$_].Url }) -join ', ')]"
				return $result
			}

			$launchArguments = @(foreach ($specIndex in $missingSpecs) {
					if ($browserConfig -and $browserConfig.NewTabArg) { [string]$browserConfig.NewTabArg }
					[string]$Specs[$specIndex].Url
				})
			try {
				Start-Process $browserConfig.Exe -ArgumentList $launchArguments -ErrorAction Stop
			}
			catch {
				$result.Status = 'Failed'
				$result.Message = "could not start [$Browser] to open [$(@($missingSpecs | ForEach-Object { $Specs[$_].Url }) -join ', ')]: $($_.Exception.Message)"
				return $result
			}

			$pending = @($missingSpecs)
			$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
			while ($pending.Count -gt 0 -and $stopwatch.Elapsed.TotalSeconds -lt $newTabLoadSeconds) {
				Start-Sleep -Milliseconds 250
				$tabsNow = @(Get-BrowserTab -WindowHandle $handle -TimeoutMilliseconds 0)
				if ($tabsNow.Count -le $tabCountBefore) { continue }
				$windowPlan = Get-BrowserTabRepairPlan -Windows @([PSCustomObject]@{ Handle = $handle; Tabs = $tabsNow }) -Specs $Specs -Browser $Browser
				if ($windowPlan.Status -eq 'NotOpen') { continue }
				# A URL opened here whose page title does not show it (no word of its path) comes back
				# Unconfirmed, not assigned: the new page of its site is the tab that arrived.
				$pending = @($pending | Where-Object { $windowPlan.Assignment[$_] -lt 0 -and @($windowPlan.Unconfirmed) -notcontains $_ })
			}
			if ($pending.Count -gt 0) {
				$result.Status = 'Failed'
				$result.Opened = $missingSpecs.Count - $pending.Count
				$result.Message = "the tab for [$(@($pending | ForEach-Object { $Specs[$_].Url }) -join ', ')] did not open in the group's window within $newTabLoadSeconds s"
				return $result
			}
			$result.Opened = $missingSpecs.Count
		}

		# 4. Move the group's tabs to the front, in config order.
		for ($targetIndex = 0; $targetIndex -lt $Specs.Count; $targetIndex++) {
			$tabs = @(Get-BrowserTab -WindowHandle $handle -TimeoutMilliseconds $readMilliseconds)
			$windowPlan = Get-BrowserTabRepairPlan -Windows @([PSCustomObject]@{ Handle = $handle; Tabs = $tabs }) -Specs $Specs -Browser $Browser
			if ($windowPlan.Status -eq 'NotOpen') { break }
			$fromIndex = $windowPlan.Assignment[$targetIndex]
			if ($fromIndex -lt 0 -or $fromIndex -eq $targetIndex) { continue }

			$low = [Math]::Min($fromIndex, $targetIndex)
			$high = [Math]::Max($fromIndex, $targetIndex)
			if (@($tabs[$low..$high] | Where-Object { $_.InTabGroup }).Count -gt 0) {
				$result.OrderComplete = $false
				$result.Message = "tab order left as is: moving [$($Specs[$targetIndex].Url)] would cross a tab group"
				break
			}

			if (-not (Move-BrowserTab -WindowHandle $handle -FromIndex $fromIndex -ToIndex $targetIndex)) {
				$result.OrderComplete = $false
				$result.Message = "tab order left as is: [$($Specs[$targetIndex].Url)] could not be moved to position $($targetIndex + 1)"
				break
			}
			$result.Moved++
		}

		# 5. Final check, then select the group's first tab. Just after a tab was opened and moved,
		#    a read of the tab strip can come back short for a moment: after opening tabs, read
		#    again until the group is whole or the load time is up, rather than fail on one read.
		$finalWatch = [System.Diagnostics.Stopwatch]::StartNew()
		while ($true) {
			$tabs = @(Get-BrowserTab -WindowHandle $handle -TimeoutMilliseconds $readMilliseconds)
			$finalPlan = Get-BrowserTabRepairPlan -Windows @([PSCustomObject]@{ Handle = $handle; Tabs = $tabs }) -Specs $Specs -Browser $Browser
			$groupWhole = $finalPlan.Status -ne 'NotOpen' -and $finalPlan.Missing.Count -eq 0
			if ($groupWhole -or $result.Opened -eq 0 -or $finalWatch.Elapsed.TotalSeconds -ge $newTabLoadSeconds) { break }
			Start-Sleep -Milliseconds 250
		}
		if (-not $groupWhole) {
			$result.Status = 'Failed'
			$result.Message = "the group's window no longer holds every URL of the group"
			return $result
		}

		$firstTab = if ($finalPlan.Assignment[0] -ge 0) { $tabs[$finalPlan.Assignment[0]] }
		if ($firstTab -and -not $firstTab.IsSelected -and -not (Select-BrowserTab -Tab $firstTab)) {
			Write-LogDebug "  [Repair-BrowserGroupTab] Could not select the group's first tab [$($firstTab.Name)]" -Style Warning
		}

		$result.Status = if ($result.Opened -eq 0 -and $result.Moved -eq 0) { 'Complete' } else { 'Repaired' }
		return $result
	}
	finally {
		if ($returnToDesktop -ge 0) { [void](Switch-VirtualDesktop -Index $returnToDesktop) }
	}
}
