function Sync-BrowserLayoutTab {
	<#
	.SYNOPSIS
		Makes each titled browser layout entry findable by selecting its tab.

	.DESCRIPTION
		A browser window's title shows only its active tab, so a layout entry such as
		`WindowTitle = "*MyRepo*"` finds no window while that tab sits behind another one. For
		every browser in `Browsers` whose `TabAware` is `$true`, this function reads the tabs
		(Get-BrowserTab) of that browser's windows and, for each titled browser entry that no
		window of a browser serving it matches by title yet, selects (Select-BrowserTab) the first
		tab whose name matches the entry's `WindowTitle` (Test-WindowTitleMatch). A window of
		another program with a matching title does not count. Selecting a tab sends no keystroke
		and needs no foreground focus.

		A window whose title already matches some entry of the layout is never changed: it already
		serves that entry. Each window serves at most one entry.

		Set-WorkspaceWindowLayout passes in the browser configuration, runs this after waiting for
		the workspace's windows and again at the start of each in-process retry, and skips its
		Ctrl+1 first-tab step for the windows of the browsers listed in `TabAwareProcessNames`,
		except the windows in `UnreadableHandles`. With no tab-aware browser configured, nothing
		is read and nothing changes.

	.PARAMETER LayoutEntries
		The layout entries being applied (their `ProcessName` and `WindowTitle`; layout tokens are
		resolved here with Resolve-LayoutTokens).

	.PARAMETER ExcludeHandles
		Window handles that are never read or changed (a preserved workspace's windows).

	.PARAMETER Browsers
		The browser definitions (`Universal.Browsers`); a browser takes part when its `TabAware`
		is `$true`.

	.PARAMETER BrowserProcessNames
		Browser name to process name (`BrowserGroupMatching.BrowserProcessNames`); a browser not
		listed uses its name in lower case.

	.PARAMETER TabReadMilliseconds
		How long one tab strip read may retry (`BrowserGroupMatching.TabAware.TabReadMilliseconds`).
		Default 1000.

	.OUTPUTS
		PSCustomObject:
			TabAwareProcessNames - process names of the tab-aware browsers.
			Selected             - number of tabs selected.
			Unmatched            - per entry title no window and no tab matches: WindowTitle,
			                       ProcessNames (the entry's process as written and resolved),
			                       Browsers (the tab-aware browsers searched) and
			                       ServedElsewhere ($true when a matching tab is open, but only
			                       in windows that serve other entries: the entry needs a
			                       window of its own).
			UnreadableHandles    - windows whose tab strip was read and could not be.

	.EXAMPLE
		$sync = Sync-BrowserLayoutTab -LayoutEntries $config.Layout -Browsers (Get-ConfigSetting -Path 'Universal.Browsers' -Default @{})
		$sync.Unmatched | ForEach-Object { "No tab matching [$($_.WindowTitle)]" }
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[AllowEmptyCollection()]
		[array]$LayoutEntries,

		[Parameter()]
		[System.Collections.Generic.HashSet[IntPtr]]$ExcludeHandles,

		[Parameter()]
		[hashtable]$Browsers = @{},

		[Parameter()]
		[hashtable]$BrowserProcessNames = @{},

		[Parameter()]
		[int]$TabReadMilliseconds = 1000
	)

	$result = [PSCustomObject]@{
		TabAwareProcessNames = @()
		Selected             = 0
		Unmatched            = @()
		UnreadableHandles    = @()
	}

	$browsers = if ($Browsers) { $Browsers } else { @{} }
	$processNames = if ($BrowserProcessNames) { $BrowserProcessNames } else { @{} }
	$readMilliseconds = $TabReadMilliseconds

	# Tab-aware browser name -> process name and window title pattern.
	$tabAwareBrowsers = @(foreach ($browserName in @($browsers.Keys)) {
			if ($browsers[$browserName].TabAware -eq $true) {
				[PSCustomObject]@{
					Name         = $browserName
					ProcessName  = if ($processNames.ContainsKey($browserName)) { [string]$processNames[$browserName] } else { $browserName.ToLower() }
					TitlePattern = Get-BrowserTitlePattern -BrowserName $browserName
				}
			}
		})
	if ($tabAwareBrowsers.Count -eq 0) {
		return $result
	}
	$result.TabAwareProcessNames = @($tabAwareBrowsers | ForEach-Object { $_.ProcessName })

	# Titled browser entries, with the tab-aware browsers each one can be served by.
	$browserEntries = @(foreach ($entry in $LayoutEntries) {
			if (-not $entry -or -not $entry.ProcessName -or -not $entry.WindowTitle -or $entry.WindowTitle -eq '$null') { continue }
			$resolvedEntry = Resolve-LayoutTokens -LayoutEntry $entry
			$entryProcess = [string]$resolvedEntry.ProcessName
			$servingBrowsers = @($tabAwareBrowsers | Where-Object {
					$browser = $_
					if ($entryProcess -ieq 'Browser' -or $entryProcess -ieq $browser.ProcessName) { return $true }
					try { return ($browser.ProcessName -match "^(?:$entryProcess)$") } catch { return $false }
				})
			if ($servingBrowsers.Count -gt 0) {
				[PSCustomObject]@{
					WindowTitle  = [string]$resolvedEntry.WindowTitle
					Browsers     = $servingBrowsers
					# The entry's process as written and as resolved, so a caller can tell this entry
					# from another program's entry with the same title.
					ProcessNames = @(@([string]$entry.ProcessName, $entryProcess) | Select-Object -Unique)
				}
			}
		})
	if ($browserEntries.Count -eq 0) {
		return $result
	}
	$entryTitles = @($browserEntries | ForEach-Object { $_.WindowTitle })

	$allWindows = @(Get-WindowHandle -ErrorAction SilentlyContinue | Where-Object {
			-not ($ExcludeHandles -and $ExcludeHandles.Contains($_.Handle))
		})
	$usedHandles = [System.Collections.Generic.HashSet[IntPtr]]::new()
	$tabCache = @{}
	$unmatched = [System.Collections.Generic.List[object]]::new()

	foreach ($entry in $browserEntries) {
		# Only a window of a browser that can serve the entry counts: an editor window titled after
		# the same project does not make the browser entry findable.
		$servingProcesses = @($entry.Browsers | ForEach-Object { $_.ProcessName })
		$titleMatched = @($allWindows | Where-Object {
				$servingProcesses -contains [string]$_.ProcessName -and
				(Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns @($entry.WindowTitle))
			}).Count -gt 0
		if ($titleMatched) {
			continue
		}

		$selected = $false
		foreach ($browser in $entry.Browsers) {
			$candidates = @($allWindows | Where-Object {
					$_.ProcessName -ieq $browser.ProcessName -and
					(-not $browser.TitlePattern -or [string]$_.Title -match $browser.TitlePattern) -and
					-not $usedHandles.Contains($_.Handle) -and
					-not (Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns $entryTitles)
				})

			foreach ($window in $candidates) {
				$cacheKey = [string]$window.Handle
				if (-not $tabCache.ContainsKey($cacheKey)) {
					$tabCache[$cacheKey] = @(Get-BrowserTab -WindowHandle $window.Handle -TimeoutMilliseconds $readMilliseconds)
				}
				$tab = $tabCache[$cacheKey] | Where-Object { Test-WindowTitleMatch -WindowTitle $_.Name -Patterns @($entry.WindowTitle) } | Select-Object -First 1
				if (-not $tab) { continue }

				if ($tab.IsSelected -or (Select-BrowserTab -Tab $tab)) {
					Write-LogDebug "  [Sync-BrowserLayoutTab] Selected tab [$($tab.Name)] for [$($entry.WindowTitle)] in window [$($window.Handle)]" -Style Success
					[void]$usedHandles.Add($window.Handle)
					$result.Selected++
					$selected = $true
					break
				}
			}
			if ($selected) { break }
		}

		if (-not $selected) {
			# The tab may be open in a window that already serves another entry (one window holding
			# both entries' tabs): then the entry needs a window of its own, not a tab. Only read
			# here, when the entry found no tab to select.
			$servedElsewhere = $false
			foreach ($browser in $entry.Browsers) {
				$servingWindows = @($allWindows | Where-Object {
						$_.ProcessName -ieq $browser.ProcessName -and
						(-not $browser.TitlePattern -or [string]$_.Title -match $browser.TitlePattern) -and
						($usedHandles.Contains($_.Handle) -or (Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns $entryTitles))
					})
				foreach ($window in $servingWindows) {
					$cacheKey = [string]$window.Handle
					if (-not $tabCache.ContainsKey($cacheKey)) {
						$tabCache[$cacheKey] = @(Get-BrowserTab -WindowHandle $window.Handle -TimeoutMilliseconds $readMilliseconds)
					}
					if (@($tabCache[$cacheKey] | Where-Object { Test-WindowTitleMatch -WindowTitle $_.Name -Patterns @($entry.WindowTitle) }).Count -gt 0) {
						$servedElsewhere = $true
						break
					}
				}
				if ($servedElsewhere) { break }
			}
			$unmatched.Add([PSCustomObject]@{
					WindowTitle     = $entry.WindowTitle
					ProcessNames    = $entry.ProcessNames
					Browsers        = @($entry.Browsers | ForEach-Object { $_.Name })
					ServedElsewhere = $servedElsewhere
				})
		}
	}

	if ($result.Selected -gt 0 -and (Get-Command Clear-WindowCache -ErrorAction SilentlyContinue)) {
		# Selected tabs changed window titles: later lookups must not see the old ones.
		Clear-WindowCache
	}

	$result.Unmatched = $unmatched.ToArray()
	$result.UnreadableHandles = @(foreach ($cacheKey in $tabCache.Keys) {
			if (@($tabCache[$cacheKey]).Count -eq 0) { [IntPtr][long]$cacheKey }
		})
	return $result
}
