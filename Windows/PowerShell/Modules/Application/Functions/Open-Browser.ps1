function Open-Browser {
	<#
	.SYNOPSIS
		Opens a browser with URL groups from the configuration, or performs a Google search.

	.DESCRIPTION
		The primary browser launcher for the entire system. Reads URL groups from
		`BrowserGroups` in Configuration.psd1 and opens them in the configured browser.

		Idempotency: before opening any group, checks whether the group's URLs are already
		open by matching browser window titles against URL keywords. Already-open groups
		are skipped unless `-Override` is set.

		Tab-aware check: for a browser whose `Universal.Browsers.<Name>.TabAware` is `$true`, a
		group (without `-Instances` or `-Override`) is checked by reading every tab of the
		browser's windows instead (Repair-BrowserGroupTab). A group whose window lacks URLs gets
		them opened in that window, its tabs are put first in config order, and its first tab is
		made active, so a window title always shows the group it holds. A group no window holds
		opens as a new window; one that cannot be completed in place is reported and left as it
		is, never opened again as a duplicate. Each window is read once
		per call. A window whose tab strip cannot be read still counts through the tab its title
		shows; when no window of the browser can be read, the title check is used for the rest
		of the call.

		When `-Search` is provided, performs a Google search directly without showing the
		group menu. When `-NoMenu` is set, opens the browser bare (or opens the specified
		number of browser instances) without group selection.

		The default browser is read from `Configuration.Universal.DefaultBrowser`.
		Browser definitions (exe path, private arg, new-window arg, new-tab arg, tab-aware flag) come from
		`Configuration.Universal.Browsers`.

	.PARAMETER Groups
		One or more group names to open, using dot-notation for nested groups
		(e.g. "Work.Backend"). Omit to show the interactive group selection menu. An invalid
		name is reported and the valid ones still open; with none valid, nothing opens.

	.PARAMETER Private
		Opens the browser in private/incognito mode. Cannot be combined with group opening.

	.PARAMETER NoMenu
		Skips the group selection menu and opens the browser directly (no URLs loaded).

	.PARAMETER Search
		Performs a Google search with the provided query string. Opens directly without menu.

	.PARAMETER Browser
		Browser to use. Defaults to `Configuration.Universal.DefaultBrowser`.
		Valid values correspond to keys in `Configuration.Universal.Browsers` (e.g. "Firefox", "Chrome").

	.PARAMETER Override
		Bypasses idempotency - opens groups even if they appear to already be open.

	.PARAMETER Instances
		Target number of browser windows to have open when used with `-NoMenu`.
		Counts existing windows and opens only the deficit. 0 means open exactly one.

	.PARAMETER ProtectedWindowHandles
		Set by `Open-Workspace` on a plain open that preserves live alongside workspaces. A
		preserved browser window is not available to this open's layout pass, so it is excluded
		from every already-open count (`-Instances` targets and group idempotency) - otherwise
		the layout is starved by exactly the preserved windows. The cold-start/warm gates keep
		seeing it: a protected window genuinely proves the browser is warm.

	.PARAMETER Alongside
		Set by `Open-Workspace` when the workspace is opening alongside existing desktops.
		Changes `-Instances` from "ensure N windows exist" to "open N NEW windows": an
		alongside layout pass positions only the windows that open created (every handle
		captured before it is refused by the window claim set - `New-WindowClaimSet
		-SkipExisting`, handed to `Set-WindowLayouts -Claims`), so
		counting pre-existing windows toward the target starves the layout by exactly the
		number of browser windows that happened to be open already.

	.EXAMPLE
		Open-Browser
		Shows the browser group selection menu.

	.EXAMPLE
		Open-Browser Work Backend
		Opens the Work and Backend browser groups.

	.EXAMPLE
		Open-Browser -Search "powershell splatting"
		Searches Google for "powershell splatting" in the default browser.

	.EXAMPLE
		Open-Browser -NoMenu -Browser "Firefox" -Instances 2
		Ensures 2 Firefox windows are open.

	.EXAMPLE
		Open-Browser -NoMenu -Browser "Chrome" -Instances 33 -Alongside
		Opens 33 NEW Chrome windows regardless of how many are already open.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0, ValueFromRemainingArguments = $true)]
		[string[]]$Groups,

		[switch]$Private,

		[switch]$NoMenu,

		[Parameter()]
		[string]$Search,

		[Parameter()]
		[string]$Browser,

		[Parameter()]
		[switch]$Override,

		[Parameter()]
		[int]$Instances = 0,

		[Parameter()]
		[switch]$Alongside,

		[Parameter()]
		[System.Collections.Generic.HashSet[IntPtr]]$ProtectedWindowHandles
	)

	if (-not $PSBoundParameters.ContainsKey('Browser') -or [string]::IsNullOrWhiteSpace($Browser)) {
		$Browser = Get-ConfigSetting -Path 'Universal.DefaultBrowser'
	}

	if (-not (Confirm-ConfigValue $Browser "No browser specified and Universal.DefaultBrowser is not configured - pass -Browser or set it in Configuration.local.psd1!")) {
		return
	}

	$browsers = Get-ConfigSetting -Path 'Universal.Browsers' -Default @{}
	$browserConfig = $browsers[$Browser]

	if (-not $browserConfig) {
		Write-LogError "Error: Browser [$Browser] not found in configuration! Available browsers => [$($browsers.Keys -join ', ')]"
		return
	}

	$browserPath = $browserConfig.Exe
	$privateArg = $browserConfig.PrivateArg
	$newWindowArg = $browserConfig.NewWindowArg
	$urlGroups = @(Get-ConfigSetting -Path 'BrowserGroups' -Default @())

	Try {
		if ($PSBoundParameters.ContainsKey('Search') -and -not [string]::IsNullOrWhiteSpace($Search)) {
			Write-LogStep "Searching [$Search]$(if ($Private) { " in private mode" })..."
			$encodedSearch = [System.Web.HttpUtility]::UrlEncode($Search)
			$searchUrl = "https://www.google.com/search?q=$encodedSearch"

			if ($Private) {
				Start-Process $browserPath -ArgumentList $privateArg, $searchUrl -NoNewWindow -ErrorAction Stop
			}
			else {
				Start-Process $browserPath -ArgumentList $newWindowArg, $searchUrl -NoNewWindow -ErrorAction Stop
			}

			Write-LogSuccess "$Browser opened with search for [$Search]$(if ($Private) { " in private mode" })!"
			return
		}

		if ($NoMenu) {
			Write-LogStep "Opening $Browser..."

			$browserProcessName = switch ($Browser) {
				"Chrome" { "chrome" }
				"Firefox" { "firefox" }
				"Edge" { "msedge" }
				default { $Browser.ToLower() }
			}

			$browserTitlePattern = Get-BrowserTitlePattern -BrowserName $Browser

			$existingWindows = @()
			if ($Instances -gt 0) {
				$existingWindows = @(Get-WindowHandle -ProcessName $browserProcessName -ErrorAction SilentlyContinue)
				# Keep only windows whose title identifies THIS browser: a process name can be
				# shared (another browser running from a firefox.exe build), and windows without
				# the browser's title suffix are not browser windows to count.
				if ($browserTitlePattern) {
					$existingWindows = @($existingWindows | Where-Object { $_.Title -match $browserTitlePattern })
				}
				Write-LogDebug " [Open-Browser] Found $($existingWindows.Count) existing [$Browser] window(s) before Instances launch$(if ($Alongside) { ' (not counted - alongside opens new windows)' })"
			}

			# -Instances means "have N windows available to the caller", and in alongside mode
			# a pre-existing window is not available: the window claim set is built with
			# SkipExisting on there (New-WindowClaimSet, handed to Set-WindowLayouts -Claims), so
			# every handle captured before the workspace opened is refused by the layout pass. Topping up to N TOTAL then handed the layout only
			# N - existing usable windows and left that many zones permanently unfillable -
			# worse on every rerun, since each run adds to the pre-existing count. Count nothing
			# in that mode and open the full N as new windows.
			#
			# The same starvation applies per-window on a plain protecting open: a preserved
			# alongside workspace's browser window is refused by the layout pass, so counting it
			# toward the target leaves one zone unfillable. Counts only - the cold-start gate
			# below still sees protected windows, which genuinely prove the browser is warm.
			$countableWindows = if ($Alongside) {
				0
			}
			elseif ($ProtectedWindowHandles) {
				@($existingWindows | Where-Object { -not $ProtectedWindowHandles.Contains($_.Handle) }).Count
			}
			else {
				$existingWindows.Count
			}

			$targetInstances = if ($Instances -gt 0) { $Instances } else { 1 }
			$toOpen = [Math]::Max(0, $targetInstances - $countableWindows)

			if ($toOpen -eq 0) {
				Write-LogWarning "[$Browser] already has $($existingWindows.Count)/$targetInstances instance(s) open!"
				return
			}

			for ($inst = 0; $inst -lt $toOpen; $inst++) {
				if ($Private) {
					Start-Process $browserPath -ArgumentList $privateArg -NoNewWindow -ErrorAction Stop
				}
				elseif ($newWindowArg) {
					# A bare launch only opens a window on some browsers: Chrome does,
					# but Brave routes it into the existing session as a TAB ("Opening
					# in existing browser session."), so N launches yielded one window.
					Start-Process $browserPath -ArgumentList $newWindowArg -NoNewWindow -ErrorAction Stop
				}
				else {
					Start-Process $browserPath -NoNewWindow -ErrorAction Stop
				}

				# Cold-start gate: launches fired while the FIRST instance is still
				# bootstrapping are dropped (Chromium's process singleton is not
				# accepting hand-offs yet).
				if ($inst -eq 0 -and $toOpen -gt 1 -and $existingWindows.Count -eq 0) {
					[void](Wait-BrowserWindowReady -ProcessName $browserProcessName -TitlePattern $browserTitlePattern)
				}
			}

			Write-LogSuccess "$Browser opened$(if ($Private) { " in private mode" })! ($toOpen instance(s) launched)"
			return
		}

		$validGroups = $Groups | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

		$resolveParams = @{
			GroupsConfig             = $urlGroups
			MenuTitle                = "[Available $Browser groups]"
			PromptMessage            = "Enter group(s) by number or name, or press Enter to open default $Browser"
			AllowEmptyPromptResponse = $true
			AllowMultipleSelections  = $true
		}

		if ($PSBoundParameters.ContainsKey('Groups') -and $validGroups.Count -gt 0) {
			$resolveParams['InputObject'] = $validGroups
		}

		$resolvedGroups = Resolve-Selection @resolveParams

		if (-not $resolvedGroups) {
			# Groups were named and none resolved: Resolve-Selection has reported them, so
			# nothing opens. Only an empty answer at the menu means a bare browser.
			if ($resolveParams.ContainsKey('InputObject')) {
				return
			}

			Write-LogStep "Opening $Browser..."
			if ($Private) {
				Start-Process $browserPath -ArgumentList $privateArg -NoNewWindow -ErrorAction Stop
			}
			else {
				Start-Process $browserPath -NoNewWindow -ErrorAction Stop
			}
		}
		else {
			if ($Private) {
				Write-LogWarning "Groups cannot be opened in private mode. Continuing with normal mode..."
				$Private = $false
			}

			Write-LogStep "Opening $Browser group(s)..."

			$tabAware = ($browserConfig.TabAware -eq $true)
			$tabStripUnreadable = $false
			# Tabs read per window, shared by the group checks of this call (Repair-BrowserGroupTab).
			$browserTabCache = @{}

			# Cache browser windows once for all duplicate checks (avoids re-enumerating per group)
			$cachedWindows = $null
			$browserWarm = $true
			$groupTitlePattern = $null
			if (-not $Override -or $Instances -gt 0) {
				$browserProcessName = switch ($Browser) {
					"Chrome" { "chrome" }
					"Firefox" { "firefox" }
					"Edge" { "msedge" }
					default { $Browser.ToLower() }
				}
				$cachedWindows = @(Get-WindowHandle -ProcessName $browserProcessName -ErrorAction SilentlyContinue)
				Write-LogDebug " [Open-Browser] Cached $($cachedWindows.Count) [$browserProcessName] window(s) for $($resolvedGroups.Count) group check(s)"

				# Cold-start detection for the Instances burst below. Filtered by title
				# so only this browser's own windows count (see the -NoMenu branch above).
				# Deliberately computed from the UNFILTERED enumeration: a preserved window
				# still proves the browser process is warm and accepting new-window hand-offs.
				$groupTitlePattern = Get-BrowserTitlePattern -BrowserName $Browser
				$browserWarm = @($cachedWindows | Where-Object {
						-not $groupTitlePattern -or $_.Title -match $groupTitlePattern
					}).Count -gt 0

				# The group checks, by contrast, must not see a preserved workspace's windows:
				# its window showing this group's URLs would read as "already open" and starve
				# the plain open's layout of the window it was going to create.
				if ($ProtectedWindowHandles) {
					$cachedWindows = @($cachedWindows | Where-Object { -not $ProtectedWindowHandles.Contains($_.Handle) })
				}
			}

			foreach ($selection in $resolvedGroups) {
				$pathNames = $selection.PathNames
				$isParent = $selection.IsParent

				$groupItem = $urlGroups | Where-Object { $_.Keys -contains $pathNames[0] }
				$currentValue = $groupItem[$pathNames[0]]

				$navigateToIndex = if ($isParent) { $pathNames.Count } else { $pathNames.Count - 1 }

				for ($i = 1; $i -lt $navigateToIndex; $i++) {
					$nextName = $pathNames[$i]
					if ($currentValue -is [Array]) {
						$found = $false
						foreach ($item in $currentValue) {
							if ($item -is [hashtable]) {
								if ($item.ContainsKey($nextName)) {
									$currentValue = $item[$nextName]
									$found = $true
									break
								}
								elseif ($item.ContainsKey('Name') -and $item.Name -eq $nextName) {
									$currentValue = $item
									$found = $true
									break
								}
							}
						}
						if (-not $found) {
							Write-LogError "Error: Could not find path component '$nextName'"
							continue
						}
					}
				}

				$urlsToOpen = @()
				$openedSubgroups = @()
				$displayName = $pathNames -join " - "

				if ($isParent) {
					$result = Collect-BrowserUrls -Value $currentValue
					$urlsToOpen = $result.Urls
					$openedSubgroups = $result.Subgroups
				}
				else {
					if ($currentValue -is [Array] -and $currentValue.Count -gt 0 -and $currentValue[0] -is [string]) {
						$urlsToOpen = $currentValue
					}
					else {
						$leafName = $pathNames[-1]
						if ($currentValue -is [Array]) {
							$leafItem = $currentValue | Where-Object {
								($_ -is [hashtable] -and ($_.Name -eq $leafName -or $_.ContainsKey($leafName))) -or $_ -eq $leafName
							} | Select-Object -First 1

							if ($leafItem) {
								if ($leafItem -is [hashtable] -and $leafItem.ContainsKey('Url')) {
									$urlsToOpen = @($leafItem.Url)
								}
								elseif ($leafItem -is [hashtable] -and $leafItem.ContainsKey($leafName)) {
									$urlsToOpen = $leafItem[$leafName]
								}
								elseif ($leafItem -is [string]) {
									$urlsToOpen = @($leafItem)
								}
							}
						}
					}
				}

				if ($urlsToOpen.Count -eq 0) {
					Write-LogWarning "Warning: No URLs found for selection '$displayName'"
					continue
				}

				# One object per URL, in group order, for the tab-aware check.
				$urlSpecs = @($urlsToOpen | ForEach-Object { [PSCustomObject]@{ Url = [string]$_ } })

				# Instances mode: open exactly N windows, accounting for already-open ones
				if ($Instances -gt 0) {
					$countParams = @{
						Urls             = $urlsToOpen
						Browser          = $Browser
						GroupDisplayName = $displayName
						ReturnCount      = $true
					}
					if ($cachedWindows) { $countParams['CachedBrowserWindows'] = $cachedWindows }

					# A cache the protection filter EMPTIED is an answer ("no countable
					# windows"), not a missing one - Test-BrowserGroupAlreadyOpen re-enumerates
					# when handed nothing, which would count the very protected windows the
					# filter above just removed. Without protection an empty cache keeps
					# today's behavior (the check enumerates for itself).
					$existingCount = if ($ProtectedWindowHandles -and $null -ne $cachedWindows -and @($cachedWindows).Count -eq 0) {
						0
					}
					else {
						Test-BrowserGroupAlreadyOpen @countParams
					}
					# Same alongside rule as the -NoMenu branch above: windows that existed
					# before the workspace opened are excluded from an alongside layout, so
					# they must not count toward the target.
					$countableExisting = if ($Alongside) { 0 } else { $existingCount }
					$windowsToOpen = [Math]::Max(0, $Instances - $countableExisting)

					if ($windowsToOpen -eq 0) {
						Write-LogWarning "[$displayName] already has $existingCount/$Instances instance(s) open!"
						continue
					}

					Write-LogDebug " [Open-Browser] Opening $windowsToOpen of $Instances instance(s) for [$displayName] ($existingCount already open$(if ($Alongside) { ', not counted - alongside' }))"

					for ($inst = 0; $inst -lt $windowsToOpen; $inst++) {
						if ($urlsToOpen.Count -eq 1) {
							if (-not $newWindowArg) {
								Start-Process $browserPath -ArgumentList $urlsToOpen[0] -NoNewWindow -ErrorAction Stop
							}
							else {
								Start-Process $browserPath -ArgumentList $newWindowArg, $urlsToOpen[0] -NoNewWindow -ErrorAction Stop
							}
						}
						else {
							$urlString = $urlsToOpen -join " "
							if (-not $newWindowArg -or $Browser -eq "Firefox") {
								Start-Process $browserPath -ArgumentList $urlString -NoNewWindow -ErrorAction Stop
							}
							else {
								Start-Process $browserPath -ArgumentList $newWindowArg, $urlString -NoNewWindow -ErrorAction Stop
							}
						}

						# Cold-start gate: launches fired while the FIRST instance is still
						# bootstrapping are dropped (Chromium's process singleton is not
						# accepting hand-offs yet).
						if (-not $browserWarm) {
							[void](Wait-BrowserWindowReady -ProcessName $browserProcessName -TitlePattern $groupTitlePattern)
							$browserWarm = $true
						}
					}

					Write-LogStep " Opened $windowsToOpen instance(s) of [$displayName]!$(if ($countableExisting -gt 0) { " ($countableExisting already existed)" })"
					continue
				}

				# Tab-aware check (Universal.Browsers.<Name>.TabAware): reads every tab instead of
				# window titles, repairs a partial or misordered group in place, and leaves the
				# group's first tab active. Off (the default), the title check below runs as before.
				$useTitleCheck = $true
				if (-not $Override -and $tabAware -and -not $tabStripUnreadable) {
					$repairParams = @{
						Browser  = $Browser
						Specs    = $urlSpecs
						TabCache = $browserTabCache
					}
					if ($ProtectedWindowHandles) { $repairParams['ExcludeHandles'] = $ProtectedWindowHandles }
					$repair = Repair-BrowserGroupTab @repairParams

					if ($repair.Status -eq 'Complete' -or $repair.Status -eq 'Repaired') {
						$repairNote = @()
						if ($repair.Opened -gt 0) { $repairNote += "opened $($repair.Opened) missing tab(s)" }
						if ($repair.Moved -gt 0) { $repairNote += "reordered $($repair.Moved) tab(s)" }
						Write-LogWarning "[$displayName] is already opened!$(if ($repairNote.Count -gt 0) { " ($($repairNote -join ', '))" })"
						if ($repair.Message) {
							Write-LogWarning "[$displayName] $($repair.Message)"
						}
						continue
					}

					if ($repair.Status -eq 'Unreadable') {
						Write-LogWarning "[$Browser] tab strip could not be read - using window titles for the rest of this open"
						$tabStripUnreadable = $true
					}
					elseif ($repair.Status -eq 'Failed') {
						# A window holding the group was found: a new window of the whole group would
						# only duplicate it, so the group is left as the repair left it.
						Write-LogWarning "[$displayName] is already opened, but could not be completed in place ($($repair.Message)) - not opened again"
						continue
					}
					else {
						# NotOpen: no window holds the group; open it as a new window.
						$useTitleCheck = $false
					}
				}

				if (-not $Override -and $useTitleCheck) {
					$testParams = @{
						Urls             = $urlsToOpen
						Browser          = $Browser
						GroupDisplayName = $displayName
					}
					if ($cachedWindows) { $testParams['CachedBrowserWindows'] = $cachedWindows }

					# Same protection-emptied-cache short-circuit as the Instances count above.
					$alreadyOpen = if ($ProtectedWindowHandles -and $null -ne $cachedWindows -and @($cachedWindows).Count -eq 0) {
						$false
					}
					else {
						Test-BrowserGroupAlreadyOpen @testParams
					}

					if ($alreadyOpen) {
						continue
					}
				}

				# Tab-aware: the next group may open a missing tab in its own window, and the browser
				# puts a new tab into its newest window. Waiting for this launch's window keeps that
				# tab from landing here.
				$settleLaunch = (-not $Override -and $tabAware -and -not $tabStripUnreadable)
				$handlesBeforeLaunch = if ($settleLaunch) {
					[IntPtr[]]@(Get-WindowHandle -ProcessName $browserProcessName -ErrorAction SilentlyContinue | ForEach-Object { $_.Handle })
				}

				if ($urlsToOpen.Count -eq 1) {
					if (-not $newWindowArg) {
						Start-Process $browserPath -ArgumentList $urlsToOpen[0] -NoNewWindow -ErrorAction Stop
					}
					else {
						Start-Process $browserPath -ArgumentList $newWindowArg, $urlsToOpen[0] -NoNewWindow -ErrorAction Stop
					}
				}
				else {
					$urlString = $urlsToOpen -join " "
					if (-not $newWindowArg -or $Browser -eq "Firefox") {
						Start-Process $browserPath -ArgumentList $urlString -NoNewWindow -ErrorAction Stop
					}
					else {
						Start-Process $browserPath -ArgumentList $newWindowArg, $urlString -NoNewWindow -ErrorAction Stop
					}
				}

				if ($settleLaunch) {
					$settleSeconds = Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware.NewTabLoadSeconds' -Default 10
					[void](Wait-BrowserWindowReady -ProcessName $browserProcessName -TitlePattern $groupTitlePattern -ExcludeHandles $handlesBeforeLaunch -TimeoutSeconds $settleSeconds)
				}

				Write-LogStep " Opened [$displayName]!"

				Write-LogList -Items $openedSubgroups
			}
		}

		Write-LogSuccess "$Browser opened$(if ($Private) { " in private mode" })!"
	}
	Catch {
		Write-LogError "Error: $($_.Exception.Message)" -BlankLineAfter
	}
}
