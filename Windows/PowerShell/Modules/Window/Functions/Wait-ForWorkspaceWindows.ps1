# TODO: Ensure that if some windows are already opened when w is re-ran, cycle only through new ones with FocusWindows
# Also, for every browser, cycle tabs as well since if Email browser group truly is opened, but tab two is focused, then matching of window won't work as expected
function Wait-ForWorkspaceWindows {
	<#
	.SYNOPSIS
		Waits for all expected windows from a workspace layout to be ready.

	.DESCRIPTION
		Polls for windows defined in a layout configuration until all are detected
		or a timeout is reached. Supports searching by ProcessName, WindowTitle, or both.
		When both are specified, uses OR logic for redundant window detection.

		Supports duplicate layout entries where the same (ProcessName, WindowTitle) pair
		appears multiple times (e.g., two identical browser windows in different zones).
		Each duplicate entry independently tracks and claims a distinct window handle,
		preserving handle affinity across poll iterations to prevent stability resets
		from handle swapping.

		When several entries share one non-browser process under different titles (two VS Code
		folders, or a titled VS Code entry next to an untitled catch-all - see
		Get-LayoutProcessSiblings), the wait honours their titles: a titled entry only counts a
		window whose title matches its own pattern, the catch-all only counts a window no titled
		sibling's title matches, and each of them claims a distinct window the way duplicates do.
		Browser entries keep counting any window of their process (their titles resolve while the
		page loads; the generic-title check and the layout pass sort them out), but a titled
		browser entry picks among them by what they show: a window carrying its title, then the
		window it already tracks, then any window past its generic title, and a generic-titled one
		only when nothing else is open.

		Any other titled entry waits for its title for a while: an application's splash screen is
		a window of its process too, and it can hold still long enough to pass for the real one.
		A window carrying the entry's title is taken first, and one without it counts only after
		TitleGraceSeconds.

	.PARAMETER LayoutConfig
		The layout configuration array containing window definitions with ProcessName
		and/or WindowTitle properties. When both are provided for a window, a window of
		that process matches by process OR title (a still-loading browser window counts
		before its title has resolved, any other window only after TitleGraceSeconds), but
		never a window of another process, whatever its title says.

	.PARAMETER TimeoutSeconds
		Maximum number of seconds to wait for all windows. Default is 15 seconds.

	.PARAMETER PollIntervalSeconds
		Time to wait between polling attempts. Default is 0.1 seconds.

	.PARAMETER FocusWindows
		When enabled, focuses found browser windows that are not yet stable to speed up
		loading - each window once, again only after it changes (handle, title or size). Browsers
		load their tabs faster when focused. Default is enabled.

	.PARAMETER FocusDelayMs
		Milliseconds to focus each window before moving to the next.
		Default is 5ms. Increase if windows need more focus time to load.

	.PARAMETER MinimumStableDurationSeconds
		Number of seconds a window must remain stable (consistent title and dimensions)
		before being considered fully loaded. Default is 1 second. Increase for apps
		that take longer to initialize after the window appears.

	.PARAMETER CollectiveStabilitySeconds
		Extra settle time AFTER every window is individually stable. Individual tracking
		already resets on any change, so this phase adds almost pure waiting; the default
		of 0 skips it. Set above 0 to restore the previous double-settle behavior.

	.PARAMETER ProcessAbsentGraceSeconds
		Abandons an entry when no window has ever matched it AND no live process matches
		its process pattern after this many seconds, so a dead or mistyped app does not
		burn the whole TimeoutSeconds. Abandoned entries are reported in the result's
		Abandoned list and make Success $false. Default is 10; 0 disables the fail-fast.

	.PARAMETER TitleGraceSeconds
		How long a titled entry waits for a window carrying its title before a window of its
		process counts whatever its title says, measured from the first window the entry had.
		It keeps a splash screen from passing for the application's window. It never runs past
		half of TimeoutSeconds, so a window whose title never matches cannot turn into a
		timeout. Browser entries, untitled entries and windows that existed before the open are
		not held back. Default is 15; 0 counts such a window right away.

	.PARAMETER RequireStableDimensions
		When enabled, requires window dimensions to remain stable (not resizing)
		during the MinimumStableDurationSeconds period. Default is enabled.

	.PARAMETER OnWindowStable
		Optional scriptblock fired once per layout entry as each window first becomes
		individually stable, receiving the layout entry and the window so callers can
		relocate it early. A titled entry fires only on a window whose title matches its
		pattern, the same rule as -OnDesktopReady: found-by-process still counts for the
		wait, but never moves another group's window early. A titled entry whose window
		never takes its title gets no callback and is left to the layout pass after the wait.

	.PARAMETER OnDesktopReady
		Optional scriptblock fired once per virtual desktop (the entries' DesktopNumber,
		default 1) as soon as every entry on that desktop is individually stable or abandoned
		while at least one other entry is still pending. It receives the desktop number, an
		array of @{ LayoutEntry; Window } for the desktop's stable entries, and the handles of
		EVERY window that is stable in that poll (any entry, any desktop), so the caller can
		position and snap that desktop while the remaining windows are still loading and
		restrict its claims to windows that have finished loading. A titled entry counts
		towards its desktop's readiness only on a window whose title matches its pattern;
		found-by-process alone keeps the wait going but does not hand the desktop over. The
		per-entry window is the wait's own match - the caller must not treat it as the
		entry's identity.
		Entries handed over this way count as ready for the rest of the wait, whatever their
		windows do afterwards (the caller is moving them on purpose). It never fires for the
		desktops that complete in the same poll as the wait itself - the caller's ordinary
		tail handles those. The result's ReadyDesktops lists the desktops it fired for. A fourth
		argument carries the layout entries abandoned so far, so the caller's layout pass can
		skip its not-found retry ladder for them.

	.PARAMETER Claims
		The window claim set of this open (New-WindowClaimSet), or $null. The wait derives two
		sets from it:
		- WaitPreExisting(): windows that existed before the workspace was opened (a plain
		  open's pre-open capture). Such a window has nothing to stabilize and counts as stable
		  the first time an entry matches it, instead of being observed unchanged for
		  MinimumStableDurationSeconds first.
		- WaitExcluded(): handles that never match an entry (an alongside open's pre-existing
		  windows, a plain open's protected windows - the layout pass may not use them either).
		  An entry whose only matches are excluded is abandoned after ProcessAbsentGraceSeconds
		  like an entry whose process never appeared, so a starved entry costs the grace period,
		  not the timeout.

	.PARAMETER Clock
		The wait clock (New-WaitClock) every time read and sleep of the wait goes through - the
		poll interval, the focus dwell and every stability, grace and timeout measurement.
		Defaults to a real one when omitted or $null; tests hand in a fake so the whole wait,
		callbacks included, runs on virtual time.

	.EXAMPLE
		$config = Import-PowerShellDataFile -Path "layout.psd1"
		Wait-ForWorkspaceWindows -LayoutConfig $config.Layout

	.EXAMPLE
		Wait-ForWorkspaceWindows -LayoutConfig $layout -TimeoutSeconds 30 -PollIntervalSeconds 0.5

	.EXAMPLE
		Wait-ForWorkspaceWindows -LayoutConfig $layout -FocusWindows -FocusDelayMs 300

	.EXAMPLE
		Wait-ForWorkspaceWindows -LayoutConfig $layout -MinimumStableDurationSeconds 3 -RequireStableDimensions
	#>
	[CmdletBinding()]
	param (
		[Parameter(Mandatory = $true)]
		[array]$LayoutConfig,

		[Parameter()]
		[int]$TimeoutSeconds = 15,

		[Parameter()]
		[double]$PollIntervalSeconds = 0.1,

		[Parameter()]
		[switch]$FocusWindows = $true,

		[Parameter()]
		[int]$FocusDelayMs = 5,

		[Parameter()]
		[double]$MinimumStableDurationSeconds = 1,

		# Extra collective settle time AFTER every window is individually stable. Individual
		# tracking already resets on any change, so this phase added almost pure waiting -
		# default 0 removes a guaranteed +1s from every workspace open. Set >0 to restore the
		# previous double-settle behavior.
		[Parameter()]
		[double]$CollectiveStabilitySeconds = 0,

		# Abandon an entry when no window has EVER matched it and no live process matches its
		# process pattern after this many seconds - a dead or mistyped app otherwise burns the
		# whole TimeoutSeconds. 0 disables the fail-fast.
		[Parameter()]
		[int]$ProcessAbsentGraceSeconds = 10,

		# How long a titled non-browser entry holds out for its title before any window of its
		# process counts. DBeaver took almost 9 s to replace its splash screen; 0 disables the hold.
		[Parameter()]
		[double]$TitleGraceSeconds = 15,

		[Parameter()]
		[switch]$RequireStableDimensions = $true,

		[Parameter()]
		[scriptblock]$OnWindowStable,

		[Parameter()]
		[scriptblock]$OnDesktopReady,

		[Parameter()]
		[AllowNull()]
		[pscustomobject]$Claims,

		# The wait clock (New-WaitClock) every time read and sleep in here goes through; tests
		# hand in a fake so the poll loop runs on virtual time.
		[Parameter()]
		[AllowNull()]
		[object]$Clock
	)

	if ($null -eq $Clock) { $Clock = New-WaitClock }

	# Use consolidated native types from WindowNative.cs (loaded in Window.psm1)
	# WindowModule.Native provides: SetForegroundWindow(), etc.

	# What the claim set tells the wait: which windows count as stable on sight and which it
	# must never match. No claim set means neither.
	# Plain assignments: `$x = if (...) { $hashSet }` runs the set through a pipeline and
	# enumerates it, so a one-window set would arrive as a bare IntPtr and an empty one as $null.
	$preExistingWindowHandles = [System.Collections.Generic.HashSet[IntPtr]]::new()
	$excludeWindowHandles = [System.Collections.Generic.HashSet[IntPtr]]::new()
	if ($Claims) {
		$preExistingWindowHandles = $Claims.WaitPreExisting()
		$excludeWindowHandles = $Claims.WaitExcluded()
	}

	# Extract expected windows from layout configuration.
	# Each layout entry gets its own expected-window record (including duplicates).
	# When the same (ProcessName, WindowTitle) appears multiple times, an Index suffix
	# is added so that stability tracking and handle claiming work per-entry.
	$expectedWindows = [System.Collections.Generic.List[hashtable]]::new()
	$layoutKeyCounter = @{}
	foreach ($windowDef in $LayoutConfig) {
		# Expand layout-file tokens (e.g. "Browser") to regex patterns so Get-WindowHandle
		# can actually match live processes. Raw values are kept for the user-facing
		# Description and for the browser-token detection below.
		$resolvedDef = Resolve-LayoutTokens -LayoutEntry $windowDef

		# Normalize WindowTitle (treat "$null" string as actual null)
		$normalizedWindowTitle = if ($windowDef.WindowTitle -and $windowDef.WindowTitle -ne '$null') {
			$windowDef.WindowTitle
		}
		else {
			$null
		}
		$resolvedWindowTitle = if ($resolvedDef.WindowTitle -and $resolvedDef.WindowTitle -ne '$null') {
			$resolvedDef.WindowTitle
		}
		else {
			$null
		}

		$baseKey = "$($windowDef.ProcessName)|$normalizedWindowTitle"
		if ($layoutKeyCounter.ContainsKey($baseKey)) {
			$layoutKeyCounter[$baseKey]++
		}
		else {
			$layoutKeyCounter[$baseKey] = 1
		}
		$entryIndex = $layoutKeyCounter[$baseKey]

		# A process name may hold regex metacharacters ("notepad++"): a pattern that is not valid
		# regex is an exact name, as Get-WindowHandle treats it. Decided once per entry.
		$searchProcessIsRegex = [string]$resolvedDef.ProcessName -match '[\.\[\]\(\)\{\}\+\^\$\|\\*\?]'
		if ($searchProcessIsRegex) {
			try { $null = [regex]::new([string]$resolvedDef.ProcessName) } catch { $searchProcessIsRegex = $false }
		}

		$windowInfo = @{
			ProcessName       = $windowDef.ProcessName
			WindowTitle       = $normalizedWindowTitle
			SearchProcessName = $resolvedDef.ProcessName
			SearchProcessIsRegex = $searchProcessIsRegex
			SearchWindowTitle = $resolvedWindowTitle
			BaseKey           = $baseKey
			EntryIndex        = $entryIndex
			LayoutEntry       = $windowDef
			Description       = if ($normalizedWindowTitle) {
				"$($windowDef.ProcessName) - $normalizedWindowTitle"
			}
			else {
				$windowDef.ProcessName
			}
		}
		$expectedWindows.Add($windowInfo)
	}

	# Mark which keys are actually duplicates (appear more than once)
	$duplicateBaseKeys = New-Object 'System.Collections.Generic.HashSet[string]'
	foreach ($k in $layoutKeyCounter.GetEnumerator()) {
		if ($k.Value -gt 1) {
			[void]$duplicateBaseKeys.Add($k.Key)
		}
	}
	foreach ($ew in $expectedWindows) {
		$ew.IsDuplicateKey = $duplicateBaseKeys.Contains($ew.BaseKey)
		# For duplicate entries, append index to Description for clarity
		if ($ew.IsDuplicateKey) {
			$ew.Description = "$($ew.Description) (#$($ew.EntryIndex))"
		}
	}

	# Entries sharing one non-browser process under different titles: a titled entry waits for a
	# window carrying ITS title (TitleStrict), an untitled catch-all for a window none of its
	# titled siblings matches (ExcludeTitles), and every one of them claims a distinct window
	# (ClaimsWindow), exactly like duplicates.
	$waitSiblings = Get-LayoutProcessSiblings -LayoutConfig @($expectedWindows | ForEach-Object { @{ ProcessName = $_.SearchProcessName; WindowTitle = $_.SearchWindowTitle } })
	for ($siblingIndex = 0; $siblingIndex -lt $expectedWindows.Count; $siblingIndex++) {
		$ew = $expectedWindows[$siblingIndex]
		$relation = @($waitSiblings)[$siblingIndex]
		$sharedClaim = [bool]($relation -and $relation.Shared -and -not $relation.BrowserLike)
		$ew.TitleStrict = $sharedClaim -and $relation.Titled
		# Assigned explicitly: an if-expression yielding @() stores $null, and @($null).Count is 1.
		$ew.ExcludeTitles = [string[]]@()
		if ($sharedClaim -and $relation.CatchAll) { $ew.ExcludeTitles = [string[]]@($relation.SiblingTitles | Where-Object { $_ }) }
		$ew.ClaimsWindow = $ew.IsDuplicateKey -or $sharedClaim
		# A lone titled entry prefers its own title and holds out for it (TitleGraceSeconds).
		# Browsers keep their own title handling, and TitleStrict entries never settle for less.
		$ew.PrefersTitle = [bool]($TitleGraceSeconds -gt 0 -and $ew.SearchWindowTitle -and $relation -and -not $relation.BrowserLike -and -not $ew.TitleStrict)
	}

	if ($expectedWindows.Count -eq 0) {
		Write-LogDebug " No windows defined in layout configuration - skipping wait" -Style Warning
		return @{
			Success          = $true
			WindowStates     = @{}
			Abandoned        = @()
			AbandonedEntries = @()
			ReadyDesktops    = @()
		}
	}

	if (Test-LogVerbose) {
		Write-LogDebug "Waiting for $($expectedWindows.Count) window(s) to be ready ..." -Style Step
		if ($FocusWindows) {
			Write-LogDebug "Window focusing ENABLED => cycling through windows every ${FocusDelayMs}ms to speed up loading!" -Style Warning
		}
		Write-LogDebug "Timeout => $TimeoutSeconds seconds | Poll interval => $PollIntervalSeconds second(s)"
		Write-LogDebug "Stability requirements => ${MinimumStableDurationSeconds}s stable duration | Stable dimensions => $RequireStableDimensions"
	}

	# Generic browser titles that indicate the window isn't fully loaded
	$genericBrowserTitles = @(
		"Mozilla Firefox",
		"New Tab",
		"Google Chrome",
		"Microsoft Edge",
		"Chromium",
		"DBeaver"
	)

	# A window no larger than this is not initialized yet
	$minWidth = 50
	$minHeight = 50

	# Track window titles for stability checking
	$windowTitleHistory = @{}

	# Reverse lookup: handle -> key for O(1) access in focus loop
	$handleToKey = @{}

	# Track which windows have already been focused (to avoid repeated focus-stealing)
	# A window is focused once when first detected, and re-focused only if its handle/title changes
	$focusedWindows = New-Object 'System.Collections.Generic.HashSet[IntPtr]'

	# Browser process names - only these benefit from focus-to-load acceleration
	$browserProcessNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	@("firefox", "chrome", "msedge", "brave", "chromium", "Browser") | ForEach-Object { [void]$browserProcessNames.Add($_) }

	# Track collective stability - all windows must be stable together
	$collectiveStabilityStartTime = $null

	# Track which entries have already fired the OnWindowStable callback to ensure once-per-entry invocation
	$callbackTriggered = New-Object 'System.Collections.Generic.HashSet[string]'

	# Per-desktop readiness for -OnDesktopReady: which entries each desktop owns (the layout
	# entry's DesktopNumber, default 1), which desktops already fired, and which entries were
	# handed over that way - those count as ready for the rest of the wait, whatever their
	# windows do next, because the caller is positioning and snapping them on purpose.
	$entriesByDesktop = @{}
	foreach ($ew in $expectedWindows) {
		$entryDesktop = if ($null -ne $ew.LayoutEntry.DesktopNumber) { [int]$ew.LayoutEntry.DesktopNumber } else { 1 }
		$ew.DesktopNumber = $entryDesktop
		if (-not $entriesByDesktop.ContainsKey($entryDesktop)) {
			$entriesByDesktop[$entryDesktop] = [System.Collections.Generic.List[hashtable]]::new()
		}
		$entriesByDesktop[$entryDesktop].Add($ew)
	}
	$readyDesktopsFired = New-Object 'System.Collections.Generic.HashSet[int]'
	$completedEntries = New-Object 'System.Collections.Generic.HashSet[string]'

	# Fail-fast bookkeeping: entries abandoned because their process never appeared, and
	# entries that have matched a window at least once (never abandoned).
	$abandonedEntries = New-Object 'System.Collections.Generic.HashSet[string]'
	$entryEverMatched = New-Object 'System.Collections.Generic.HashSet[string]'
	$lastProcessAbsenceCheck = [datetime]::MinValue
	# Entries whose every match so far was an excluded window (another workspace's): abandoned
	# after the grace period like an entry whose process never appeared.
	$entryOnlyExcludedMatches = New-Object 'System.Collections.Generic.HashSet[string]'
	# The abandoned entries as layout entries, for the result and the desktop callback.
	$abandonedLayoutEntries = {
		@($expectedWindows | Where-Object { $abandonedEntries.Contains($_.Description) } | ForEach-Object { $_.LayoutEntry })
	}

	$startTime = $Clock.Now()

	# One line per entry at the end of the wait, at the normal debug level, so the session log
	# says which window the wait was waiting for without a Verbose rerun: found at +Xs (first
	# sighting), stable at +Ys (the start of the stretch that held), the slowest marked. This is
	# what decides whether a slow open is a code problem or an application taking its time.
	$writeWaitSummary = {
		param([string]$Outcome)
		$rows = @()
		foreach ($entry in $expectedWindows) {
			$key = if ($entry.IsDuplicateKey) { "$($entry.ProcessName)_$($entry.WindowTitle)_#$($entry.EntryIndex)" } else { "$($entry.ProcessName)_$($entry.WindowTitle)" }
			$state = if ($windowTitleHistory.ContainsKey($key)) { $windowTitleHistory[$key] } else { $null }
			$rows += [PSCustomObject]@{
				Key      = $entry.Description
				FoundAt  = if ($state -and $null -ne $state.FirstSeen) { [math]::Round(($state.FirstSeen - $startTime).TotalSeconds, 1) } else { $null }
				StableAt = if ($state -and $null -ne $state.StableAt) { [math]::Round(($state.StableAt - $startTime).TotalSeconds, 1) } else { $null }
				Title    = if ($state) { $state.Title } else { $null }
				Generic  = [bool]($state -and $state.GenericTitle -and $null -eq $state.StableAt)
			}
		}
		if ($rows.Count -eq 0) { return }
		$slowest = $rows | Where-Object { $null -ne $_.StableAt } | Sort-Object StableAt -Descending | Select-Object -First 1
		Write-LogDebug "Wait summary ($Outcome after $([math]::Round(($Clock.Now() - $startTime).TotalSeconds, 1))s):"
		foreach ($row in ($rows | Sort-Object { if ($null -eq $_.StableAt) { [double]::MaxValue } else { $_.StableAt } }, { if ($null -eq $_.FoundAt) { [double]::MaxValue } else { $_.FoundAt } })) {
			$foundLabel = if ($null -ne $row.FoundAt) { "found at +$($row.FoundAt)s" } else { "never found" }
			$stableLabel = if ($null -ne $row.StableAt) { "stable at +$($row.StableAt)s" } elseif ($row.Generic) { "title never left its generic form" } elseif ($null -ne $row.FoundAt) { "never stable" } else { "" }
			$titleLabel = if ($row.Title) { " [$($row.Title)]" } else { "" }
			$marker = if ($slowest -and $row.Key -eq $slowest.Key) { "  <= slowest" } else { "" }
			Write-LogDebug "  [$($row.Key)] $foundLabel$(if ($stableLabel) { ", $stableLabel" })$titleLabel$marker"
		}
	}
	$allWindowsFound = $false
	$iteration = 0

	# Keep the Windows Terminal on top during the wait phase so browser focus calls
	# don't visually push it behind other windows (prevents screen flickering).
	# Find by process name ("WindowsTerminal") rather than GetForegroundWindow(),
	# because by this point browsers/apps have already been opened and stolen focus.
	$terminalHandle = [IntPtr]::Zero
	$terminalSetTopmost = $false
	$terminalWindow = Get-WindowsTerminalWindow | Select-Object -First 1
	if ($terminalWindow) {
		$terminalHandle = $terminalWindow.Handle
		$terminalSetTopmost = [WindowModule.Native]::SetWindowTopmost($terminalHandle, $true)
		if (Test-LogVerbose) {
			if ($terminalSetTopmost) {
				Write-LogDebug "Terminal window set to topmost during wait phase (Handle => $terminalHandle)"
			}
			else {
				Write-LogDebug "Failed to set terminal window as topmost" -Style Warning
			}
		}
	}
	elseif (Test-LogVerbose) {
		Write-LogDebug "Could not find WindowsTerminal process - topmost not applied" -Style Warning
	}

	try {

		while (-not $allWindowsFound) {
			$iteration++
			$elapsedSeconds = [math]::Round((($Clock.Now()) - $startTime).TotalSeconds, 1)

			$progressColor = "Green"
			if ($elapsedSeconds -ge 10 -and $elapsedSeconds -lt 20) {
				$progressColor = "Yellow"
			}
			elseif ($elapsedSeconds -ge 20 -and $elapsedSeconds -lt 30) {
				$progressColor = "DarkYellow"
			}
			elseif ($elapsedSeconds -ge 30) {
				$progressColor = "Red"
			}

			# Check if timeout reached
			if ($elapsedSeconds -ge $TimeoutSeconds) {
				if (Test-LogVerbose) {
					Write-Host -ForegroundColor $progressColor "`n=> Timeout reached after [$elapsedSeconds] seconds"
				}
				break
			}

			# Check each expected window
			$foundCount = 0
			$notFoundWindows = [System.Collections.Generic.List[string]]::new()
			$foundWindowHandles = [System.Collections.Generic.List[System.IntPtr]]::new()
			# Track windows that are found but NOT yet stable (these are the ones that need focusing)
			$unstableBrowserHandles = [System.Collections.Generic.List[System.IntPtr]]::new()

			# Track handles claimed during this poll iteration for duplicate entries
			$iterationClaimedHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'

			# The window each entry is stable on THIS iteration (per-desktop readiness reads it).
			$stableWindowsThisIteration = @{}

			foreach ($expectedWindow in $expectedWindows) {
				# Entry abandoned by the process-absent fail-fast - stop tracking it.
				if ($abandonedEntries.Contains($expectedWindow.Description)) {
					continue
				}

				# Entry already handed to the caller through OnDesktopReady - ready by definition;
				# the position and snap it is receiving change its rect on purpose.
				if ($completedEntries.Contains($expectedWindow.Description)) {
					$foundCount++
					continue
				}

				$windowFound = $false

				try {
					# Search by both ProcessName and WindowTitle if both are available
					# Get-WindowHandle uses OR logic, so it finds the window via whichever criterion matches
					# This provides redundancy - if one is slow or fails, the other succeeds
					$getWindowParams = @{}
					if ($expectedWindow.SearchProcessName) {
						$getWindowParams['ProcessName'] = $expectedWindow.SearchProcessName
					}
					if ($expectedWindow.SearchWindowTitle) {
						$getWindowParams['WindowTitle'] = $expectedWindow.SearchWindowTitle
					}

					$windows = Get-WindowHandle @getWindowParams -ErrorAction SilentlyContinue

					# Windows the layout pass may not use (another workspace's) are not waited for
					# either. Remembered per entry so the fail-fast below can abandon an entry that
					# only ever matched such windows.
					if ($excludeWindowHandles.Count -gt 0 -and $windows -and @($windows).Count -gt 0) {
						$eligibleWindows = @($windows | Where-Object { -not $excludeWindowHandles.Contains($_.Handle) })
						if ($eligibleWindows.Count -eq 0) { [void]$entryOnlyExcludedMatches.Add($expectedWindow.Description) }
						$windows = $eligibleWindows
					}

					# Get-WindowHandle matches process OR title, and a title pattern can match a
					# window of another process: a browser entry's "\bSEUP\b" matched
					# "seup-ui - Visual Studio Code", the early move carried VS Code to the browser's
					# desktop after its own desktop's pass had placed it, and the open needed a second
					# attempt. An entry with a process pattern only ever matches windows of that
					# process; the title is a redundancy within it (Set-WindowLayouts enforces the
					# same AND when it places the window).
					if ($expectedWindow.SearchProcessName -and $windows -and @($windows).Count -gt 0) {
						$entryProcessPattern = [string]$expectedWindow.SearchProcessName
						$entryProcessIsRegex = [bool]$expectedWindow.SearchProcessIsRegex
						$windows = @($windows | Where-Object {
								$candidateProcess = [string]$_.ProcessName
								if ([string]::IsNullOrEmpty($candidateProcess)) { return $true }
								if ($entryProcessIsRegex) { $candidateProcess -match $entryProcessPattern } else { $candidateProcess -ieq $entryProcessPattern }
							})
					}

					# Several entries of one non-browser process: only the windows this entry's title
					# (or, for the catch-all, no sibling's title) describes count.
					if ($expectedWindow.TitleStrict -and $windows -and @($windows).Count -gt 0) {
						$windows = @($windows | Where-Object { Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns @($expectedWindow.SearchWindowTitle) })
					}
					if (@($expectedWindow.ExcludeTitles | Where-Object { $_ }).Count -gt 0 -and $windows -and @($windows).Count -gt 0) {
						$windows = @($windows | Where-Object { -not (Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns @($expectedWindow.ExcludeTitles)) })
					}

					# For duplicate keys (and entries sharing a process), filter out handles already
					# claimed by earlier entries in this poll iteration so each entry tracks a distinct window
					if ($expectedWindow.ClaimsWindow -and $windows -and $windows.Count -gt 0) {
						$windows = @($windows | Where-Object { -not $iterationClaimedHandles.Contains($_.Handle) })
					}

					# The application's own window over a splash screen or dialog open next to it, unless
					# it is still too small to count: the entry would then wait for it alone.
					if ($expectedWindow.PrefersTitle -and @($windows).Count -gt 1) {
						$titledWindows = @($windows | Where-Object {
								$_.Width -gt $minWidth -and $_.Height -gt $minHeight -and
								(Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns @($expectedWindow.SearchWindowTitle))
							})
						if ($titledWindows.Count -gt 0) { $windows = $titledWindows }
					}

					if ($windows -and $windows.Count -gt 0) {
						# This entry has matched at least once - never a fail-fast candidate.
						[void]$entryEverMatched.Add($expectedWindow.Description)

						# Use entry index in key so duplicate entries get independent stability tracking
						$windowKey = if ($expectedWindow.IsDuplicateKey) {
							"$($expectedWindow.ProcessName)_$($expectedWindow.WindowTitle)_#$($expectedWindow.EntryIndex)"
						}
						else {
							"$($expectedWindow.ProcessName)_$($expectedWindow.WindowTitle)"
						}

						$window = $null
						$isBrowserProcess = ($expectedWindow.ProcessName -ieq "Browser") -or ($expectedWindow.ProcessName -in @("firefox", "chrome", "msedge", "chromium", "brave"))
						$previousHandle = if ($windowTitleHistory.ContainsKey($windowKey)) { $windowTitleHistory[$windowKey].Handle } else { $null }
						if ($isBrowserProcess -and $expectedWindow.WindowTitle) {
							# A titled browser entry matches every window of its browser, in z-order.
							# Taking the first one let a blank "Mozilla Firefox" window on top hide the
							# entry's own, already-loaded window, and every focus or move that reordered
							# the windows swapped the handle and restarted the stability clock. Pick by
							# what the window shows instead: a window carrying the entry's title, then
							# the window already tracked, then any window past its generic title. A
							# generic-titled window is taken only when nothing else is there.
							$titledWindows = @($windows | Where-Object { Test-WindowTitleMatch -WindowTitle ([string]$_.Title) -Patterns @($expectedWindow.SearchWindowTitle) })
							$loadedWindows = @($windows | Where-Object { [string]$_.Title -notin $genericBrowserTitles })
							foreach ($candidates in @($titledWindows, $loadedWindows)) {
								if ($candidates.Count -eq 0) { continue }
								$window = $candidates | Where-Object { $_.Handle -eq $previousHandle } | Select-Object -First 1
								if (-not $window) { $window = $candidates[0] }
								break
							}
						}
						elseif ($expectedWindow.ClaimsWindow -and $null -ne $previousHandle) {
							# For duplicate entries: prefer the handle already tracked in stability history
							# to avoid handle-swapping between poll iterations (which resets stability).
							# If the previously assigned handle is still in the unclaimed list, use it.
							$window = $windows | Where-Object { $_.Handle -eq $previousHandle } | Select-Object -First 1
						}
						if (-not $window) {
							$window = $windows[0]
						}

						$windowTitle = $window.Title

						# Check if window has proper dimensions (indicating it's fully initialized)
						# Some apps like DBeaver create a process/handle but the GUI takes time to initialize
						$hasProperDimensions = ($window.Width -gt $minWidth) -and ($window.Height -gt $minHeight)

						if (-not $hasProperDimensions) {
							if (-not $notFoundWindows.Contains($expectedWindow.Description)) {
								$notFoundWindows.Add("$($expectedWindow.Description) (window not ready: $($window.Width)x$($window.Height))")
							}
							# Still claim the handle for duplicate entries
							if ($expectedWindow.ClaimsWindow -and $window.Handle) {
								[void]$iterationClaimedHandles.Add($window.Handle)
							}
							continue
						}

						# For browser windows with specific title requirements, validate the title is not generic
						# UNLESS the user explicitly expects a generic title (e.g., WindowTitle = "*New Tab*")
						if ($isBrowserProcess -and $expectedWindow.WindowTitle) {
							# Check if the window title is generic (not fully loaded)
							$isGenericTitle = $false
							foreach ($genericTitle in $genericBrowserTitles) {
								if ($windowTitle -eq $genericTitle) {
									$isGenericTitle = $true
									break
								}
							}

							if ($isGenericTitle) {
								# Check if the user's expected pattern actually matches this generic title
								# If so, they explicitly want the generic title - accept it
								# Use Test-WindowTitleMatch to support both wildcard (e.g., *New Tab*) and regex (e.g., (.*Calendar.*|.*Week.*)) patterns
								if (Test-WindowTitleMatch -WindowTitle $windowTitle -Patterns @($expectedWindow.WindowTitle)) {
									# User expects this generic title, proceed normally
								}
								else {
									# Window exists but title is generic, not ready yet (user expects a specific page title)
									if (-not $windowTitleHistory.ContainsKey($windowKey)) {
										$windowTitleHistory[$windowKey] = @{
											Title              = $windowTitle
											ConsecutiveMatches = 0
											LastSeen           = $Clock.Now()
											FirstSeen          = $Clock.Now()
											StableAt           = $null
											GenericTitle       = $true
										}
									}
									# Don't count this as found
									if (-not $notFoundWindows.Contains($expectedWindow.Description)) {
										$notFoundWindows.Add("$($expectedWindow.Description) (generic title: '$windowTitle')")
									}								# Still claim the handle for duplicate entries
									if ($expectedWindow.ClaimsWindow -and $window.Handle) {
										[void]$iterationClaimedHandles.Add($window.Handle)
									}									continue
								}
							}
						}

						# Track title and dimension stability
						# Window must remain stable (same title, same dimensions if required) for MinimumStableDurationSeconds
						$currentTime = $Clock.Now()
						$isStable = $false

						if (-not $windowTitleHistory.ContainsKey($windowKey)) {
							# First time seeing this window. Only a window that existed before the open
							# carries stability credit in - it has nothing to stabilize. No other window
							# does, however long it has been visible: an application's first window can be
							# replaced within seconds of its launch (VS Code hands its window from the
							# launcher to the main process 2 to 3 s in, same title, same size), and the
							# floor below is what catches that. Crediting a window the time it had been
							# visible before the wait started once handed VS Code over mid-replacement, and
							# the real window ended on the wrong desktop.
							$firstStableTime = $currentTime
							$creditReason = $null
							if ($preExistingWindowHandles.Contains($window.Handle)) {
								$firstStableTime = $currentTime.AddSeconds(-$MinimumStableDurationSeconds)
								$creditReason = 'pre-existing window'
							}
							$windowTitleHistory[$windowKey] = @{
								Handle             = $window.Handle
								Title              = $windowTitle
								Width              = $window.Width
								Height             = $window.Height
								Left               = $window.Left
								Top                = $window.Top
								ConsecutiveMatches = $(if ($creditReason) { 2 } else { 1 })
								FirstStableTime    = $firstStableTime
								LastSeen           = $currentTime
								# For the end-of-wait summary: when the entry first had a window, and when
								# that window first held still long enough. StableAt is cleared on every
								# change, so it ends up naming the moment the wait stopped caring.
								FirstSeen          = $currentTime
								StableAt           = $null
							}
							# Update reverse lookup
							$handleToKey[$window.Handle] = $windowKey

							if ($creditReason) {
								$creditedSeconds = ($currentTime - $firstStableTime).TotalSeconds
								if ($creditedSeconds -ge $MinimumStableDurationSeconds) {
									$isStable = $true
									if (Test-LogVerbose) {
										Write-LogDebug " [$($expectedWindow.Description)] stable on first sight ($creditReason, $([math]::Round($creditedSeconds, 1))s credited)" -Style Success
									}
								}
								elseif (-not $notFoundWindows.Contains($expectedWindow.Description)) {
									$remainingTime = [math]::Round($MinimumStableDurationSeconds - $creditedSeconds, 1)
									$notFoundWindows.Add("$($expectedWindow.Description) (stabilizing: ${remainingTime}s remaining, $creditReason)")
								}
							}
						}
						else {
							$history = $windowTitleHistory[$windowKey]
							$titleChanged = $history.Title -ne $windowTitle
							$dimensionsChanged = $false
							$handleChanged = $history.Handle -ne $window.Handle

							if ($RequireStableDimensions) {
								$dimensionsChanged = ($history.Width -ne $window.Width) -or ($history.Height -ne $window.Height)
							}

							if ($titleChanged -or $dimensionsChanged -or $handleChanged) {
								# Window changed, reset stability tracking for this window
								$history.Handle = $window.Handle
								$history.Title = $windowTitle
								$history.Width = $window.Width
								$history.Height = $window.Height
								$history.Left = $window.Left
								$history.Top = $window.Top
								$history.ConsecutiveMatches = 2
								$history.FirstStableTime = $currentTime
								$history.LastSeen = $currentTime
								$history.StableAt = $null

								# Update reverse lookup for handle changes
								$handleToKey[$window.Handle] = $windowKey

								# Reset focus tracking for this window so it gets re-focused after change
								[void]$focusedWindows.Remove($window.Handle)

								# Reset collective stability when ANY window changes
								$collectiveStabilityStartTime = $null

								$changeReason = if ($handleChanged) { "handle (window recreated)" } elseif ($titleChanged) { "title" } else { "dimensions" }
								if (-not $notFoundWindows.Contains($expectedWindow.Description)) {
									$notFoundWindows.Add("$($expectedWindow.Description) ($changeReason changed, resetting stability)")
								}
							}
							else {
								# Window is consistent, check stable duration
								$history.ConsecutiveMatches++
								$history.LastSeen = $currentTime
								$stableDuration = ($currentTime - $history.FirstStableTime).TotalSeconds

								if ($stableDuration -ge $MinimumStableDurationSeconds) {
									$isStable = $true
								}
								else {
									if (-not $notFoundWindows.Contains($expectedWindow.Description)) {
										$remainingTime = [math]::Round($MinimumStableDurationSeconds - $stableDuration, 1)
										$notFoundWindows.Add("$($expectedWindow.Description) (stabilizing: ${remainingTime}s remaining)")
									}
								}
							}
						}

						$titleMatchesEntry = (-not $expectedWindow.SearchWindowTitle) -or (Test-WindowTitleMatch -WindowTitle $windowTitle -Patterns @($expectedWindow.SearchWindowTitle))

						# A window that holds still under another title may be a splash screen: DBeaver's
						# passed for its main window, which then replaced it in the middle of the snap.
						# Hold out for the entry's title, but only for a while - a title can also drift
						# for good, and such a window must still count well before the timeout.
						if ($isStable -and $expectedWindow.PrefersTitle -and -not $titleMatchesEntry -and -not $preExistingWindowHandles.Contains($window.Handle)) {
							$titleHeldSeconds = ($currentTime - $windowTitleHistory[$windowKey].FirstSeen).TotalSeconds
							$waitedSeconds = ($currentTime - $startTime).TotalSeconds
							if ($titleHeldSeconds -lt $TitleGraceSeconds -and $waitedSeconds -lt ($TimeoutSeconds / 2)) {
								$isStable = $false
								$notFoundWindows.Add("$($expectedWindow.Description) (waiting for its title, now: '$windowTitle')")
							}
						}

						# Window is individually stable if it's been stable for the required duration
						if ($isStable) {
							$windowFound = $true
							$foundCount++
							if ($null -eq $windowTitleHistory[$windowKey].StableAt) {
								$windowTitleHistory[$windowKey].StableAt = $currentTime
							}
							# The desktop hand-over counts a titled entry only on a window whose title
							# matches ITS pattern. Found-by-process is enough for the wait itself (at once
							# for a browser, whose windows the layout pass sorts out afterwards, and after
							# TitleGraceSeconds for any other application), but a desktop
							# handed over on a "Slack" entry that was stable on some other browser window
							# had its pass search for a window that was not there yet, and paid the
							# not-found ladder for it inside the wait.
							if ($titleMatchesEntry) {
								$stableWindowsThisIteration[$expectedWindow.Description] = $window
							}
							# Track window handle for stable windows list
							if ($window.Handle) {
								$foundWindowHandles.Add($window.Handle)
							}
							# Claim this handle for duplicate entries
							if ($expectedWindow.ClaimsWindow) {
								[void]$iterationClaimedHandles.Add($window.Handle)
							}
							# Fire early-stable callback once per entry so the caller can immediately
							# relocate this window without waiting for all other windows to stabilize.
							# Same title rule as the desktop hand-over: a titled browser entry stable on
							# another group's loaded window (its own still blank) had that window carried
							# to its desktop, moved back by the final pass, and its real window never got
							# the early move, since the callback fires once per entry.
							if ($OnWindowStable -and $titleMatchesEntry -and -not $callbackTriggered.Contains($windowKey)) {
								[void]$callbackTriggered.Add($windowKey)
								try { & $OnWindowStable $expectedWindow.LayoutEntry $window } catch {}
							}
						}
						else {
							# Window found but not yet stable - candidate for focus-to-load if it's a browser
							if ($window.Handle -and $browserProcessNames.Contains($expectedWindow.ProcessName)) {
								$unstableBrowserHandles.Add($window.Handle)
							}
							# Still claim the handle so the next duplicate entry picks a different window
							if ($expectedWindow.ClaimsWindow -and $window.Handle) {
								[void]$iterationClaimedHandles.Add($window.Handle)
							}
						}
					}
				}
				catch {
					# Window not found yet, will retry
				}

				if (-not $windowFound -and -not ($notFoundWindows -like "*$($expectedWindow.Description)*")) {
					$notFoundWindows.Add($expectedWindow.Description)
				}
			}

			# Fail fast on entries whose app never appeared: when no window has EVER matched the
			# entry and no live process matches its process pattern after the grace period, stop
			# waiting for it. Checked at most once per second to keep the poll loop cheap.
			if ($ProcessAbsentGraceSeconds -gt 0 -and $elapsedSeconds -ge $ProcessAbsentGraceSeconds -and
				(($Clock.Now()) - $lastProcessAbsenceCheck).TotalSeconds -ge 1) {
				$lastProcessAbsenceCheck = $Clock.Now()
				$liveProcessNames = $null

				foreach ($pendingEntry in $expectedWindows) {
					if ($abandonedEntries.Contains($pendingEntry.Description)) { continue }
					if ($entryEverMatched.Contains($pendingEntry.Description)) { continue }

					# Every window this entry ever matched belongs to another workspace: no amount of
					# waiting makes one eligible, and the layout pass would refuse it anyway.
					if ($entryOnlyExcludedMatches.Contains($pendingEntry.Description)) {
						[void]$abandonedEntries.Add($pendingEntry.Description)
						Write-LogDebug " ✗ Abandoning wait for [$($pendingEntry.Description)] - only windows of another workspace match after ${elapsedSeconds}s" -Style Error
						continue
					}

					$processPattern = $pendingEntry.SearchProcessName
					if (-not $processPattern) { continue }

					if ($null -eq $liveProcessNames) {
						$liveProcessNames = @((Get-Process -ErrorAction SilentlyContinue).ProcessName | Select-Object -Unique)
					}

					$processAlive = if ($pendingEntry.SearchProcessIsRegex) {
						[bool]($liveProcessNames | Where-Object { $_ -match $processPattern } | Select-Object -First 1)
					}
					else {
						$liveProcessNames -contains $processPattern
					}

					if (-not $processAlive) {
						[void]$abandonedEntries.Add($pendingEntry.Description)
						Write-LogDebug " ✗ Abandoning wait for [$($pendingEntry.Description)] - no matching process after ${elapsedSeconds}s" -Style Error
					}
				}
			}

			$activeExpectedCount = $expectedWindows.Count - $abandonedEntries.Count
			if ($activeExpectedCount -le 0) {
				# Everything left was abandoned - no point polling out the timeout.
				break
			}

			# Per-desktop readiness: while the wait as a whole continues, hand a desktop whose
			# every entry is stable (or abandoned) to the caller, so it can position and snap that
			# desktop behind the windows still loading elsewhere. Once per desktop, and never in
			# the poll that completes the wait - the caller's ordinary tail handles what is left.
			if ($OnDesktopReady -and $foundCount -lt $activeExpectedCount) {
				foreach ($readyDesktopNumber in @($entriesByDesktop.Keys | Sort-Object)) {
					if ($readyDesktopsFired.Contains($readyDesktopNumber)) { continue }

					$desktopEntries = $entriesByDesktop[$readyDesktopNumber]
					$stableEntries = @($desktopEntries | Where-Object { $stableWindowsThisIteration.ContainsKey($_.Description) })
					$abandonedOnDesktop = @($desktopEntries | Where-Object { $abandonedEntries.Contains($_.Description) }).Count
					if ($stableEntries.Count -eq 0 -or ($stableEntries.Count + $abandonedOnDesktop) -ne $desktopEntries.Count) { continue }

					$readyPayload = @($stableEntries | ForEach-Object {
							@{ LayoutEntry = $_.LayoutEntry; Window = $stableWindowsThisIteration[$_.Description] }
						})
					# Every window stable in this poll is a legitimate claim for the pass, whichever
					# entry it was matched to - the whitelist only has to keep loading windows out.
					$stableHandlesThisIteration = @($foundWindowHandles | Where-Object { $_ } | Select-Object -Unique)

					if (Test-LogVerbose) {
						Write-LogDebug "=> Desktop $readyDesktopNumber ready ($($stableEntries.Count) window(s) stable) while $($activeExpectedCount - $foundCount) window(s) still load - handing it over" -Style Success
					}

					# The caller snaps through keyboard and drag input; a topmost terminal over the
					# window would catch a drag start point, so drop it for the duration.
					if ($terminalSetTopmost -and $terminalHandle -ne [IntPtr]::Zero) {
						[void][WindowModule.Native]::SetWindowTopmost($terminalHandle, $false)
					}
					try {
						& $OnDesktopReady $readyDesktopNumber $readyPayload $stableHandlesThisIteration (& $abandonedLayoutEntries)
					}
					catch {
						Write-LogDebug " OnDesktopReady for desktop $readyDesktopNumber failed: $($_.Exception.Message)" -Style Warning
					}
					finally {
						if ($terminalSetTopmost -and $terminalHandle -ne [IntPtr]::Zero) {
							[void][WindowModule.Native]::SetWindowTopmost($terminalHandle, $true)
						}
					}

					[void]$readyDesktopsFired.Add($readyDesktopNumber)
					foreach ($handedEntry in $stableEntries) {
						[void]$completedEntries.Add($handedEntry.Description)
					}
				}
			}

			# Check if all (non-abandoned) windows are individually stable
			if ($foundCount -eq $activeExpectedCount) {
				$currentTime = $Clock.Now()
				$collectiveSatisfied = $false

				if ($CollectiveStabilitySeconds -gt 0) {
					if ($null -eq $collectiveStabilityStartTime) {
						# First time all windows are stable together, start collective timer
						$collectiveStabilityStartTime = $currentTime
						Write-LogDebug "=> All $foundCount window(s) individually stable!" -Style Success
						Write-LogDebug " Starting collective stability check..."
					}

					$collectiveStableDuration = ($currentTime - $collectiveStabilityStartTime).TotalSeconds

					if ($collectiveStableDuration -ge $CollectiveStabilitySeconds) {
						$collectiveSatisfied = $true
					}
					else {
						# Still waiting for collective stability
						$remainingCollectiveTime = [math]::Round($CollectiveStabilitySeconds - $collectiveStableDuration, 1)
						if (-not $notFoundWindows.Contains("Collective Stability")) {
							$notFoundWindows.Add("Waiting for collective stability (${remainingCollectiveTime}s remaining)")
						}
					}
				}
				else {
					# Individual stability tracking already resets on any window change - an
					# extra collective settle adds pure waiting, so it is skipped by default.
					$collectiveSatisfied = $true
				}

				if ($collectiveSatisfied) {
					$allWindowsFound = $true
					if (Test-LogVerbose) {
						Write-Host -ForegroundColor $progressColor "`n=> All $foundCount window(s) stable! Total elapsed => [$elapsedSeconds seconds]"
					}

					# Build state snapshot to return
					$windowStates = @{}
					foreach ($historyEntry in $windowTitleHistory.GetEnumerator()) {
						$state = $historyEntry.Value
						if ($null -eq $state.Handle) { continue }
						$windowStates[$state.Handle] = @{
							Title  = $state.Title
							X      = $state.Left
							Y      = $state.Top
							Width  = $state.Width
							Height = $state.Height
						}
					}

					& $writeWaitSummary 'all stable'

					return @{
						Success          = ($abandonedEntries.Count -eq 0)
						WindowStates     = $windowStates
						Abandoned        = @($abandonedEntries)
						AbandonedEntries = @(& $abandonedLayoutEntries)
						ReadyDesktops    = @($readyDesktopsFired)
					}
				}
			}
			else {
				# Not all windows individually stable yet, reset collective timer
				$collectiveStabilityStartTime = $null
			}

			# Focus unstable browser windows to speed up their loading (if enabled)
			# Only targets browser processes (they load tabs faster when focused) and only
			# focuses each window ONCE to avoid repeated focus-stealing that causes screen flickering.
			# Re-focuses a window only if its handle/title changed (tracked via $focusedWindows HashSet).
			if ($FocusWindows -and $unstableBrowserHandles.Count -gt 0) {
				foreach ($windowHandle in $unstableBrowserHandles) {
					# Skip if already focused (unless reset by title/handle change)
					if ($focusedWindows.Contains($windowHandle)) {
						continue
					}

					try {
						# O(1) reverse lookup instead of pipeline enumeration
						$windowKey = $handleToKey[$windowHandle]
						$windowTitle = if ($windowKey -and $windowTitleHistory.ContainsKey($windowKey)) { $windowTitleHistory[$windowKey].Title } else { "Unknown" }

						if (Test-LogVerbose) {
							Write-LogDebug "Focusing browser window => [$windowTitle] (Handle => $windowHandle)" -Style Step
						}

						[void][WindowModule.Native]::SetForegroundWindow($windowHandle)
						$Clock.Sleep($FocusDelayMs)

						# Mark as focused so we don't re-focus on subsequent poll iterations
						[void]$focusedWindows.Add($windowHandle)
					}
					catch {
						# Ignore focus errors - window may have closed or become invalid
						if (Test-LogVerbose) {
							Write-LogDebug "Failed to focus window [$windowTitle] (Handle => $windowHandle)" -Style Warning
						}
					}
				}
			}

			# Display progress (every 5 iterations to avoid spam)
			if ($iteration % 5 -eq 0) {
				if (Test-LogVerbose) {
					$abandonedNote = if ($abandonedEntries.Count -gt 0) { " (abandoned: $($abandonedEntries.Count))" } else { "" }
					Write-Host -ForegroundColor $progressColor "`n  [$elapsedSeconds`s] Found => $foundCount/$activeExpectedCount$abandonedNote"
					if ($notFoundWindows.Count -gt 0) {
						Write-Host -ForegroundColor $progressColor "   Waiting for:"
						foreach ($window in $notFoundWindows) {
							Write-Host -ForegroundColor DarkCyan "    • $window"
						}
					}
				}
			}

			# Wait before next poll
			$Clock.Sleep([int]($PollIntervalSeconds * 1000))
		}

	} # end try
	finally {
		# Always restore terminal window to normal z-order when wait phase completes
		if ($terminalSetTopmost -and $terminalHandle -ne [IntPtr]::Zero) {
			[void][WindowModule.Native]::SetWindowTopmost($terminalHandle, $false)
			Write-LogDebug "=> Terminal window restored to normal z-order" -Style Success
		}
	}

	# If we exit the loop without finding all windows, show what's missing with diagnostics
	if (-not $allWindowsFound) {
		# Return the state of windows that DID stabilize (tracked with a live handle and at
		# least two consistent sightings) - downstream title-drift fallbacks can still use
		# them even though the wait as a whole failed.
		$timeoutWindowStates = @{}
		foreach ($historyEntry in $windowTitleHistory.GetEnumerator()) {
			$state = $historyEntry.Value
			if ($null -eq $state.Handle) { continue }
			if (-not $state.ConsecutiveMatches -or $state.ConsecutiveMatches -lt 2) { continue }
			$timeoutWindowStates[$state.Handle] = @{
				Title  = $state.Title
				X      = $state.Left
				Y      = $state.Top
				Width  = $state.Width
				Height = $state.Height
			}
		}

		if (Test-LogVerbose) {
			Write-LogDebug "Windows still not found:" -Style Warning

			foreach ($expectedWindow in $expectedWindows) {
				$windowFound = $false
				try {
					# Search by both ProcessName and WindowTitle if both are available
					$getWindowParams = @{}
					if ($expectedWindow.SearchProcessName) {
						$getWindowParams['ProcessName'] = $expectedWindow.SearchProcessName
					}
					if ($expectedWindow.SearchWindowTitle) {
						$getWindowParams['WindowTitle'] = $expectedWindow.SearchWindowTitle
					}

					$windows = Get-WindowHandle @getWindowParams -ErrorAction SilentlyContinue
					$windowFound = ($windows -and $windows.Count -gt 0)
				}
				catch { }

				if (-not $windowFound) {
					Write-LogDebug "- $($expectedWindow.Description)" -Style Warning

					# If we searched by title, also check if process exists
					if ($expectedWindow.WindowTitle) {
						Write-LogDebug "No windows found matching title [$($expectedWindow.WindowTitle)]" -Style Step

						# Check if we can find windows by process name
						$processByName = Get-WindowHandle -ProcessName $expectedWindow.SearchProcessName -ErrorAction SilentlyContinue
						if ($processByName) {
							Write-LogDebug "Process [$($expectedWindow.ProcessName)] found with windows:" -Style Step
							$processByName | Select-Object -First 5 | ForEach-Object {
								Write-LogDebug "- [$($_.Title)]" -Style Step
							}
						}
					}
					else {
						# Try to find similar process names
						$allProcesses = Get-WindowHandle -All -ErrorAction SilentlyContinue
						$similarProcesses = $allProcesses | Where-Object {
							$_.ProcessName -like "*$($expectedWindow.ProcessName)*" -or
							$expectedWindow.ProcessName -like "*$($_.ProcessName)*"
						} | Select-Object -Unique ProcessName, Title

						if ($similarProcesses) {
							Write-LogDebug "Process '$($expectedWindow.ProcessName)' not found. Similar processes:" -Style Step
							$similarProcesses | Select-Object -First 5 | ForEach-Object {
								Write-LogDebug "* $($_.ProcessName) - '$($_.Title)'" -Style Step
							}
						}
						else {
							Write-LogDebug "Process '$($expectedWindow.ProcessName)' not found and no similar processes detected" -Style Step
						}
					}
				}
			}

			Write-LogDebug "Proceeding with layout setup..." -Style Warning
		}

		& $writeWaitSummary 'timed out'

		# Return failure with empty window states
		return @{
			Success          = $false
			WindowStates     = $timeoutWindowStates
			Abandoned        = @($abandonedEntries)
			AbandonedEntries = @(& $abandonedLayoutEntries)
			ReadyDesktops    = @($readyDesktopsFired)
		}
	}

	# This should never be reached, but return success just in case
	return @{
		Success          = $true
		WindowStates     = @{}
		Abandoned        = @($abandonedEntries)
		AbandonedEntries = @(& $abandonedLayoutEntries)
		ReadyDesktops    = @($readyDesktopsFired)
	}
}
