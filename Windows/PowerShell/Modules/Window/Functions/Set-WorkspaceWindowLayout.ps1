function Set-WorkspaceWindowLayout {
	<#
	.SYNOPSIS
		Applies a workspace-specific window layout configuration.

	.DESCRIPTION
		Loads and applies a predefined window layout for a specific workspace.
		Layout files are stored in machine-specific subfolders within the Window module's
		Layouts directory (e.g., Layouts/PC/, Layouts/Laptop/, Layouts/Work/).

		Which subfolder is used is resolved by Get-LayoutMachineType: a non-empty
		$Configuration.LayoutMachineTypeOverrides entry for the detected machine type replaces that
		machine type for layout resolution only (both the Layouts/<Type>/ folder and the
		<Workspace>_<Type>.psd1 file suffix), otherwise SmallDisplayMachineType applies on a
		laptop-class display, otherwise the detected type is used. This is how a machine runs a
		different monitor setup than usual without editing or losing its real layout set - clearing
		the entry restores it. The override takes precedence over the small-display detection, and
		Reset-Windows resolves its own per-machine defaults through the same helper.

		A layout file may end with a ProjectOverrides block - project variants of the workspace's
		layout in the same file (@{ "<project scope>" = @{ Monitors = @{ ... }; Layout = @( ... ) } }).
		With -Project (Open-Workspace hands over the projects of the open automatically, the early
		preparation included) the covered blocks are merged over the loaded layout before anything
		uses it - Monitors key by key, Layout entries replacing the base entries of the same desktop
		and monitor - see Merge-LayoutProjectOverrides. Override errors are logged and the base
		layout is used.

		Several entries of one process may share a zone or split a desktop (two VS Code folders
		Left and Right, or several titled windows stacked in one fullscreen zone). Every window is
		claimed by one entry, and after a successful pass Set-StackedWindowOrder raises the windows
		of a zone shared by several entries in layout order, so the LAST entry ends on top on every
		run. The remembered-window pins in CurrentLayout.txt are kept per entry.

		Supports layouts with duplicate window entries where the same ProcessName and
		WindowTitle appear multiple times to place identical windows in different zones.
		This is used with Open-Browser's Override parameter which opens the same URL
		group in a separate browser window, allowing both to be positioned independently.

		Desktops are positioned and snapped as they become ready, not after the slowest window
		of the whole workspace. The two callbacks handed to Wait-ForWorkspaceWindows are the
		named functions Move-StableWindowEarly (-OnWindowStable: moves a window to its desktop
		as soon as it is stable) and Invoke-ReadyDesktopPass (-OnDesktopReady: when every entry
		on a virtual desktop is stable while others still load, positions that desktop -
		Set-WindowLayouts over the whole layout restricted to it, claiming only windows the wait
		has confirmed stable, appending to the shared tracking - then resizes and snaps it with
		Snap-AllWindows for that desktop alone). Both read and fill one state object from
		New-WorkspaceLayoutPipelineState, and which windows any pass may claim comes from one
		claim set built here once by New-WindowClaimSet (the pre-open capture, the alongside
		flag, the protected handles and the pinned-handle map) and handed to the wait and to
		Set-WindowLayouts as -Claims. The tail after the wait finishes every entry those passes
		did not place, and verification stays global. WorkspaceLayoutPipelining = $false in the
		configuration turns this off and restores the strictly sequential wait -> position ->
		snap order. Pipelining also stays off for a single-desktop layout, with
		-DisableAutoWait, and in a window-only retry.

		A browser window's title shows only its active tab. For a browser whose
		Universal.Browsers.<Name>.TabAware is $true, Sync-BrowserLayoutTab selects the tab a titled
		browser entry names (through UI Automation, no keystroke) after the wait, in every mode, and
		again before the in-process retry, never in a protected window, a window a per-desktop
		pass already placed or, with -Alongside, a window that existed before the open; a titled entry that no window and no tab matches is
		reported as "No tab matching [...]" instead of "Window not found". Other browsers keep the
		Ctrl+1 first-tab step.

		The wait phase credits what it can see. A window that existed before the open (the
		pre-open capture) has nothing to stabilize and counts as stable on first sight in plain
		mode; in alongside mode, and for protected windows in plain mode, it never matches an
		entry at all, since the layout pass may not use it, and an entry that only ever matches
		such windows is abandoned after the process-absent grace period instead of the timeout.
		Windows the launch actions created earn the stability floor as before. Entries the wait
		abandoned (no window ever, no live process) get one search in the layout pass instead
		of the not-found retry ladder.

		With -PrepareOnly the function stops after the FancyZones phase: RPC probe, layout file,
		validation, virtual desktops and zone layouts, nothing else - no wait, no positioning, no
		snap, no snapshot write, and the one-shot rerun markers are left untouched for the full
		run. Open-Workspace calls it that way BEFORE the launch actions (WorkspaceLayoutPrepareEarly,
		on by default), so that preamble runs on an idle machine instead of competing with a
		dozen starting applications; the ordinary layout action then finds the desktops and zone
		layouts already in place and skips them.

		Inside the snap pass a window that exhausts keyboard and shift-drag snapping triggers a
		FancyZones reset (the same force-restart plus forced zone re-apply the retry below uses,
		handed to Snap-AllWindows as -ZoneReset) and a second round for that same window before
		anything is recorded as failed. An open gives that reset out once, across all its passes.

		A window that still does not snap after it STOPS the open: snapping holds the keyboard
		and mouse, and another round against the same zone grid ends the same way. The window is
		named, the remaining windows are positioned at most, modifiers and the mouse button are
		released, and nothing is retried or rerun in a fresh shell. The outcome is Stopped.

		On final layout verification failure (or a snap failure that spent no reset), the
		position -> snap -> verify pipeline is retried IN-PROCESS once (refreshing the
		existing-window snapshot so already-correct windows are skipped, and verifying against
		the FULL layout config).

		That retry begins by resetting FancyZones, because a window that will not land in
		its zone usually means the zone grid itself is wrong rather than the window being
		stubborn: PowerToys/FancyZones is force-restarted, and the workspace's zone layouts
		are re-applied with Apply-FancyZones -Force so the re-send is not skipped by the
		applied-layouts idempotency check (that state claims the layout is applied even when
		the live grid is stale, which is the condition being recovered from).

		Only when verification still fails after that retry does it escalate to a workspace rerun
		in a fresh shell (window-only retry mode) that:
		- Keeps the virtual desktops that exist and creates the ones the layout still needs,
		  never removing any (a Kill-All or Reset-Windows between the escalation and the rerun
		  may have collapsed them to one)
		- Force-re-applies FancyZones monitor layouts (same reason as above)
		- Re-applies the full layout config (idempotent skips keep it cheap)
		- Skips the window wait and the browser first-tab and first-open normalization passes
		An unexpected error escalates the same way. Both paths are capped at two reruns and
		disabled in -Alongside mode.
		This avoids disturbing windows/layouts that were already configured correctly.

		The final virtual desktop landing is not handled here. Switching to and focusing the
		workspace's first virtual desktop is delegated to Focus-VirtualDesktop, the last action
		in each workspace's WorkspaceActions sequence, so the switch-and-focus logic is not
		duplicated across functions.

	.PARAMETER WorkspaceName
		The name of the workspace layout to apply (e.g., "WinuX", "Server"). When omitted, the
		Fullscreen layout is applied. Only this parameter set reads and writes the
		CurrentLayout.txt snapshot.

	.PARAMETER LayoutPath
		Optional custom path to a layout configuration file.

	.PARAMETER TimeoutSeconds
		Maximum number of seconds to wait for windows when using automatic detection.
		Default is 60 seconds.

	.PARAMETER SnapDelayMs
		Per-window delay on the simple-layout path (forwarded to Snap-AllWindows -All).
		Default is 10. Not used in the workspace flow: nothing sleeps between positioning and
		the snap pass (Set-WindowLayouts already settles every SetWindowPos, the pre-snap
		resize re-reads each rect), and the positioned-window snap path verifies every snap
		with Wait-WindowRect instead of fixed delays.

	.PARAMETER DisableAutoWait
		Disables automatic window detection and applies layout immediately.
		Use with caution as windows may not be ready.

	.PARAMETER PreCapturedExistingWindows
		HashSet of window handles that existed before opening workspace applications.
		Used to properly detect first run and distinguish new windows from existing ones.
		Typically provided by Open-Workspace function. When omitted, the windows open after the
		FancyZones phase are captured instead, and the first-open normalization is skipped.

	.PARAMETER DesktopOffset
		Offset to add to all virtual desktop numbers in the layout. This allows opening
		a workspace on virtual desktops to the right of existing ones, enabling multiple
		workspaces to run simultaneously without interfering with each other.
		For example, if DesktopOffset=2 and a window is configured for Desktop 1,
		it will be placed on Desktop 3 (1 + 2).

	.PARAMETER Alongside
		When specified, opens the workspace alongside existing desktops without removing them.
		New workspace desktops are added to the right of existing ones (uses DesktopOffset).
		When not specified, the workspace replaces existing desktops (normal mode).

		Alongside also narrows what the layout pass may touch: only windows created by this
		open are eligible (the claim set's SkipExisting rule), everything that was
		already on screen belongs to whichever workspace is already running. Two consequences
		follow. Count-based openers must be told, or they top up to a total that includes
		windows the layout cannot use and leave the layout short - hence Open-Workspace
		forwarding -Alongside to Open-Browser. And verification is scoped rather than skipped:
		the entries this pass placed a window for, checked only against this open's windows,
		so the retry loop still catches real drift without ever judging a stranger's window.

	.PARAMETER ProtectedWindowHandles
		Live window handles belonging to alongside workspaces a plain open preserves. These
		windows are never moved, normalized, counted or verified, the virtual desktop resize
		never shrinks below the highest desktop they stand on, and the CurrentLayout write
		merges instead of replacing so their sections survive. Threaded in by Open-Workspace
		(from Get-WorkspaceOpenProtection); a standalone plain call derives the set itself when
		that function is available. Simple layouts (Fullscreen/Empty) stay global gestures and
		ignore protection by design.

	.PARAMETER Project
		The project(s) the workspace is opened for, in selection order. Selects the layout file's
		ProjectOverrides variant(s); several apply in order, the later wins on the same desktop
		and monitor. Open-Workspace passes it automatically.

	.PARAMETER PrepareOnly
		Runs only the preamble - RPC probe, layout file, validation, virtual desktop resize and
		FancyZones zone layouts - and returns with outcome Prepared. Nothing waits, moves or
		snaps, no snapshot is written, and the rerun markers are not read (reading consumes
		them). Open-Workspace uses it to do that work before the launch actions; the full call
		that follows finds it done. A simple layout returns immediately.

	.EXAMPLE
		Set-WorkspaceWindowLayout -WorkspaceName "WinuX"
		# Uses automatic window detection

	.EXAMPLE
		Set-WorkspaceWindowLayout -WorkspaceName "Server" -DesktopOffset 2
		# Opens Server workspace starting at virtual desktop 3 (offset of 2)

	.EXAMPLE
		Set-WorkspaceWindowLayout -LayoutPath "C:\MyLayouts\custom.psd1" -TimeoutSeconds 30
		# Uses automatic detection with 30 second timeout

	.EXAMPLE
		Set-WorkspaceWindowLayout -WorkspaceName "Server" -DisableAutoWait
		# Applies layout immediately without waiting

	.EXAMPLE
		Set-WorkspaceWindowLayout -WorkspaceName "Client" -Project "MyProject"
		# Applies Client_<MachineType>.psd1 with its MyProject ProjectOverrides block merged in

	.EXAMPLE
		Set-WorkspaceWindowLayout -WorkspaceName "Server" -PrepareOnly
		# Desktops and zone layouts only - what Open-Workspace runs before the launch actions
	#>
	[CmdletBinding(DefaultParameterSetName = 'ByWorkspace')]
	param (
		[Parameter(ParameterSetName = 'ByWorkspace')]
		[string]$WorkspaceName,

		[Parameter(ParameterSetName = 'ByPath', Mandatory = $true)]
		[string]$LayoutPath,

		[Parameter()]
		[int]$TimeoutSeconds = 60,

		[Parameter()]
		[int]$SnapDelayMs = 10,

		[Parameter()]
		[switch]$DisableAutoWait,

		[Parameter()]
		[System.Collections.Generic.HashSet[IntPtr]]$PreCapturedExistingWindows,

		[Parameter()]
		[int]$DesktopOffset = 0,

		[Parameter()]
		[switch]$Alongside,

		[Parameter()]
		[System.Collections.Generic.HashSet[IntPtr]]$ProtectedWindowHandles,

		[Parameter()]
		[switch]$PrepareOnly,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Project
	)

	$offsetLabel = if ($Alongside) { " (alongside" + $(if ($DesktopOffset -gt 0) { ", offset: +$DesktopOffset" }) + ")" } else { "" }
	if ($PrepareOnly) {
		Write-LogTitle "Preparing $WorkspaceName Workspace Layout$offsetLabel"
	}
	else {
		Write-LogTitle "Applying $WorkspaceName Workspace Layout$offsetLabel"
	}

	if (-not (Test-LogVerbose)) {
		$spinner = Loading-Spinner -Start -Label $(if ($PrepareOnly) { "Preparing layout" } else { "Applying layout" })
	}

	# Phase clock behind Get-WorkspaceLayoutTimings (the workspace benchmark's read side). Each
	# mark books the time since the previous mark under a phase name, CUMULATIVELY - the
	# in-process retry loop positions, snaps and verifies again, and those seconds belong to the
	# same phases, not to a second set. The state is a hashtable rather than scalars because the
	# recorder runs as a scriptblock in a child scope, where assigning a scalar would rebind a
	# local copy; only a reference type carries the totals out to the finally block that
	# publishes them.
	$phaseClock = [System.Diagnostics.Stopwatch]::StartNew()
	$phaseState = @{ LastMs = 0; Timings = [ordered]@{}; Attempts = 0; Outcome = 'Aborted' }
	$recordPhase = {
		param([string]$Name)
		$nowMs = $phaseClock.ElapsedMilliseconds
		$phaseState.Timings[$Name] = [double]$phaseState.Timings[$Name] + ($nowMs - $phaseState.LastMs)
		$phaseState.LastMs = $nowMs
	}

	$windowOnlyRetryEnvVar = 'WORKSPACE_WINDOW_ONLY_RETRY'
	$windowOnlyRetryTitleEnvVar = 'WORKSPACE_WINDOW_ONLY_RETRY_TITLE'
	$windowOnlyRetryProcessEnvVar = 'WORKSPACE_WINDOW_ONLY_RETRY_PROCESS'

	# Rerun state must survive the terminal respawn performed by ReRun-LastCommand, and the
	# process-scoped env vars do not: Windows Terminal generates a NEW environment block for
	# every session it starts (its reloadEnvironmentVariables setting, on by default), built
	# from the registry rather than inherited from the shell that ran `wt`, so the respawned
	# shell never sees the plain copies this process writes. Each value is therefore mirrored
	# at User scope by Set-WorkspaceRerunMirror / Get-WorkspaceRerunMirror, which own the
	# "value|unix-timestamp" stamping, the one-shot consume, the TTL and the read-before-clear
	# guard - see those two for why the mirror is shaped the way it is.
	#
	# That registry-built block is also how the mirror reaches the new shell: verbatim, stamp
	# included ("1|1788349256"), as the PROCESS copy of the same variable. Reads therefore use
	# the process copy only when it is a plain value this process wrote (identical behavior to
	# the plain env vars within one run) and otherwise fall back to the mirror. A stamped
	# process copy is skipped rather than parsed: it is a snapshot of the mirror taken when the
	# shell started - never newer than the mirror, and possibly far older in a long-lived host
	# under windowingBehavior "useAnyExisting" - so the mirror read, which the TTL and the
	# one-shot consume already protect, is the only authoritative copy. Treating it as plain
	# fed "1|1788349256" into the [int] cast of the rerun counter (which threw in the
	# escalation path and once more in the catch block) and read the window-only marker,
	# never equal to '1' with its stamp, as inactive on every respawn.
	$rerunStateTtlMinutes = 10
	$rerunStateStampPattern = '\|\d+$'
	$readRerunState = {
		param([string]$Name)
		$processValue = [Environment]::GetEnvironmentVariable($Name, 'Process')
		# Read (and consume) the mirror unconditionally, so it can never leak into a later run
		# even when the process copy is the one returned.
		$persisted = Get-WorkspaceRerunMirror -Name $Name -TtlMinutes $rerunStateTtlMinutes
		if (-not [string]::IsNullOrEmpty($processValue) -and $processValue -notmatch $rerunStateStampPattern) { return $processValue }
		return $persisted
	}
	$writeRerunState = {
		param([string]$Name, [string]$Value)
		[Environment]::SetEnvironmentVariable($Name, $Value, 'Process')
		Set-WorkspaceRerunMirror -Name $Name -Value $Value
	}

	# -PrepareOnly never reads the rerun state: the read consumes the one-shot User-scope mirror,
	# and the full run that follows the launch actions is the one that has to see it.
	$windowOnlyRetryActive = $false
	$windowOnlyRetryTitle = $null
	$windowOnlyRetryProcess = $null
	if (-not $PrepareOnly) {
		$windowOnlyRetryActive = (& $readRerunState $windowOnlyRetryEnvVar) -eq '1'
		$windowOnlyRetryTitle = & $readRerunState $windowOnlyRetryTitleEnvVar
		$windowOnlyRetryProcess = & $readRerunState $windowOnlyRetryProcessEnvVar
	}
	# Restart-only on purpose: this runs microseconds before the process is replaced by the
	# respawned shell, and that shell force-re-applies the zone layouts as its first FancyZones
	# action (see the -Force:$windowOnlyRetryActive apply below). Re-applying here as well would
	# pay for a second desktop-switching layout pass that the respawn immediately redoes. The
	# in-process retry does both halves itself - see $resetFancyZonesState.
	$ensureFancyZonesBeforeRerun = {
		try {
			$null = Start-FancyZones -ForceRestart -ErrorAction Stop
		}
		catch {
			Write-LogWarning "Warning: Failed to force-start FancyZones before rerun: $($_.Exception.Message)"
		}
	}

	# The rerun respawns the shell. A modifier (or the shift-drag's mouse button)
	# left logically held by the failed run would lock terminal input up for the
	# whole session and corrupt the rerun's own synthesized input - release everything before handing off.
	$resetKeyboardStateBeforeRerun = {
		if (Get-Command Reset-KeyboardModifiers -ErrorAction SilentlyContinue) {
			$null = Reset-KeyboardModifiers -IncludeMouseButton
		}
	}

	# Consume one-shot retry markers up front so they only affect the immediate rerun.
	if ($windowOnlyRetryActive) {
		[Environment]::SetEnvironmentVariable($windowOnlyRetryEnvVar, $null, 'Process')
		[Environment]::SetEnvironmentVariable($windowOnlyRetryTitleEnvVar, $null, 'Process')
		[Environment]::SetEnvironmentVariable($windowOnlyRetryProcessEnvVar, $null, 'Process')
	}

	try {
		$snapResult = $null

		# A standalone plain call (no Open-Workspace threading the set in) must still not
		# destroy a live alongside workspace - derive the protection itself. Guarded by
		# Get-Command because the Workflow module owns the function and this module can run
		# without it (and tests blanket-mock Get-Command to $null, keeping this hermetic).
		# Alongside opens add without destroying and need no protection.
		if (-not $PSBoundParameters.ContainsKey('ProtectedWindowHandles') -and -not $Alongside) {
			if (Get-Command Get-WorkspaceOpenProtection -ErrorAction SilentlyContinue) {
				$selfProtectionParams = @{}
				if (-not [string]::IsNullOrWhiteSpace($WorkspaceName)) { $selfProtectionParams['Opening'] = @($WorkspaceName) }
				$selfProtection = Get-WorkspaceOpenProtection @selfProtectionParams
				if ($selfProtection) {
					$ProtectedWindowHandles = $selfProtection.WindowHandles
					Write-LogDebug " Self-derived protection for $($ProtectedWindowHandles.Count) alongside window(s)" -Style Success
				}
			}
		}
		$hasProtectedWindows = ($null -ne $ProtectedWindowHandles -and $ProtectedWindowHandles.Count -gt 0)

		# Pre-flight RPC health check through the operation seam (-Probe). The live probe runs
		# in-process against this session's VirtualDesktop COM state (cheap when
		# healthy), so a stale session - Explorer restarted since the module loaded -
		# is detected and repaired here, before any desktop reconfiguration begins.
		if (Import-VirtualDesktopModule -Silent) {
			try {
				[void](Invoke-VirtualDesktopOperation -Operation { Get-DesktopCount } -Label "applying layout" -Probe)
			}
			catch {
				Write-LogDebug "RPC preflight did not succeed => [$($_.Exception.Message)]" -Style Warning
			}
		}

		$cachedMonitorInfo = Get-MonitorInfo

		$layoutNameToUse = $null

		if ($PSCmdlet.ParameterSetName -eq 'ByWorkspace') {
			$layoutsDir = $MachineSpecificPaths.Projects.Self.Layouts

			$layoutNameToUse = $WorkspaceName
			if (-not $WorkspaceName -or $WorkspaceName -eq 'Fullscreen') {
				$layoutNameToUse = 'Fullscreen'
			}

			# Which layout SET to read from: a configured LayoutMachineTypeOverrides entry, else the
			# SmallDisplayMachineType set, else this machine's own. Resolved (and logged) by
			# Get-LayoutMachineType, which Reset-Windows shares so both display-shaped settings
			# follow one switch instead of drifting apart. The monitor snapshot is handed over so the
			# small-display rule does not re-query it.
			$machineType = Get-LayoutMachineType -MonitorInfo $cachedMonitorInfo

			$machineSpecificLayoutFileName = "${layoutNameToUse}_${machineType}.psd1"

			$machineSpecificLayoutPath = Join-Path $layoutsDir $machineType $machineSpecificLayoutFileName

			if (Test-Path $machineSpecificLayoutPath) {
				$LayoutPath = $machineSpecificLayoutPath
				Write-LogDebug "Using machine-specific layout => [$machineSpecificLayoutFileName]" -Style Success
			}
			else {
				if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard); $spinner = $null }
				Write-LogWarning "No layout configuration found for workspace => [$WorkspaceName]"
				# The set searched is not always this machine's own - LayoutMachineTypeOverrides and
				# SmallDisplayMachineType redirect it - which makes a missing file baffling unless the
				# set and path actually looked for are named.
				Write-LogWarning " Layout set [$machineType] - expected => [$machineSpecificLayoutPath]" -NoLeadingNewline
				return
			}
		}
		elseif (-not (Test-Path $LayoutPath)) {
			if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard); $spinner = $null }
			Write-LogError "Layout configuration file not found at => [$LayoutPath]"
			return
		}

		$config = Import-PowerShellDataFile -Path $LayoutPath

		# Project variants of this layout (ProjectOverrides) are merged in before anything reads the
		# layout - zone layouts, desktops, the wait, positioning and verification all see the
		# selected project's variant. Errors are reported and the base layout stays in force.
		if ($config.ContainsKey('ProjectOverrides')) {
			$projectMerge = Merge-LayoutProjectOverrides -Config $config -Project $Project
			foreach ($overrideError in @($projectMerge.Errors)) {
				Write-LogError "$([System.IO.Path]::GetFileName($LayoutPath)) => $overrideError"
			}
			if (@($projectMerge.Applied).Count -gt 0) {
				Write-LogDebug "Layout variant for project(s) [$($Project -join ', ')] => ProjectOverrides [$(@($projectMerge.Applied) -join '], [')]" -Style Success
			}
			$config = $projectMerge.Config
		}
		$layoutConfigToApply = $config.Layout

		# Cover every attached monitor, not just the ones this layout file defines. Apply-FancyZones
		# iterates the Monitors section, so a monitor the file omits is never visited and keeps
		# whatever zone layout it already had. This runs for EVERY workspace: it used to sit inside
		# the SimpleLayoutWorkspaces branch below, which made Fullscreen and Empty the only
		# workspaces that adapted to a newly attached display. Only zone layouts are cloned - an
		# auto-added monitor gets no window assignments, so nothing moves onto it.
		$autoExtendedMonitors = @(Expand-LayoutMonitorCoverage -Config $config -MonitorInfo $cachedMonitorInfo)
		if ($autoExtendedMonitors.Count -gt 0) {
			Write-LogDebug "  Auto-added monitor(s) [$($autoExtendedMonitors -join ', ')] to layout config" -Style Warning
		}

		# Validate the FancyZones configuration quartet (custom-layouts.json,
		# ZoneNameMappings, LayoutNumbers, layout-hotkeys.json) before any desktop or
		# window work. Arbitrary layouts/zones/spacing are supported, so drift between
		# those files is now the main way an open can misplace windows or apply the
		# wrong layout. Errors touching a layout THIS workspace references - or global
		# errors such as a hotkey/uuid mismatch, which make Apply-FancyZones apply the
		# wrong layout everywhere - abort the open; everything else already logged as
		# a warning by the validator and the open proceeds.
		$fancyZonesValidation = Test-FancyZonesConfiguration
		if (-not $fancyZonesValidation.Valid) {
			$workspaceLayoutNames = @()
			if ($config.Monitors) {
				foreach ($monitorConfig in $config.Monitors.Values) {
					if ($monitorConfig.VirtualDesktopLayouts) {
						$workspaceLayoutNames += @($monitorConfig.VirtualDesktopLayouts.Values)
					}
				}
			}
			if ($config.Layout) {
				$workspaceLayoutNames += @($config.Layout | ForEach-Object { $_.Layout } | Where-Object { $_ })
			}
			$workspaceLayoutNames = @($workspaceLayoutNames | Select-Object -Unique)

			$blockingErrors = @($fancyZonesValidation.Errors | Where-Object {
					(-not $_.Layout) -or ($workspaceLayoutNames -contains $_.Layout)
				})

			if ($blockingErrors.Count -gt 0) {
				if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard); $spinner = $null }
				Write-LogError "FancyZones configuration has $($blockingErrors.Count) error(s) affecting this workspace (see above) - aborting layout. Run Test-FancyZonesConfiguration after fixing."
				return
			}
		}

		# Read the persisted snapshot (CurrentLayout.txt) for this workspace, if any, and turn
		# its window records into a desktop|monitor|zone => recorded-window map. Set-WindowLayouts
		# uses it only as a tiebreaker so identically-named windows (e.g. several "Browser"
		# entries) return to the same zones across reopens. A missing/stale snapshot yields no
		# map and changes nothing.
		$pinnedHandleMap = $null
		if ($layoutNameToUse -and $layoutsDir) {
			$persistedSection = Get-CurrentLayout -LayoutsDir $layoutsDir -Workspace $layoutNameToUse
			if ($persistedSection -and $persistedSection.Windows) {
				$pinnedHandleMap = @{}
				foreach ($recordedWindow in $persistedSection.Windows) {
					if ($null -eq $recordedWindow) { continue }
					# One record per layout entry: the slot is the entry's ordinal among the entries of
					# that desktop, monitor and zone (records written before slots existed are slot 1).
					$recordedSlot = if ($recordedWindow.Slot) { [int]$recordedWindow.Slot } else { 1 }
					$zoneKey = "$($recordedWindow.Desktop)|$($recordedWindow.Monitor)|$($recordedWindow.Zone)|$recordedSlot"
					$pinnedHandleMap[$zoneKey] = @{
						Handle      = $recordedWindow.Handle
						ProcessId   = $recordedWindow.ProcessId
						ProcessName = $recordedWindow.ProcessName
					}
				}
			}
		}

		if ($windowOnlyRetryActive -and (Test-LogVerbose)) {
			Write-LogDebug "Window-Only Retry Mode: preserving virtual desktops, reapplying FancyZones"
		}

		# Window-only retry applies the FULL layout config: verification can fail for several
		# windows, so filtering the retry to a single recorded failure would strand the others
		# and verify only the filtered subset.
		# Idempotent skips keep the full pass cheap (already-correct windows are
		# position-checked and left alone). The recorded markers are diagnostics.
		if ($windowOnlyRetryActive -and ($windowOnlyRetryTitle -or $windowOnlyRetryProcess)) {
			Write-LogDebug " Window-only retry trigger => [$(@($windowOnlyRetryProcess, $windowOnlyRetryTitle) | Where-Object { $_ } | Select-Object -First 1)] (applying full layout config)" -Style Warning
		}

		$simpleLayoutWorkspaces = @(Get-ConfigSetting -Path 'SimpleLayoutWorkspaces' -Default @())

		# Everything up to here - RPC probe, layout file, validation, snapshot read - is preamble.
		& $recordPhase 'Preamble'

		# Documented boundary: simple layouts (Fullscreen/Empty) deliberately ignore
		# ProtectedWindowHandles. They are global-by-design gestures - fullscreen every window
		# on every desktop, replace CurrentLayout.txt whole - and scoping them would change
		# what the gesture means.
		if ($PrepareOnly -and $simpleLayoutWorkspaces -contains $layoutNameToUse) {
			# A simple layout applies its zone grids and places its windows in one pass; there is
			# nothing to pull ahead of the launch actions.
			if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard); $spinner = $null }
			Write-LogDebug " Simple layout [$layoutNameToUse] - nothing to prepare ahead of the launch actions" -Style Warning
			$phaseState.Outcome = 'Prepared'
			return
		}

		if ($simpleLayoutWorkspaces -contains $layoutNameToUse) {
			# Capture where every window sits BEFORE the zone grids are (re)applied. Applying a
			# changed zone set can make FancyZones itself relocate remembered windows across
			# monitors (its "move windows on zone-set change" behavior consults
			# app-zone-history) - seen after Reset-Windows gathers everything onto one monitor
			# while the history still records zones on another. "Fullscreen wherever the window
			# is" means wherever it was when the workspace was INVOKED, so the placement pass
			# below resolves each window's monitor from this snapshot, not from wherever the
			# layout application left it.
			$preApplyWindowRects = @{}
			if ($layoutNameToUse -ne 'Empty') {
				foreach ($preWin in @(Get-WindowHandle -ErrorAction SilentlyContinue)) {
					$preApplyWindowRects[$preWin.Handle] = [PSCustomObject]@{
						Left   = $preWin.Left
						Top    = $preWin.Top
						Width  = $preWin.Width
						Height = $preWin.Height
					}
				}
			}

			if ($config.Monitors) {
				# Monitor coverage was already extended for every workspace right after the layout
				# file was loaded (Expand-LayoutMonitorCoverage), so all attached monitors are
				# present in $config.Monitors by this point.
				#
				# Simple layouts typically only define VirtualDesktopLayouts for desktop 1.
				# Expand VirtualDesktopLayouts to cover ALL existing virtual desktops so
				# Apply-FancyZones applies the layout everywhere, not just on desktop 1.
				$existingDesktopCount = Get-VirtualDesktopCount

				if ($existingDesktopCount -gt 1) {
					foreach ($monitorKey in @($config.Monitors.Keys)) {
						$monitor = $config.Monitors[$monitorKey]
						if ($monitor.VirtualDesktopLayouts -and $monitor.VirtualDesktopLayouts.ContainsKey(1)) {
							$baseLayout = $monitor.VirtualDesktopLayouts[1]
							for ($d = 2; $d -le $existingDesktopCount; $d++) {
								if (-not $monitor.VirtualDesktopLayouts.ContainsKey($d)) {
									$monitor.VirtualDesktopLayouts[$d] = $baseLayout
								}
							}
						}
					}

					Write-LogDebug " Expanded simple layout to all $existingDesktopCount virtual desktop(s)"
				}

				$null = Apply-FancyZones -MonitorConfig $config.Monitors -MonitorInfo $cachedMonitorInfo
				Write-LogDebug "=> $layoutNameToUse layout applied successfully!" -Style Success
			}
			else {
				Write-LogDebug " No Monitor configuration found for $layoutNameToUse layout!" -Style Warning
			}
			& $recordPhase 'FancyZones'

			if ($layoutNameToUse -ne 'Empty') {
				# Phase 2: place every window into its monitor's fullscreen zone. The zone grid
				# was just applied above; windows are placed DIRECTLY at each monitor's single
				# zone rect (Invoke-SingleZoneWindowPlacement) instead of being snapped with
				# Win+Up. FancyZones' Win+Arrow is a RELATIVE move and a single-zone layout has
				# no neighbouring zone to resolve to: with moveWindowAcrossMonitors enabled it
				# throws an already-recognised window to the OTHER monitor's zone, and on one
				# monitor it no-ops - the exact mechanics that jumbled fullscreen opens. Direct
				# SetWindowPos placement is verified per window (Wait-WindowRect) and works on
				# windows parked on INVISIBLE desktops, so the desktop-switching loop, the focus
				# stealing, and the repeated re-snap of windows whose desktop could not be
				# resolved (the old "-1 bucket") are all gone with it. The trade-off is that
				# these windows are NOT registered with FancyZones (no zone assignment, no
				# app-zone-history entry) - registering requires FancyZones' own keyboard or
				# drag path, which only works on the visible desktop; the workspace flow
				# (Snap-AllWindows) uses Invoke-SingleZoneWindowSnap for exactly that, but this
				# path keeps the no-switching speed by design.
				#
				# Each monitor's zone rect is computed once from the base (desktop 1) layout -
				# the expansion above clones that same layout to every desktop, so the rect is
				# desktop-independent.
				$simpleMonitorSpecs = Get-MonitorSpecs -MonitorInfo $cachedMonitorInfo
				$monitorZoneRects = [System.Collections.Generic.List[object]]::new()
				$allMonitorsSingleZone = $true

				foreach ($monitorKey in @($config.Monitors.Keys)) {
					$monitorEntry = $config.Monitors[$monitorKey]
					$baseLayoutName = $null
					if ($monitorEntry.VirtualDesktopLayouts -and $monitorEntry.VirtualDesktopLayouts.ContainsKey(1)) {
						$baseLayoutName = $monitorEntry.VirtualDesktopLayouts[1]
					}
					elseif ($monitorEntry.Layout) {
						$baseLayoutName = $monitorEntry.Layout
					}

					$monitorSpec = $simpleMonitorSpecs.($monitorKey)
					if (-not $baseLayoutName -or -not $monitorSpec) {
						continue
					}

					# Zone geometry uses the WORK AREA, same as Set-WindowLayouts - FancyZones
					# lays zones over the work area, not the full bounds.
					$workX = if ($null -ne $monitorSpec.WorkX) { $monitorSpec.WorkX } else { $monitorSpec.X }
					$workY = if ($null -ne $monitorSpec.WorkY) { $monitorSpec.WorkY } else { $monitorSpec.Y }
					$workWidth = if ($monitorSpec.WorkWidth) { $monitorSpec.WorkWidth } else { $monitorSpec.Width }
					$workHeight = if ($monitorSpec.WorkHeight) { $monitorSpec.WorkHeight } else { $monitorSpec.Height }

					$monitorZones = @(Get-FancyZoneCoordinates -LayoutName $baseLayoutName -MonitorX $workX -MonitorY $workY -MonitorWidth $workWidth -MonitorHeight $workHeight)
					if ($monitorZones.Count -eq 1) {
						# Full bounds for window-to-monitor matching (a window's center can sit
						# in the taskbar strip that the work area excludes).
						$monitorZoneRects.Add([PSCustomObject]@{
								Label  = $monitorKey
								Left   = $monitorSpec.X
								Top    = $monitorSpec.Y
								Right  = $monitorSpec.X + $monitorSpec.Width
								Bottom = $monitorSpec.Y + $monitorSpec.Height
								Zone   = $monitorZones[0]
							})
					}
					else {
						$allMonitorsSingleZone = $false
					}
				}

				if ($allMonitorsSingleZone -and $monitorZoneRects.Count -gt 0) {
					$placedCount = 0
					$skippedCount = 0
					$failedPlacements = [System.Collections.Generic.List[string]]::new()

					foreach ($win in @(Get-WindowHandle -ErrorAction SilentlyContinue)) {
						# Same shell-window exclusions as Snap-AllWindows -All.
						if ($win.Title -match '^(Program Manager|Windows Input Experience|TextInputHost|Search|Start|Action center)$') {
							continue
						}

						# Resolve the window's monitor from its center point, preferring the
						# pre-apply snapshot: FancyZones may have relocated the window while the
						# zone grids were applied above, and the window belongs fullscreen on the
						# monitor it sat on when the workspace was invoked. A minimized window
						# reports an off-screen rect (around -32000) in both readings, so restore
						# it once - the way the old foreground-based snap implicitly did - and
						# re-read its live position.
						$winLeft = $win.Left
						$winTop = $win.Top
						$winWidth = $win.Width
						$winHeight = $win.Height

						$preApplyRect = $preApplyWindowRects[$win.Handle]
						if ($preApplyRect) {
							$winLeft = $preApplyRect.Left
							$winTop = $preApplyRect.Top
							$winWidth = $preApplyRect.Width
							$winHeight = $preApplyRect.Height
						}

						$targetMonitorZone = $null

						for ($resolveAttempt = 1; $resolveAttempt -le 2 -and -not $targetMonitorZone; $resolveAttempt++) {
							$centerX = $winLeft + ($winWidth / 2)
							$centerY = $winTop + ($winHeight / 2)
							$targetMonitorZone = $monitorZoneRects | Where-Object {
								$centerX -ge $_.Left -and $centerX -le $_.Right -and
								$centerY -ge $_.Top -and $centerY -le $_.Bottom
							} | Select-Object -First 1

							if (-not $targetMonitorZone -and $resolveAttempt -eq 1) {
								[void][WindowModule.Native]::ShowWindow($win.Handle, [WindowModule.Native]::SW_RESTORE)
								Start-Sleep -Milliseconds $script:WindowModuleDelays.WindowRestoreMs
								$restoredRect = New-Object WindowModule.RECT
								if ([WindowModule.Native]::GetWindowRect($win.Handle, [ref]$restoredRect)) {
									$winLeft = $restoredRect.Left
									$winTop = $restoredRect.Top
									$winWidth = $restoredRect.Right - $restoredRect.Left
									$winHeight = $restoredRect.Bottom - $restoredRect.Top
								}
								else {
									break
								}
							}
						}

						if (-not $targetMonitorZone) {
							$skippedCount++
							Write-LogDebug "  ⚠ Could not resolve a monitor for [$($win.Title)] - skipping" -Style Warning
							continue
						}

						$placement = Invoke-SingleZoneWindowPlacement -WindowHandle $win.Handle `
							-TargetX $targetMonitorZone.Zone.X -TargetY $targetMonitorZone.Zone.Y `
							-TargetWidth $targetMonitorZone.Zone.Width -TargetHeight $targetMonitorZone.Zone.Height `
							-WindowTitle $win.Title

						if ($placement.Verified) {
							$placedCount++
							Write-LogDebug "     ✓ Placed [$($win.Title)] => $($targetMonitorZone.Label) fullscreen zone" -Style Success
						}
						else {
							$failedPlacements.Add($win.Title)
							Write-LogDebug "     ✗ Placement unverified for [$($win.Title)] (expected $($targetMonitorZone.Zone.X), $($targetMonitorZone.Zone.Y) $($targetMonitorZone.Zone.Width)x$($targetMonitorZone.Zone.Height))" -Style Error
						}
					}

					if ($failedPlacements.Count -gt 0) {
						Write-LogWarning "Placed [$placedCount] window(s) fullscreen, but [$($failedPlacements.Count)] failed:"
						foreach ($failedTitle in $failedPlacements) {
							Write-LogError "   $failedTitle" -NoLeadingNewline
						}
					}
					else {
						Write-LogDebug "=> Placed [$placedCount] window(s) fullscreen ([$skippedCount] skipped)!" -Style Success
					}
				}
				else {
					# Legacy per-desktop keyboard snap, kept only for a simple layout whose grid
					# is NOT single-zone (none ship today - Fullscreen is single-zone and Empty
					# never reaches here). Snapping needs the window focusable on the active
					# desktop, hence the switch per desktop; windows whose desktop cannot be
					# resolved go in the -1 bucket and are offered on every pass.
					$desktopCount = Get-VirtualDesktopCount

					if ($desktopCount -gt 1) {
						$windowsByDesktopIndex = @{}
						foreach ($win in @(Get-WindowHandle -ErrorAction SilentlyContinue)) {
							$winDesktopIndex = Get-WindowDesktopIndex -WindowHandle $win.Handle
							if (-not $windowsByDesktopIndex.ContainsKey($winDesktopIndex)) {
								$windowsByDesktopIndex[$winDesktopIndex] = [System.Collections.Generic.List[IntPtr]]::new()
							}
							$windowsByDesktopIndex[$winDesktopIndex].Add($win.Handle)
						}

						for ($d = 0; $d -lt $desktopCount; $d++) {
							$desktopHandles = [System.Collections.Generic.List[IntPtr]]::new()
							if ($windowsByDesktopIndex.ContainsKey($d)) {
								$desktopHandles.AddRange($windowsByDesktopIndex[$d])
							}
							if ($windowsByDesktopIndex.ContainsKey(-1)) {
								$desktopHandles.AddRange($windowsByDesktopIndex[-1])
							}

							if ($desktopHandles.Count -eq 0) {
								Write-LogDebug " Desktop [$($d + 1)] has no windows to snap - skipping switch"
								continue
							}

							Write-LogDebug " Switching to Desktop [$($d + 1)] for snapping..."
							if (-not (Switch-VirtualDesktop -Index $d)) {
								Start-Sleep -Milliseconds 25
							}
							$null = Snap-AllWindows -All -WindowHandles $desktopHandles.ToArray() -SnapDelayMs $SnapDelayMs
						}
						# Return to desktop 1
						[void](Switch-VirtualDesktop -Index 0)
					}
					else {
						$null = Snap-AllWindows -All -SnapDelayMs $SnapDelayMs
					}
				}
			}

			& $recordPhase 'Position'

			if ($spinner) {
				Loading-Spinner -Stop -Spinner $spinner -Completed
				$spinner = $null
			}

			# Simple layouts (e.g. Fullscreen) have no per-zone window placement, but still
			# record the virtual desktop count and the FancyZones layout applied to each
			# desktop/monitor (Windows left empty).
			if ($layoutNameToUse -and $layoutsDir -and $config.Monitors) {
				$simpleDesktopCount = if ($existingDesktopCount -and $existingDesktopCount -gt 0) { $existingDesktopCount } else { 1 }
				Save-CurrentLayout -Workspace $layoutNameToUse -LayoutsDir $layoutsDir -MachineType $machineType `
					-DesktopOffset $DesktopOffset -Alongside:$Alongside -DesktopCount $simpleDesktopCount `
					-LayoutConfig $config.Layout -MonitorConfig $config.Monitors -WindowStates @()
			}

			Write-LogSuccess "Workspace layout applied successfully!"

			Visualize-Layouts -LayoutPath $LayoutPath

			& $recordPhase 'Save'
			$phaseState.Outcome = 'Applied'
			return
		}

		if (-not $config.Layout) {
			if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard); $spinner = $null }
			Write-LogError "Invalid layout configuration => [Layout] property not found!"
			return
		}

		# Calculate required virtual desktops from Monitors configuration
		# VirtualDesktopLayouts keys are 1-based, so max key equals the count
		$requiredVirtualDesktops = 1
		if ($config.Monitors) {
			foreach ($monitorEntry in $config.Monitors.GetEnumerator()) {
				$monitorConfig = $monitorEntry.Value
				if ($monitorConfig.VirtualDesktopLayouts) {
					# With 1-based keys, the maximum key value equals the desktop count
					$maxDesktopIndex = ($monitorConfig.VirtualDesktopLayouts.Keys | Measure-Object -Maximum).Maximum
					$desktopCount = $maxDesktopIndex  # 1-based: max key IS the count
					if ($desktopCount -gt $requiredVirtualDesktops) {
						$requiredVirtualDesktops = $desktopCount
					}
				}
			}
		}

		# Pause the live "Applying layout" spinner across the virtual-desktop and FancyZones
		# reconfiguration. These sub-steps (Remove-VirtualDesktops, Ensure-VirtualDesktops,
		# Apply-FancyZones) print their own section titles/summaries, which would otherwise be
		# clobbered and interleaved by the spinner's background timer (it rewrites its line via
		# carriage returns on a separate thread). Pause erases the spinner line and suspends the
		# timer so this output lands cleanly; Resume re-draws the spinner afterwards.
		if ($spinner) { Loading-Spinner -Pause }

		if (-not $windowOnlyRetryActive) {
			# When using alongside mode, we're adding a new workspace next to existing desktops
			# Don't reset existing desktops, just ensure we have enough total desktops
			# totalRequired = DesktopOffset + requiredVirtualDesktops
			$totalRequiredDesktops = $requiredVirtualDesktops + $DesktopOffset

			# Check current virtual desktop count and only reset if necessary
			$currentDesktopCount = Get-VirtualDesktopCount

			if ($Alongside) {
				# Alongside mode: Don't remove existing desktops, only add more if needed

				Write-LogDebug "=> Opening workspace alongside$(if ($DesktopOffset -gt 0) { " with offset => [+$DesktopOffset]" })"
				Write-LogDebug " Workspace requires $requiredVirtualDesktops desktop(s)" -Style Step
				Write-LogDebug " Total desktops needed: [$totalRequiredDesktops] (current => $currentDesktopCount)" -Style Step

				if ($currentDesktopCount -lt $totalRequiredDesktops) {
					Write-LogDebug "=> Creating $($totalRequiredDesktops - $currentDesktopCount) additional desktop(s)..." -Style Warning
					$vdResult = Ensure-VirtualDesktops -Count $totalRequiredDesktops
					if (-not $vdResult) {
						throw "Failed to create required virtual desktops (RPC server may be unavailable)"
					}
				}
				else {
					Write-LogDebug "=> Sufficient desktops already exist ($currentDesktopCount >= $totalRequiredDesktops)" -Style Success
				}
			}
			else {
				# The resize target starts at what THIS layout needs, but a preserved alongside
				# workspace's desktops raise the floor: Ensure-VirtualDesktops removes desktops
				# from the RIGHT, which is exactly where an alongside workspace lives, so
				# shrinking to the layout's own count would delete it. The floor is resolved
				# LIVE from where the protected windows stand (desktop indexes shift and stored
				# ones go stale - same rule as Close-Workspace).
				$targetDesktopCount = $requiredVirtualDesktops
				if ($hasProtectedWindows) {
					$protectedFloor = 0
					$anyProtectedResolved = $false
					$overlappingProtected = 0

					foreach ($protectedHandle in $ProtectedWindowHandles) {
						$protectedIndex = Get-WindowDesktopIndex -WindowHandle $protectedHandle
						if ($protectedIndex -lt 0) { continue }

						$anyProtectedResolved = $true
						if (($protectedIndex + 1) -gt $protectedFloor) { $protectedFloor = $protectedIndex + 1 }

						# A protected window INSIDE this layout's own desktop range cannot be
						# protected by desktop arithmetic - the layout pass works those desktops.
						# Its window is still exempt from moving/counting, but the collision is
						# worth a warning: the workspaces are overlapping.
						if ($protectedIndex -lt $requiredVirtualDesktops) { $overlappingProtected++ }
					}

					if ($overlappingProtected -gt 0) {
						Write-LogWarning "$overlappingProtected preserved alongside window(s) sit inside this layout's desktop range (desktops 1-$requiredVirtualDesktops) - the workspaces overlap"
					}

					if ($anyProtectedResolved) {
						$targetDesktopCount = [Math]::Max($requiredVirtualDesktops, $protectedFloor)
					}
					else {
						# Protected windows exist but none resolved to a desktop (enumeration
						# hiccup). Shrinking on unknown occupancy could delete the alongside
						# workspace - never shrink; growing to the layout's need is still safe.
						$targetDesktopCount = [Math]::Max($requiredVirtualDesktops, $currentDesktopCount)
					}

					if ($targetDesktopCount -gt $requiredVirtualDesktops) {
						Write-LogDebug "=> Preserving alongside desktops - keeping $targetDesktopCount desktop(s) instead of shrinking to $requiredVirtualDesktops" -Style Success
					}
				}

				if ($currentDesktopCount -eq $targetDesktopCount) {
					Write-LogDebug "=> Virtual desktop count already matches required count ($targetDesktopCount) - skipping reset" -Style Success
				}
				else {
					Write-LogDebug "=> Virtual desktop count mismatch (current: $currentDesktopCount, required: $targetDesktopCount) - resizing to required count" -Style Warning

					# Delta resize: Ensure-VirtualDesktops grows AND shrinks. The previous
					# Remove-all-then-recreate pair collapsed to one desktop first, so going
					# 2->3 desktops paid one removal plus two creates (each a COM roundtrip
					# with settle sleeps) plus gratuitous desktop churn, instead of one create.
					$vdResult = Ensure-VirtualDesktops -Count $targetDesktopCount
					if (-not $vdResult) {
						throw "Failed to resize virtual desktops to required count (RPC server may be unavailable)"
					}
				}
			}

		}
		else {
			# A window-only retry keeps the desktops the escalating run left behind - as long as
			# they are still there. The marker outlives the run that wrote it (a 10-minute
			# User-scope mirror, consumed by the next open of ANY workspace - see
			# Get-WorkspaceRerunMirror), so the open that honors it can follow a Kill-All or
			# Reset-Windows that collapsed the desktops to one. Skipping the desktops then made
			# every move fail "out of range", the run escalated again, and each rerun started
			# from the same single desktop. The missing desktops are created here; nothing is ever
			# removed (shrinking could delete an alongside workspace), and a count that already
			# covers the layout is left exactly as it is. The zone layouts are force-reapplied
			# below in any case.
			$totalRequiredDesktops = $requiredVirtualDesktops + $DesktopOffset
			$currentDesktopCount = Get-VirtualDesktopCount
			if ($currentDesktopCount -lt $totalRequiredDesktops) {
				Write-LogWarning "Window-only retry found $currentDesktopCount virtual desktop(s) but the layout needs $totalRequiredDesktops - creating the missing one(s)"
				$vdResult = Ensure-VirtualDesktops -Count $totalRequiredDesktops
				if (-not $vdResult) {
					throw "Failed to create the virtual desktops the window-only retry needs (RPC server may be unavailable)"
				}
			}
			elseif (Test-LogVerbose) {
				Write-LogDebug "Window-only retry active - keeping the $currentDesktopCount existing virtual desktop(s)" -Style Warning
			}
		}
		& $recordPhase 'Desktops'

		if ($config.Monitors) {
			if ($windowOnlyRetryActive -and (Test-LogVerbose)) {
				Write-LogDebug "Window-only retry active - force-reapplying FancyZones monitor layout"
			}

			# Always reapply per-desktop FancyZones (including reruns) so snapped zones are refreshed
			# while still preserving any already-created virtual desktops.
			#
			# A window-only rerun exists only because the previous run could not get windows into
			# their zones, and the usual cause is a wrong LIVE zone grid. Reapplying idempotently
			# there is worse than useless: the check reads applied-layouts.json, which still claims
			# the correct layout, so every monitor is skipped and the rerun snaps into the very same
			# broken grid. -Force re-sends the shortcuts unconditionally on that path.
			$null = Apply-FancyZones -MonitorConfig $config.Monitors -MonitorInfo $cachedMonitorInfo `
				-DesktopOffset $DesktopOffset -DesktopCount $requiredVirtualDesktops -Force:$windowOnlyRetryActive
		}
		elseif ($windowOnlyRetryActive -and (Test-LogVerbose)) {
			Write-LogDebug "Window-only retry active - no monitor config found to reapply FancyZones" -Style Warning
		}

		& $recordPhase 'FancyZones'

		# -PrepareOnly ends here. Everything above depends on no window at all; everything below
		# needs the launched applications. Open-Workspace runs this half before its launch actions
		# and the whole function after them, where the desktop count already matches and the
		# zone layouts are already in the file, so both phases collapse to their checks.
		if ($PrepareOnly) {
			if ($spinner) {
				Loading-Spinner -Resume
				Loading-Spinner -Stop -Spinner $spinner -Completed
				$spinner = $null
			}
			Write-LogDebug "=> Layout prepared: virtual desktops and FancyZones zone layouts are in place ahead of the launch actions" -Style Success
			$phaseState.Outcome = 'Prepared'
			return
		}

		# Reconfiguration sub-steps have finished printing their output - bring the spinner back.
		if ($spinner) { Loading-Spinner -Resume }

		# Recovery action run before the retry. A snap/verification failure almost never
		# means "the window refused to move" - it means the zone grid the snap targeted was
		# wrong: FancyZones dead, crash-looping, or holding a stale in-memory grid. Re-running
		# position -> snap -> verify against that same grid can never succeed, which is why
		# the liveness-only check this replaces recovered nothing:
		#   - a bare Start-FancyZones caches a successful readiness pass for 10s, so
		#     back-to-back retries got a cached $true and did literally nothing, and
		#   - even a real pass only proves the PROCESS is healthy, never that the workspace's
		#     zone grid is applied.
		# -ForceRestart invalidates that cache and rebuilds the process; the re-apply then has
		# to be forced too, because a restarted FancyZones reloads applied-layouts.json without
		# re-asserting the live grid, and that same JSON is what the idempotency check reads -
		# so an unforced re-apply reports "Already Applied" everywhere and sends nothing.
		#
		# This costs a PowerToys restart plus a zone re-apply per retry (the file pass makes the
		# re-apply cheap). That is deliberate: the alternative it exists to prevent is a 15-45s
		# terminal respawn.
		#
		# Defined here, before the wait, because it is also handed to Snap-AllWindows as
		# -ZoneReset (a window that exhausts its snap attempts resets the grid and retries
		# in-pass) and to the per-desktop passes that run DURING the wait. It reads what it
		# needs from $resetFancyZonesContext rather than from this function's variables by
		# name: Snap-AllWindows invokes it from its own scope, where $DesktopOffset is a
		# parameter of its own (always 0 in the workspace flow) and would shadow this
		# function's real offset under dynamic scoping - an alongside workspace would then
		# re-apply its zone layouts to the wrong desktops. A uniquely named hashtable has no
		# such shadow anywhere on the call chain. (Not a closure: GetNewClosure() binds the
		# block to its own module scope, where the test harness's mocks are invisible and
		# command lookup skips the caller's scope entirely.)
		$resetFancyZonesContext = @{
			MonitorConfig = $config.Monitors
			MonitorInfo   = $cachedMonitorInfo
			DesktopOffset = $DesktopOffset
			DesktopCount  = $requiredVirtualDesktops
			ResetCount    = 0
		}
		$resetFancyZonesState = {
			param([string]$Reason)

			$resetFancyZonesContext.ResetCount++
			Write-LogWarning "   Resetting FancyZones ($Reason)..." -NoLeadingNewline

			try {
				$null = Start-FancyZones -ForceRestart -MaxWaitSeconds 20 -ErrorAction Stop
			}
			catch {
				Write-LogWarning "   Failed to force-restart FancyZones: $($_.Exception.Message)" -NoLeadingNewline
			}

			if (-not $resetFancyZonesContext.MonitorConfig) {
				Write-LogWarning "   No monitor configuration - zone grids could not be re-applied" -NoLeadingNewline
				return
			}

			try {
				$null = Apply-FancyZones -MonitorConfig $resetFancyZonesContext.MonitorConfig -MonitorInfo $resetFancyZonesContext.MonitorInfo `
					-DesktopOffset $resetFancyZonesContext.DesktopOffset -DesktopCount $resetFancyZonesContext.DesktopCount -Force
			}
			catch {
				Write-LogWarning "   Failed to re-apply FancyZones zone layouts: $($_.Exception.Message)" -NoLeadingNewline
			}
		}

		# What the snap passes get as -ZoneReset: the reset above, once per open. Every per-desktop
		# pass and the main one share it, and a pass that is told $false records its window and stops.
		$resetFancyZonesOnce = {
			param([string]$Reason)

			if ($resetFancyZonesContext.ResetCount -gt 0) { return $false }
			[void](& $resetFancyZonesState $Reason)
			return $true
		}

		# Use pre-captured existing windows if provided (from Open-Workspace)
		# Otherwise capture them now (for standalone calls to Set-WorkspaceWindowLayout)
		if ($PreCapturedExistingWindows) {
			$existingWindowHandles = $PreCapturedExistingWindows
		}
		else {
			$existingWindows = Get-WindowHandle -ErrorAction SilentlyContinue
			$existingWindowHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			if ($existingWindows) {
				foreach ($window in $existingWindows) {
					[void]$existingWindowHandles.Add($window.Handle)
				}
			}
		}

		Write-LogDebug " Captured $($existingWindowHandles.Count) existing window handle(s)"

		# The one object that says which windows this open may claim: the pre-open capture (off
		# limits in alongside mode, fair game otherwise), the protected windows of live alongside
		# workspaces, the pinned zone map from the last run, and - filled in by the per-desktop
		# passes below as the open progresses - the windows already placed and snapped. The wait,
		# the early move and every layout pass read their rules from it.
		$claims = New-WindowClaimSet -Existing $existingWindowHandles -SkipExisting:$Alongside -Protected $ProtectedWindowHandles -PinnedMap $pinnedHandleMap

		# Use consolidated native types from WindowNative.cs (loaded in Window.psm1)
		# WindowModule.Native provides: SetForegroundWindow(), etc.

		$windowStates = @{}

		# --- Per-desktop pipelining: position and snap a desktop as soon as its windows are stable ---
		# The wait ends when the SLOWEST window of the whole workspace has been stable for a
		# second; every other window has been sitting stable for seconds by then, and the whole
		# position and snap cost used to be paid after that. Wait-ForWorkspaceWindows now reports
		# each desktop whose entries are all stable while others still load, and this callback
		# positions, resizes and snaps that desktop right away - the whole layout handed to
		# Set-WindowLayouts so duplicate keys are counted across desktops, only that desktop's
		# entries processed (-DesktopNumbers), claims restricted to windows the wait has confirmed
		# stable ANYWHERE so far (the claim set's Candidates: a window still loading is never
		# claimed), appended to the one tracking set the whole open shares
		# (-KeepPositionedWindows), snapped for that desktop alone. The tail after the wait
		# finishes every ENTRY the per-desktop passes did not place - not every desktop they did
		# not reach: an entry can come back Not Found in its desktop's pass (its window not yet
		# stable, or matched to another entry) and is then simply placed after the wait, as it
		# always was. Verification stays global and the in-process retry runs the full layout.
		# The phase clock books the callback's own time under Position and Snap, not Wait.
		$workspaceLayoutPipelining = Get-ConfigSetting -Path 'WorkspaceLayoutPipelining'
		$pipeliningEnabled = ($null -eq $workspaceLayoutPipelining -or [bool]$workspaceLayoutPipelining)
		$usePipelining = $pipeliningEnabled -and -not $windowOnlyRetryActive -and -not $DisableAutoWait -and $requiredVirtualDesktops -gt 1
		if (-not $pipeliningEnabled -and (Test-LogVerbose)) {
			Write-LogDebug "Per-desktop pipelining disabled by configuration (WorkspaceLayoutPipelining) - positioning after the wait" -Style Warning
		}

		# The shared state of this layout pass: the inputs the per-desktop passes lay out with and
		# the live tallies they fill in during the wait (placed results, entry keys, snap failures,
		# finished desktops), which the tail after the wait finishes. The wait's two callbacks are
		# thin adapters onto the named functions that take it. Every input is known here: the
		# layout to apply, the monitor cache, the desktop count, the FancyZones reset and the
		# phase clock were all resolved before the pre-open capture above.
		$pipeline = New-WorkspaceLayoutPipelineState -LayoutConfig $layoutConfigToApply -Claims $claims -MonitorInfo $cachedMonitorInfo -MonitorConfig $config.Monitors `
			-DesktopOffset $DesktopOffset -DesktopCount $requiredVirtualDesktops -Alongside:$Alongside -ZoneReset $resetFancyZonesOnce -RecordPhase $recordPhase -SpinnerActive:([bool]$spinner)

		# One open, one tracking set. Every layout pass of this open appends to it
		# (-KeepPositionedWindows) - the per-desktop passes fire from inside the wait, at a moment
		# no single pass can call "the first" - so the reset belongs here, to the open, and runs
		# before any of them. Without it the set still holds what the PREVIOUS open in this process
		# tracked: Snap-AllWindows re-resolves those dead handles by title and snaps this
		# workspace's windows to the other workspace's coordinates against the wrong zone grid,
		# burning six attempts and a FancyZones restart each before recording a failure.
		Initialize-PositionedWindowTracking

		# Callback fired by Wait-ForWorkspaceWindows as each window first becomes individually stable.
		# Immediately moves the window to its configured virtual desktop so desktop relocation
		# overlaps with the remaining windows still loading, rather than waiting until all are ready.
		$onWindowStableCallback = {
			param($layoutEntry, $window)
			Move-StableWindowEarly -Pipeline $pipeline -LayoutEntry $layoutEntry -Window $window
		}

		# Callback fired by Wait-ForWorkspaceWindows for each desktop whose entries are all stable
		# while others still load: positions, resizes and snaps that desktop right away.
		$onDesktopReadyCallback = {
			param($readyDesktopNumber, $readyEntries, $stableWindowHandles, $abandonedSoFar)
			Invoke-ReadyDesktopPass -Pipeline $pipeline -ReadyDesktopNumber $readyDesktopNumber -ReadyEntries $readyEntries -StableWindowHandles $stableWindowHandles -AbandonedEntries $abandonedSoFar
		}

		# Entries the wait abandoned (no window ever, no live process): the layout pass gives
		# them one search instead of the 0.5 s + 1 s retry ladder.
		$waitAbandonedEntries = @()

		if ($DisableAutoWait -or $windowOnlyRetryActive) {
			if (Test-LogVerbose) {
				if ($windowOnlyRetryActive) {
					Write-LogDebug "Window-only retry mode - skipping auto-wait" -Style Warning
				}
				else {
					Write-LogDebug "Auto-wait disabled - proceeding immediately!" -Style Error
				}
			}
		}
		else {
			# Wait trims come from the claim set. Windows that pre-existed the open have nothing to
			# stabilize: in plain mode they count as stable on first sight (WaitPreExisting); in
			# alongside mode they belong to another workspace and never match an entry (the layout
			# pass refuses them anyway - waiting a second for one only to refuse it wasted the
			# second and hid a real shortfall), and a protected window is never matched in plain
			# mode for the same reason (WaitExcluded). Windows the launch actions created get no
			# credit for the time they were visible before the wait started: an application's
			# first window can be replaced seconds after launch (VS Code), and the stability floor
			# is what catches that.
			$waitParams = @{
				LayoutConfig   = $config.Layout
				TimeoutSeconds = $TimeoutSeconds
				OnWindowStable = $onWindowStableCallback
				Claims         = $claims
			}
			if ($usePipelining) {
				$waitParams["OnDesktopReady"] = $onDesktopReadyCallback
			}
			$waitResult = Wait-ForWorkspaceWindows @waitParams

			# Use the state snapshot whenever one was captured - even on partial success
			# (abandoned entries) the stable windows' handles feed the title-drift fallbacks.
			if ($waitResult -and $waitResult.WindowStates -and $waitResult.WindowStates.Count -gt 0) {
				$windowStates = $waitResult.WindowStates
				if (Test-LogVerbose) {
					Write-LogDebug "Window state snapshot captured for validation: $($windowStates.Count) window(s)" -Style Success
				}
			}

			if (-not ($waitResult -and $waitResult.Success)) {
				Write-LogDebug " Wait-ForWorkspaceWindows did not fully succeed (timeout or partial detection)" -Style Warning
			}
			if ($waitResult -and $waitResult.AbandonedEntries) {
				$waitAbandonedEntries = @($waitResult.AbandonedEntries)
			}
		}

		& $recordPhase 'Wait'

		# The windows the per-desktop passes already placed are done: they are skipped by the
		# normalization passes below and excluded from the remaining layout pass, and they leave
		# the wait snapshot so no remaining entry's title fallback can claim one of them.
		if ($claims.Excluded.Count -gt 0) {
			Write-LogDebug " Per-desktop passes placed $($claims.Excluded.Count) window(s) on $($pipeline.PipelinedDesktops.Count) desktop(s) during the wait" -Style Success
			if ($windowStates -and $windowStates.Count -gt 0) {
				foreach ($pipelinedHandle in @($claims.Excluded)) {
					if ($windowStates.ContainsKey($pipelinedHandle)) { $windowStates.Remove($pipelinedHandle) }
				}
			}
		}

		# Tab-aware browsers (Universal.Browsers.<Name>.TabAware): select the tab each titled
		# browser entry names, so its window title shows it. Runs in every mode, the window-only
		# retry and -DisableAutoWait included, and again before the in-process retry below. With
		# no tab-aware browser it reads nothing and returns at once.
		$browserTabSync = $null
		$browserTabSyncParams = $null
		if ($layoutConfigToApply) {
			$browserTabSyncParams = @{
				LayoutEntries       = @($layoutConfigToApply)
				Browsers            = Get-ConfigSetting -Path 'Universal.Browsers' -Default @{}
				BrowserProcessNames = Get-ConfigSetting -Path 'BrowserGroupMatching.BrowserProcessNames' -Default @{}
				TabReadMilliseconds = [int](Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware.TabReadMilliseconds' -Default 1000)
			}
			# Windows the layout never places are never read or changed: the protected ones, and in
			# alongside mode every window that existed before the open (another workspace's). Nor
			# are the windows a per-desktop pass already placed during the wait: each serves its
			# entry, as the Ctrl+1 step below also assumes.
			$browserTabSyncExclude = [System.Collections.Generic.HashSet[IntPtr]]::new()
			if ($ProtectedWindowHandles) { $browserTabSyncExclude.UnionWith($ProtectedWindowHandles) }
			if ($Alongside -and $existingWindowHandles) { $browserTabSyncExclude.UnionWith($existingWindowHandles) }
			foreach ($placedHandle in @($claims.Excluded)) { [void]$browserTabSyncExclude.Add($placedHandle) }
			if ($browserTabSyncExclude.Count -gt 0) { $browserTabSyncParams['ExcludeHandles'] = $browserTabSyncExclude }
			$browserTabSync = Sync-BrowserLayoutTab @browserTabSyncParams
		}
		$tabAwareBrowserProcesses = if ($browserTabSync) { @($browserTabSync.TabAwareProcessNames) } else { @() }
		# Windows whose tab strip could not be read keep the Ctrl+1 first-tab step below.
		$unreadableTabStripHandles = if ($browserTabSync) { @($browserTabSync.UnreadableHandles) } else { @() }

		# Focus all browser windows on their first tab to ensure correct window title matching.
		# Tab-aware browsers are left out: their tabs were selected above, without keystrokes.
		if ($layoutConfigToApply -and -not $windowOnlyRetryActive) {
			$browserProcesses = @("chrome", "firefox", "msedge", "brave", "chromium")
			$browserLayoutProcessPatterns = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
			# Resolved title patterns of the browser entries - used to decide which windows
			# actually need the tab reset (and which are already showing a wanted title).
			$browserEntryTitlePatterns = [System.Collections.Generic.List[string]]::new()

			foreach ($windowDef in $layoutConfigToApply) {
				if (-not $windowDef.ProcessName -or -not $windowDef.WindowTitle -or $windowDef.WindowTitle -eq '$null') {
					continue
				}

				$processName = $windowDef.ProcessName
				$isBrowser = $false
				if ($browserProcesses -contains $processName.ToLower()) {
					$isBrowser = $true
				}
				elseif ($processName -ieq 'Browser') {
					# "Browser" is a layout alias - expand to a real process regex so the window lookup works
					$processName = "(firefox|chrome|msedge|brave|chromium)"
					$isBrowser = $true
				}
				elseif ($processName -match '[\.\[\]\(\)\{\}\+\^\$\|\\*\?]') {
					try {
						$isBrowser = $browserProcesses | Where-Object { $_ -match $processName } | Select-Object -First 1
					}
					catch {
						$isBrowser = $false
					}
				}

				if ($isBrowser) {
					[void]$browserLayoutProcessPatterns.Add($processName)

					$resolvedEntry = Resolve-LayoutTokens -LayoutEntry $windowDef
					if ($resolvedEntry.WindowTitle -and $resolvedEntry.WindowTitle -ne '$null') {
						$browserEntryTitlePatterns.Add([string]$resolvedEntry.WindowTitle)
					}
				}
			}

			if ($browserLayoutProcessPatterns.Count -eq 0) {
				Write-LogDebug "[Skipping Browser First-Tab Normalization - no title-sensitive browser entries]"
			}
			else {
				# Add SendKeys support for browser tab switching only when needed.
				Ensure-WindowsFormsLoaded

				Write-LogDebug "[Focusing Browser Windows on First Tab]"

				# Fetch all windows once and filter per browser process (avoids one Get-WindowHandle call per process)
				$allWindows = Get-WindowHandle -ErrorAction SilentlyContinue

				# Pre-existing browser windows are only worth touching when some browser entry
				# currently matches NO window (its title may be hidden behind the active tab).
				# When every entry already resolves, resetting pre-existing windows to tab 1
				# would only disturb personal windows that are not part of this workspace.
				$unresolvedEntryExists = $false
				foreach ($titlePattern in $browserEntryTitlePatterns) {
					$patternMatched = $false
					foreach ($candidateWindow in $allWindows) {
						# A preserved workspace's window can never resolve an entry - the layout
						# pass is not allowed to use it, so counting it here would leave the
						# entry starved while claiming it is resolved.
						if ($ProtectedWindowHandles -and $ProtectedWindowHandles.Contains($candidateWindow.Handle)) { continue }
						if (Test-WindowTitleMatch -WindowTitle $candidateWindow.Title -Patterns @($titlePattern)) {
							$patternMatched = $true
							break
						}
					}
					if (-not $patternMatched) {
						$unresolvedEntryExists = $true
						break
					}
				}

				# Focus each browser window and switch to first tab
				foreach ($browserProcess in $browserLayoutProcessPatterns) {
					try {
						# Use regex matching if the process name contains special characters, otherwise exact match
						if ($browserProcess -match '[\.\[\]\(\)\{\}\+\^\$\|\\*\?]') {
							$browserWindows = $allWindows | Where-Object { $_.ProcessName -match $browserProcess }
						}
						else {
							$browserWindows = $allWindows | Where-Object { $_.ProcessName -eq $browserProcess }
						}

						if ($browserWindows) {
							foreach ($window in $browserWindows) {
								# A preserved workspace's browser window is never normalized -
								# resetting it to tab 1 would rearrange a workspace this open
								# must leave alone.
								if ($ProtectedWindowHandles -and $ProtectedWindowHandles.Contains($window.Handle)) {
									Write-LogDebug "  Skipping preserved alongside browser window => [$($window.Title)]" -Style Warning
									continue
								}

								# Already matched, positioned and snapped by a per-desktop pass -
								# resetting its tab would only change a title nothing waits for.
								if ($claims.Excluded.Contains($window.Handle)) {
									continue
								}

								# A tab-aware browser's tab was already selected by Sync-BrowserLayoutTab,
								# unless the window's tab strip could not be read.
								if ($tabAwareBrowserProcesses -contains $window.ProcessName -and $unreadableTabStripHandles -notcontains $window.Handle) {
									continue
								}

								# Windows opened by THIS flow are always normalized; pre-existing
								# ones only when an entry is still unresolved (see above).
								$isNewWindow = -not ($existingWindowHandles -and $existingWindowHandles.Contains($window.Handle))
								if (-not $isNewWindow -and -not $unresolvedEntryExists) {
									Write-LogDebug "  Skipping pre-existing browser window (all browser entries already resolve) => [$($window.Title)]" -Style Warning
									continue
								}

								# A window already showing a wanted title is on the right tab -
								# resetting it to tab 1 could hide that title and break matching.
								$titleAlreadyWanted = $false
								foreach ($titlePattern in $browserEntryTitlePatterns) {
									if (Test-WindowTitleMatch -WindowTitle $window.Title -Patterns @($titlePattern)) {
										$titleAlreadyWanted = $true
										break
									}
								}
								if ($titleAlreadyWanted) {
									Write-LogDebug "  Skipping browser window already showing a wanted title => [$($window.Title)]" -Style Warning
									continue
								}

								Write-LogDebug "  Processing browser window => [$($window.Title)]" -Style Step

								try {
									# Focus the window
									[void][WindowModule.Native]::SetForegroundWindow($window.Handle)
									Start-Sleep -Milliseconds $script:WindowModuleDelays.FocusSettleMs

									# Switch to first tab (Ctrl+1)
									[System.Windows.Forms.SendKeys]::SendWait("^1")
									Start-Sleep -Milliseconds $script:WindowModuleDelays.KeyboardShortcutMs

									if (Test-LogVerbose) {
										# Verify the tab switch by checking the new title
										$updatedWindow = Get-WindowHandle -ProcessName $browserProcess -ErrorAction SilentlyContinue |
											Where-Object { $_.Handle -eq $window.Handle } |
											Select-Object -First 1

										if ($updatedWindow) {
											Write-LogDebug "Focused on first tab => [$($updatedWindow.Title)]" -Style Success
										}
									}
								}
								catch {
									Write-LogDebug "    Failed to focus first tab for window [$($window.Title)]: $_" -Style Warning
								}
							}
						}
					}
					catch {
						Write-LogDebug "  Failed to process browser [$browserProcess]: $_" -Style Warning
					}
				}
			}
		}

		# Windows have loaded and the layout is being applied - resolve the spinner to a
		# success checkmark now, before the positioning/resize summary prints, so all
		# subsequent output appears cleanly beneath a single "✓".
		if ($spinner) {
			Loading-Spinner -Stop -Spinner $spinner -Completed
			$spinner = $null
		}

		# On first workspace open, normalize windows by resizing and centering before
		# precise layout positioning. This ensures freshly opened windows start from a
		# consistent state for FancyZones snapping. Skip if windows are already at their
		# exact target positions (e.g., rerun or workspace already configured).
		if (-not $windowOnlyRetryActive -and $PreCapturedExistingWindows -and $PreCapturedExistingWindows.Count -gt 0) {
			$currentAllWindows = Get-WindowHandle -ErrorAction SilentlyContinue
			$hasNewWindows = $false
			if ($currentAllWindows) {
				foreach ($win in $currentAllWindows) {
					if (-not $existingWindowHandles.Contains($win.Handle)) {
						$hasNewWindows = $true
						break
					}
				}
			}

			if ($hasNewWindows) {
				# Always normalize on first open - some apps (e.g. Outlook) remember their
				# last size/position which can interfere with FancyZones snapping.

				Write-LogDebug "[First Open - Normalizing Windows]"

				# Normalize only the windows THIS open created (not in the pre-open capture).
				# The previous non-alongside branch resized EVERY visible window on the machine
				# to 70% - including unrelated apps - only for Set-WindowLayouts to reposition
				# the workspace ones again right after.
				# Windows a per-desktop pass already placed are at their inset or snapped - never
				# re-normalized.
				$newWindows = @($currentAllWindows | Where-Object { -not $existingWindowHandles.Contains($_.Handle) -and -not $claims.Excluded.Contains($_.Handle) })
				Write-LogDebug "  Normalizing $($newWindows.Count) new window(s) only" -Style Step
				foreach ($newWin in $newWindows) {
					$null = Resize-Windows -WindowHandle $newWin.Handle
				}
			}
		}

		& $recordPhase 'Normalize'

		# The full pass and the in-process retry claim with the open's ownership rules but
		# WITHOUT the per-desktop exclusions: a retry re-runs the whole layout and must be free to
		# reposition a window a per-desktop pass placed. Only the pass that finishes the remaining
		# entries after a pipelined wait (below) takes $claims itself, exclusions included.
		$setLayoutParams = @{
			LayoutConfig        = $layoutConfigToApply
			MonitorInfo         = $cachedMonitorInfo
			MonitorConfig       = $config.Monitors
			Claims              = (New-WindowClaimSet -Existing $existingWindowHandles -SkipExisting:$Alongside -Protected $ProtectedWindowHandles -PinnedMap $pinnedHandleMap)
			ExpectedWindowState = $windowStates
			DesktopOffset       = $DesktopOffset
		}
		if ($waitAbandonedEntries.Count -gt 0) {
			$setLayoutParams["AbandonedEntries"] = $waitAbandonedEntries
		}
		# --- Position -> snap -> verify, with one IN-PROCESS retry ---
		# A failed snap/verification used to escalate straight to a full terminal-respawn rerun
		# (15-45s: other tabs killed, fresh shell + full module load, whole action list re-run).
		# The stale-COM state that once justified a fresh shell is self-healed in-process by the
		# RPC probe at entry, so wrong windows are retried HERE first: refresh the
		# existing-window snapshot (already-correct windows then skip via the position check),
		# re-position, re-snap, re-verify. Verification runs against the FULL layout config,
		# which also covers windows an aborted snap pass never reached. The terminal respawn
		# remains as the last resort only, and never for a window that does not snap: once the
		# FancyZones reset is spent that ends the open ($snapStopped).
		$maxInProcessAttempts = 2   # 1 initial pass + 1 in-process retry
		$layoutApplied = $false
		$snapStopped = $false
		$verificationResult = $null
		$snapFailures = @()
		$results = $null
		$retryTrigger = $null

		# The FancyZones reset the retry begins with is $resetFancyZonesState, defined before the
		# wait phase (the per-desktop passes and Snap-AllWindows' -ZoneReset share it).

		for ($layoutAttempt = 1; $layoutAttempt -le $maxInProcessAttempts; $layoutAttempt++) {
			if ($layoutAttempt -gt 1) {
				Write-LogWarning "In-process window retry (attempt $($layoutAttempt - 1)/$($maxInProcessAttempts - 1))..."

				# Synthesized input from the failed pass may have stranded a modifier.
				if (Get-Command Reset-KeyboardModifiers -ErrorAction SilentlyContinue) {
					$null = Reset-KeyboardModifiers -IncludeMouseButton
				}

				[void](& $resetFancyZonesState $(if ($retryTrigger) { $retryTrigger } else { 'layout not applied' }))

				# Windows moved during the failed pass - never let a retry match against a stale
				# enumeration. Both modes need this; only the snapshot handling below differs.
				Clear-WindowCache

				# A tab may have loaded, or been switched away from, since the last sync.
				if ($browserTabSyncParams) {
					$browserTabSync = Sync-BrowserLayoutTab @browserTabSyncParams
				}

				# Refresh the existing-handles snapshot so windows that are ALREADY correct are
				# skipped by Set-WindowLayouts' position check and only wrong windows get redone.
				# Not in alongside mode: there the claim set's Existing means "another workspace's
				# windows - do not touch" and must stay the original pre-open capture. The new claim
				# set keeps every other rule (protected, pinned) of the one it replaces.
				if (-not $Alongside) {
					$retrySnapshotWindows = Get-WindowHandle -ErrorAction SilentlyContinue
					$retryExistingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
					if ($retrySnapshotWindows) {
						foreach ($retryWindow in $retrySnapshotWindows) {
							[void]$retryExistingHandles.Add($retryWindow.Handle)
						}
					}
					$setLayoutParams["Claims"] = New-WindowClaimSet -Existing $retryExistingHandles -Protected $ProtectedWindowHandles -PinnedMap $pinnedHandleMap
				}

				# The FancyZones reset and the snapshot refresh above are retry overhead, not a
				# second Position pass.
				& $recordPhase 'Retry'
			}

			$phaseState.Attempts = $layoutAttempt

			# What this attempt resizes and snaps after positioning: $null means the ordinary full
			# pass; $false means attempt 1 is finishing what the per-desktop passes left, with the
			# already-snapped windows pruned from the tracking so the resize and snap below touch
			# only the windows this pass placed; an empty result set means nothing is left to do.
			$attemptDesktopFilter = $null
			$remainingEntryCount = -1
			if ($layoutAttempt -eq 1 -and $pipeline.PipelinedEntryKeys.Count -gt 0) {
				# The per-desktop passes during the wait already placed and snapped these ENTRIES.
				# Attempt 1 finishes the rest: the whole layout with those entries skipped (so
				# duplicate keys are still counted across the layout), appended to the same tracking,
				# with the windows already placed off limits. The results of both halves make up this
				# attempt's set, and the windows already snapped leave the tracking first so the
				# resize and snap below never pull a snapped window back to its inset.
				# A catch-all entry (process, no title) places EVERY window of its process. Its
				# per-desktop pass placed the windows that were stable at that moment; a window of
				# the process that appeared later (the second VS Code window of a two-project open)
				# would otherwise never be placed, because the entry is done. Such an entry runs
				# again in the tail only when the unplaced windows of its process OUTNUMBER the
				# entries with the same key that the tail still has to place - the placed windows
				# are excluded below, so only the true newcomers move. Merely "an unplaced window
				# exists" is not enough: a browser layout repeats one catch-all key across every
				# desktop, and while desktops 6-10 were still loading their 20 windows, that test
				# re-queued the 13 entries desktops 2-5 had already placed. Those entries then ran
				# first in the tail, claimed 13 of the 20 windows meant for the later desktops (a
				# second copy in every zone), and the last 13 entries found nothing - a starved,
				# doubled first pass that only the in-process retry straightened out.
				$tailSkipKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
				foreach ($placedKey in $pipeline.PipelinedEntryKeys) { [void]$tailSkipKeys.Add($placedKey) }
				# One entry of each catch-all key is enough to decide the whole key: how many entries
				# of that key does the tail still have to fill, and how many eligible windows of the
				# process exist for them.
				$catchAllKeyOf = {
					param($entry)
					$resolved = $entry
					if ($entry -is [hashtable] -and (Get-Command Resolve-LayoutTokens -ErrorAction SilentlyContinue)) {
						$resolved = Resolve-LayoutTokens -LayoutEntry $entry
					}
					$title = $resolved.WindowTitle
					if ($title -and $title -ne '$null') { return $null }
					if ([string]::IsNullOrEmpty($resolved.ProcessName)) { return $null }
					[string]$resolved.ProcessName
				}
				$catchAllEntryTotals = @{}
				foreach ($layoutEntry in @($layoutConfigToApply)) {
					$catchAllKey = & $catchAllKeyOf $layoutEntry
					if ($null -eq $catchAllKey) { continue }
					$catchAllEntryTotals[$catchAllKey] = [int]$catchAllEntryTotals[$catchAllKey] + 1
				}
				$catchAllPlacedCounts = @{}
				foreach ($placedRow in $pipeline.PipelinedResults) {
					if ($null -eq $placedRow.LayoutEntry -or [string]::IsNullOrEmpty($placedRow.EntryKey)) { continue }
					if (-not $tailSkipKeys.Contains([string]$placedRow.EntryKey)) { continue }
					$catchAllKey = & $catchAllKeyOf $placedRow.LayoutEntry
					if ($null -eq $catchAllKey) { continue }
					$catchAllPlacedCounts[$catchAllKey] = [int]$catchAllPlacedCounts[$catchAllKey] + 1
				}
				# Only as many placed entries as there are SURPLUS windows are re-queued: re-queuing
				# every placed entry of the key would let them claim the tail's windows all over again.
				$catchAllSurplus = @{}
				foreach ($placedRow in $pipeline.PipelinedResults) {
					if ($null -eq $placedRow.LayoutEntry -or [string]::IsNullOrEmpty($placedRow.EntryKey)) { continue }
					if (-not $tailSkipKeys.Contains([string]$placedRow.EntryKey)) { continue }
					$catchAllKey = & $catchAllKeyOf $placedRow.LayoutEntry
					if ($null -eq $catchAllKey) { continue }
					if (-not $catchAllSurplus.ContainsKey($catchAllKey)) {
						$processWindows = @(Get-WindowHandle -ProcessName $catchAllKey -ErrorAction SilentlyContinue)
						$newcomers = @($processWindows | Where-Object {
								$null -ne $_.Handle -and -not $claims.Excluded.Contains($_.Handle) -and
								-not ($hasProtectedWindows -and $ProtectedWindowHandles.Contains($_.Handle)) -and
								-not ($Alongside -and $existingWindowHandles -and $existingWindowHandles.Contains($_.Handle))
							})
						$unplacedEntries = [int]$catchAllEntryTotals[$catchAllKey] - [int]$catchAllPlacedCounts[$catchAllKey]
						$catchAllSurplus[$catchAllKey] = $newcomers.Count - $unplacedEntries
						if ($catchAllSurplus[$catchAllKey] -gt 0) {
							Write-LogDebug " Catch-all entry [$catchAllKey] has $($newcomers.Count) unplaced window(s) for $unplacedEntries remaining entr$(if ($unplacedEntries -eq 1) { 'y' } else { 'ies' }) - $($catchAllSurplus[$catchAllKey]) appeared after its desktop's pass ([$($newcomers[0].Title)]), placing $(if ($catchAllSurplus[$catchAllKey] -eq 1) { 'it' } else { 'them' }) in the tail" -Style Warning
						}
						elseif ($newcomers.Count -gt 0) {
							Write-LogDebug " Catch-all entry [$catchAllKey] has $($newcomers.Count) unplaced window(s), all owed to the $unplacedEntries entr$(if ($unplacedEntries -eq 1) { 'y' } else { 'ies' }) the tail still places - its placed entries stay skipped"
						}
					}
					if ($catchAllSurplus[$catchAllKey] -gt 0) {
						[void]$tailSkipKeys.Remove([string]$placedRow.EntryKey)
						$catchAllSurplus[$catchAllKey] = $catchAllSurplus[$catchAllKey] - 1
					}
				}
				$remainingEntryCount = $layoutConfigToApply.Count - $tailSkipKeys.Count
				Write-LogDebug " Per-desktop passes placed [$($pipeline.PipelinedEntryKeys.Count)] of [$($layoutConfigToApply.Count)] entries on [$($pipeline.PipelinedDesktops.Count)] desktop(s) during the wait - finishing the remaining [$remainingEntryCount]"

				if ($script:PositionedWindowHandles -and $claims.Excluded.Count -gt 0) {
					$keptTracking = [System.Collections.ArrayList]::new()
					foreach ($trackedState in @($script:PositionedWindowHandles)) {
						if (-not $claims.Excluded.Contains([IntPtr]$trackedState.Handle)) { [void]$keptTracking.Add($trackedState) }
					}
					$script:PositionedWindowHandles = $keptTracking
				}

				if ($remainingEntryCount -gt 0) {
					# The open's claim set itself: the windows the per-desktop passes placed are in
					# its Excluded set and stay off limits to the remaining entries.
					$remainingLayoutParams = $setLayoutParams.Clone()
					$remainingLayoutParams["SkipEntryKeys"] = @($tailSkipKeys)
					$remainingLayoutParams["KeepPositionedWindows"] = $true
					$remainingLayoutParams["Claims"] = $claims
					$results = @($pipeline.PipelinedResults) + @(Set-WindowLayouts @remainingLayoutParams)
					$attemptDesktopFilter = $false
				}
				else {
					$results = @($pipeline.PipelinedResults)
					$attemptDesktopFilter = @()
				}
			}
			else {
				$results = Set-WindowLayouts @setLayoutParams
			}

			$successful = ($results | Where-Object { $_.Status -eq "Configured" }).Count
			$notFound = ($results | Where-Object { $_.Status -eq "Not Found" }).Count

			if ($notFound -gt 0) {
				Write-LogDebug " Not Found => [$notFound]" -Style Warning
				# Verbose-only used to be the ONLY report of a starved layout, so a run that
				# filled 12 of 33 zones read exactly like a clean one. Name the shortfall with
				# both counts: the usual cause is too few eligible windows to go round (an
				# alongside open cannot use windows that were already open).
				Write-LogWarning "Layout short by $notFound window(s) - placed $successful of $($successful + $notFound) entries!"
			}

			Write-LogDebug "=> [$successful] layout(s) applied successfully!" -Style Success

			# No settle sleep between positioning and the snap pass: Set-WindowLayouts already
			# waits WindowPositionMs after every SetWindowPos, the pre-snap resize below re-reads
			# and corrects each rect, and the snap verifies with Wait-WindowRect.

			# Default (20px) tolerance: with 0, apps that self-adjust by a pixel (terminal cell
			# rounding, min-size constraints, DPI rounding) were re-positioned on EVERY open
			# forever and never converged.
			# A per-desktop pass whose window did not snap after the reset already ended the
			# snapping of this open: the remaining windows were positioned above, which needs no
			# keyboard or mouse, and stay that way.
			$pipelineStoppedSnapping = ($layoutAttempt -eq 1 -and $pipeline.PipelinedSnapFailures.Count -gt 0 -and $resetFancyZonesContext.ResetCount -gt 0)
			$nothingLeftToSnap = $pipelineStoppedSnapping -or ($attemptDesktopFilter -is [array] -and $attemptDesktopFilter.Count -eq 0)
			$resizeResult = if ($nothingLeftToSnap) {
				[PSCustomObject]@{ ResizedCount = 0; SkippedCount = 0; FailedWindows = @() }
			}
			else {
				# Either the ordinary full pass, or the remaining pass over a tracking set the
				# already-snapped windows were pruned from - unfiltered either way.
				Resize-PositionedWindows
			}
			if ((Test-LogVerbose) -and $resizeResult.FailedWindows.Count -gt 0) {
				Write-LogDebug "Pre-snap resize failures => [$($resizeResult.FailedWindows.Count)]" -Style Warning
			}
			& $recordPhase 'Position'

			# Always 0, never $DesktopOffset. Add-PositionedWindow records each window's desktop
			# with the offset ALREADY folded in (Set-WindowLayouts: $config.DesktopNumber +
			# $DesktopOffset), and Snap-AllWindows runs those numbers back through
			# ConvertTo-InternalDesktopIndex, which adds DesktopOffset a second time. Passing
			# the real offset therefore sent the snap pass to a desktop the windows were never
			# on: with -DesktopOffset 2, a window tracked as desktop 3 resolved to internal
			# index 4 while it actually sat on index 2, and nothing on that desktop could snap.
			# Only alongside was passing 0 - and only alongside was correct.
			#
			# -ZoneReset: a window that exhausts keyboard and shift-drag snapping resets the zone
			# grid (this function's own FancyZones reset) and gets a second round in-pass, before
			# the pass moves on or anything is recorded - once per open.
			$snapParams = @{
				DesktopOffset = 0
				DesktopCount  = $requiredVirtualDesktops
				ZoneReset     = $resetFancyZonesOnce
			}
			if (-not $nothingLeftToSnap) {
				$null = Snap-AllWindows @snapParams
				$snapResult = $script:LastSnapAllWindowsResult
			}
			else {
				$snapResult = [PSCustomObject]@{ SnappedCount = 0; FailedWindows = @() }
			}
			& $recordPhase 'Snap'

			$snapFailures = @()
			if ($snapResult) {
				$failedWindowsProperty = $snapResult.PSObject.Properties['FailedWindows']
				if ($failedWindowsProperty -and $failedWindowsProperty.Value) {
					$snapFailures = @($failedWindowsProperty.Value)
				}
			}
			# The per-desktop passes' failures belong to attempt 1 too.
			if ($layoutAttempt -eq 1 -and $pipeline.PipelinedSnapFailures.Count -gt 0) {
				$snapFailures = @($pipeline.PipelinedSnapFailures) + $snapFailures
			}

			if ($snapFailures.Count -gt 0) {
				$retryTrigger = "snap failed for $($snapFailures.Count) window(s)"
				Write-LogWarning "$($snapFailures.Count) window(s) did not snap:"

				foreach ($failure in $snapFailures) {
					Write-Host -ForegroundColor DarkCyan "`n   [$($failure.WindowTitle)]"
					if ($failure.Expected) {
						Write-LogSuccess "     Expected => $($failure.Expected)" -NoLeadingNewline
					}
					if ($failure.Actual) {
						Write-LogWarning "     Actual   => $($failure.Actual)" -NoLeadingNewline
					}
					if ($failure.Error) {
						Write-LogError "     Error    => $($failure.Error)" -NoLeadingNewline
					}
				}

				# The reset was given and the window still does not snap: another round holds the
				# keyboard and mouse only to fail the same way.
				if ($resetFancyZonesContext.ResetCount -gt 0) {
					$snapStopped = $true
					break
				}

				# No reset yet (FancyZones died, a window left its desktop): the retry begins with one.
				continue
			}

			# Final fast verification - confirm every layout entry has a live, correctly-positioned
			# window. A normal open runs against the FULL layout config so entries a previous
			# aborted snap pass never reached are covered too.
			#
			# Alongside used to return an unconditional success here, which disabled the retry
			# loop below AND let Save-CurrentLayout persist a starved/mispositioned pass as the
			# truth - the next open then pinned windows to those wrong zones, which is what made
			# the scrambling compound run after run. It is verified now, but scoped twice over:
			# only the entries this pass actually placed a window for, matched only against
			# windows this open created. Another workspace's windows can therefore neither be
			# checked nor mistaken for ours, so the false failures the blanket skip existed to
			# avoid still cannot happen.
			$verificationResult = if (-not $Alongside) {
				# A preserved workspace's windows are excluded: the layout pass was forbidden
				# from touching them, so judging an entry against one would verify a window
				# this open never placed.
				$plainVerifyParams = @{
					LayoutConfig  = $config.Layout
					MonitorInfo   = $cachedMonitorInfo
					MonitorConfig = $config.Monitors
					DesktopOffset = $DesktopOffset
				}
				if ($hasProtectedWindows) {
					$plainVerifyParams['ExcludeWindowHandles'] = $ProtectedWindowHandles
				}
				Confirm-WorkspaceWindowPositions @plainVerifyParams
			}
			else {
				$claimedEntries = @(
					$results | Where-Object { $_.Status -eq 'Configured' -and $_.LayoutEntry } |
						ForEach-Object { $_.LayoutEntry }
				)

				if ($claimedEntries.Count -eq 0) {
					# Nothing was placed, so there is nothing a retry could re-place - the
					# shortfall warning above is the report. Retrying would only pay for
					# FancyZones restarts that cannot conjure windows.
					@{ Success = $true }
				}
				else {
					Confirm-WorkspaceWindowPositions `
						-LayoutConfig $claimedEntries `
						-MonitorInfo $cachedMonitorInfo `
						-MonitorConfig $config.Monitors `
						-DesktopOffset $DesktopOffset `
						-ExcludeWindowHandles $existingWindowHandles
				}
			}

			& $recordPhase 'Verify'

			if ($verificationResult.Success) {
				$layoutApplied = $true
				break
			}

			$failCount = $verificationResult.Failures.Count
			$totalCount = $verificationResult.Total
			$retryTrigger = "verification failed for $failCount/$totalCount window(s)"
			Write-LogWarning "Layout verification failed - $failCount/$totalCount window(s) mispositioned:"

			# A titled browser entry of a tab-aware browser that no window and no tab matched: say
			# so, instead of "Window not found" - the tab is not open anywhere.
			if ($browserTabSync -and $browserTabSync.Unmatched) {
				foreach ($failure in $verificationResult.Failures) {
					if ($failure.Actual -ne 'Window not found') { continue }
					# The failure's label is "<process> - <title>": match the process too, so another
					# program's entry with the same title keeps its own message.
					$missingTab = $browserTabSync.Unmatched | Where-Object {
						$unmatchedEntry = $_
						@($unmatchedEntry.ProcessNames | Where-Object { [string]$failure.LayoutEntry -eq "$_ - $($unmatchedEntry.WindowTitle)" }).Count -gt 0
					} | Select-Object -First 1
					if ($missingTab -and $missingTab.ServedElsewhere) {
						# The tab is open, but only in a window that shows another entry's tab.
						$failure.Actual = "Tab matching [$($missingTab.WindowTitle)] is open only in a [$($missingTab.Browsers -join ', ')] window that serves another entry: open it in a window of its own"
					}
					elseif ($missingTab) {
						$failure.Actual = "No tab matching [$($missingTab.WindowTitle)] in any [$($missingTab.Browsers -join ', ')] window"
					}
				}
			}

			foreach ($failure in $verificationResult.Failures) {
				Write-Host -ForegroundColor DarkCyan "`n   [$($failure.WindowTitle)]"
				Write-LogSuccess "     Expected => $($failure.Expected)" -NoLeadingNewline
				Write-LogWarning "     Actual   => $($failure.Actual)" -NoLeadingNewline
			}
		}

		if ($snapStopped) {
			$phaseState.Outcome = 'Stopped'
			if (-not (Test-LogVerbose)) {
				Loading-Spinner -Stop -Spinner $spinner
			}

			[void](& $resetKeyboardStateBeforeRerun)
			if ($Alongside) {
				Remove-VirtualDesktops -EmptyOnly
			}
			# This open may itself be a rerun: its count must not carry over to the next one.
			& $writeRerunState 'WORKSPACE_RERUN_COUNT' $null

			$stoppedTitles = @($snapFailures | ForEach-Object { "[$($_.WindowTitle)]" } | Select-Object -Unique) -join ', '
			Write-LogError "Stopped: $stoppedTitles did not snap although FancyZones was reset!"
			Write-LogWarning "   Nothing more is retried. Windows after it may be positioned but not snapped - open the workspace again to finish them." -NoLeadingNewline
			return
		}

		if (-not $layoutApplied) {
			$phaseState.Outcome = 'Escalated'
			if (-not (Test-LogVerbose)) {
				Loading-Spinner -Stop -Spinner $spinner
			}

			# Same cleanup the success path runs after saving - giving up should not leave the
			# empty desktops these attempts created behind either.
			if ($Alongside) {
				Remove-VirtualDesktops -EmptyOnly
			}

			# Escalation: in-process retry exhausted. Track the terminal-respawn count across
			# spawns (process env with a one-shot User-scope mirror - see $readRerunState above).
			$maxReruns = 2
			$rerunCount = [int](& $readRerunState 'WORKSPACE_RERUN_COUNT')

			if ($rerunCount -ge $maxReruns) {
				Write-LogError "Maximum auto-reruns ($maxReruns) reached - stopping to prevent infinite loop!"
				& $writeRerunState 'WORKSPACE_RERUN_COUNT' $null
				return
			}

			& $writeRerunState 'WORKSPACE_RERUN_COUNT' ([string]($rerunCount + 1))
			if (-not $Alongside) {
				$escalationFailures = if ($verificationResult -and $verificationResult.Failures) {
					@($verificationResult.Failures)
				}
				else {
					@()
				}
				$failedWindow = $escalationFailures | Where-Object { $null -ne $_.Handle -and $_.Handle -ne [IntPtr]::Zero } | Select-Object -First 1
				$firstFailure = $escalationFailures | Select-Object -First 1

				# The markers are informational only (logged by the respawned run): the retry
				# applies the FULL layout config, so windows an aborted snap pass never reached
				# are not stranded by a single-entry filter.
				if ($firstFailure -and $firstFailure.WindowTitle) {
					& $writeRerunState $windowOnlyRetryTitleEnvVar $firstFailure.WindowTitle
				}
				if ($firstFailure -and $firstFailure.ProcessName) {
					& $writeRerunState $windowOnlyRetryProcessEnvVar $firstFailure.ProcessName
				}
				& $writeRerunState $windowOnlyRetryEnvVar '1'
				[void](Initialize-WorkspaceWindowLayoutRerun -WindowOnlyRetry)

				if ($failedWindow) {
					$null = Resize-Windows -WindowHandle $failedWindow.Handle
				}
				[void](& $resetKeyboardStateBeforeRerun)
				[void](& $ensureFancyZonesBeforeRerun)

				$rerunParams = @{
					AutoAccept   = $true
					ErrorMessage = " Rerunning workspace setup in a fresh shell (in-process retry exhausted)! (attempt $($rerunCount + 1)/$maxReruns)"
				}
				# Prefer the exact recorded invocation over PSReadLine history scraping - the
				# shared history file may contain a newer command typed in another session. The
				# record is module state (Set-WorkspaceRerunCommand), not an environment variable
				# a terminal tab spawned by the open could have inherited.
				$recordedRerunCommand = Get-WorkspaceRerunCommand
				if (-not [string]::IsNullOrWhiteSpace($recordedRerunCommand)) {
					$rerunParams["Command"] = $recordedRerunCommand
				}

				try {
					ReRun-LastCommand @rerunParams
				}
				finally {
					# ReRun-LastCommand ends this process on success ([Environment]::Exit skips
					# finally blocks) - so REACHING this point means the respawn did NOT happen
					# (early return or spawn failure). Clear the one-shot markers so the next
					# manual open does not silently run in window-only retry mode.
					& $writeRerunState $windowOnlyRetryEnvVar $null
					& $writeRerunState $windowOnlyRetryTitleEnvVar $null
					& $writeRerunState $windowOnlyRetryProcessEnvVar $null
				}
			}
			else {
				Write-LogWarning "   In-process retry exhausted for alongside mode - please rerun manually if needed." -NoLeadingNewline
			}
			return
		}

		if (-not (Test-LogVerbose)) {
			Loading-Spinner -Stop -Spinner $spinner
		}

		# Clear rerun counter on success
		& $writeRerunState 'WORKSPACE_RERUN_COUNT' $null

		# Several entries in one zone stack in layout order, the last one on top - also on a rerun
		# that found every window in place and snapped nothing. Best-effort.
		try {
			$null = Set-StackedWindowOrder -Results @($results)
		}
		catch {
			Write-LogDebug " Stacking order not applied => $($_.Exception.Message)" -Style Warning
		}

		# Record the applied layout (virtual desktop count, FancyZones per desktop, and every
		# positioned window with its desktop/monitor/zone) so the next open/reopen/alongside
		# can pin identically-named windows back to their zones. Best-effort.
		#
		# The window list is built from the layout results rather than the snap-tracking set,
		# because tracking only contains windows that were *repositioned* this run - on an
		# idempotent re-run almost everything is already correct and skipped, which would
		# otherwise shrink the snapshot and break pinning on the following run. The results
		# include every configured window (moved or already-correct), keeping it complete.
		if ($layoutNameToUse -and $layoutsDir) {
			$recordedWindows = @(
				$results | Where-Object {
					$_.Status -eq 'Configured' -and $null -ne $_.Handle -and $_.Handle -ne [IntPtr]::Zero -and $null -ne $_.ExpectedX
				} | ForEach-Object {
					@{
						Handle         = $_.Handle
						# Actual process name (e.g. "chrome"), not the layout regex token, so the
						# pin's live-window process guard matches on the next open.
						ProcessName    = $_.WindowProcessName
						ProcessId      = $_.ProcessId
						WindowTitle    = $_.WindowTitle
						DesktopNumber  = $_.DesktopDisplay
						Monitor        = $_.MonitorLabel
						Zone           = $_.ZoneName
						Slot           = $_.Slot
						Layout         = $_.LayoutName
						ExpectedX      = $_.ExpectedX
						ExpectedY      = $_.ExpectedY
						ExpectedWidth  = $_.ExpectedWidth
						ExpectedHeight = $_.ExpectedHeight
					}
				}
			)
			# A protecting plain open merges instead of replacing, so the preserved alongside
			# workspaces keep their CurrentLayout sections (and with them their zone pinning).
			Save-CurrentLayout -Workspace $layoutNameToUse -LayoutsDir $layoutsDir -MachineType $machineType `
				-DesktopOffset $DesktopOffset -Alongside:$Alongside -DesktopCount $requiredVirtualDesktops `
				-LayoutConfig $config.Layout -MonitorConfig $config.Monitors -WindowStates $recordedWindows `
				-PreserveOtherSections:$hasProtectedWindows
		}

		# Empty-desktop cleanup runs LAST, once, after the snapshot is written. It used to run
		# inside the retry loop right after each snap, where removing a desktop to the LEFT of
		# the workspace (the original desktop, now empty because its windows moved) shifts every
		# later desktop down by one - silently invalidating $DesktopOffset for the remaining
		# attempts and for the record just saved, whose contract is
		# "actual desktop = record Desktop + section DesktopOffset".
		if ($Alongside) {
			Remove-VirtualDesktops -EmptyOnly
		}

		Write-LogSuccess "Workspace layout applied successfully!"

		Visualize-Layouts -LayoutPath $LayoutPath

		& $recordPhase 'Save'
		$phaseState.Outcome = 'Applied'
		return
	}
	catch {
		$phaseState.Outcome = 'Error'
		if ($spinner) {
			Loading-Spinner -Stop -Spinner $spinner -Discard
			$spinner = $null
		}

		Write-LogError "Error applying workspace layout: $($_.Exception.Message)"
		Write-LogError "   Stack trace => $($_.ScriptStackTrace)" -NoLeadingNewline

		# Rerun protection: track the rerun count across terminal spawns (process env
		# with a one-shot User-scope mirror - see $readRerunState above)
		$maxReruns = 2
		$rerunCount = [int](& $readRerunState 'WORKSPACE_RERUN_COUNT')

		if ($rerunCount -ge $maxReruns) {
			Write-LogError "Maximum auto-reruns ($maxReruns) reached - stopping to prevent infinite loop!"
			& $writeRerunState 'WORKSPACE_RERUN_COUNT' $null
			return
		}

		& $writeRerunState 'WORKSPACE_RERUN_COUNT' ([string]($rerunCount + 1))
		if (-not $Alongside) {
			$failedWindow = $null
			if ($snapResult -and $snapResult.FailedWindows) {
				$failedWindow = $snapResult.FailedWindows | Where-Object { $null -ne $_.Handle -and $_.Handle -ne [IntPtr]::Zero } | Select-Object -First 1
			}
			if ($snapResult -and $snapResult.FailedWindows -and $snapResult.FailedWindows.Count -gt 0) {
				$firstFailedSnap = $snapResult.FailedWindows | Select-Object -First 1
				if ($firstFailedSnap.WindowTitle) {
					& $writeRerunState $windowOnlyRetryTitleEnvVar $firstFailedSnap.WindowTitle
				}
			}
			& $writeRerunState $windowOnlyRetryEnvVar '1'
			[void](Initialize-WorkspaceWindowLayoutRerun -WindowOnlyRetry)

			if ($failedWindow) {
				$null = Resize-Windows -WindowHandle $failedWindow.Handle
			}
			[void](& $resetKeyboardStateBeforeRerun)
			[void](& $ensureFancyZonesBeforeRerun)

			$rerunParams = @{
				AutoAccept   = $true
				ErrorMessage = " Rerunning workspace setup (window-only retry)! (attempt $($rerunCount + 1)/$maxReruns)"
			}
			$recordedRerunCommand = Get-WorkspaceRerunCommand
			if (-not [string]::IsNullOrWhiteSpace($recordedRerunCommand)) {
				$rerunParams["Command"] = $recordedRerunCommand
			}

			try {
				ReRun-LastCommand @rerunParams
			}
			finally {
				# Reaching this point means the respawn did NOT happen (see the matching
				# cleanup in the escalation path above) - clear the one-shot markers.
				& $writeRerunState $windowOnlyRetryEnvVar $null
				& $writeRerunState $windowOnlyRetryTitleEnvVar $null
				& $writeRerunState $windowOnlyRetryProcessEnvVar $null
			}
		}
		else {
			Write-LogWarning "   Auto-rerun disabled for alongside mode - please rerun manually if needed." -NoLeadingNewline
		}
	}
	finally {
		# Safety net: guarantee the layout spinner is always torn down, even on the
		# early-return paths above, so its background animation timer never leaks.
		# Erase (no checkmark) - reaching here with a live spinner is not a clean success.
		if ($spinner) { [void](Loading-Spinner -Stop -Spinner $spinner -Discard) }

		# Publish the phase clock for Get-WorkspaceLayoutTimings. Whatever ran since the last
		# mark - an early return, the escalation bookkeeping, the catch block - is booked as
		# Other, so the phases always add up to the total. Published on every exit path, so a
		# benchmark row can never carry a previous run's breakdown.
		$phaseClock.Stop()
		& $recordPhase 'Other'
		$phaseSeconds = [ordered]@{}
		foreach ($phaseName in @($phaseState.Timings.Keys)) {
			$phaseSeconds[$phaseName] = [math]::Round(([double]$phaseState.Timings[$phaseName]) / 1000, 2)
		}
		$timedWorkspace = if ($layoutNameToUse) { $layoutNameToUse } elseif ($LayoutPath) { [System.IO.Path]::GetFileNameWithoutExtension($LayoutPath) } else { $WorkspaceName }
		$script:LastWorkspaceLayoutTimings = [PSCustomObject]@{
			Workspace     = $timedWorkspace
			LayoutFile    = $LayoutPath
			Alongside     = [bool]$Alongside
			DesktopOffset = $DesktopOffset
			Attempts      = [int]$phaseState.Attempts
			Outcome       = $phaseState.Outcome
			TotalSeconds  = [math]::Round($phaseClock.Elapsed.TotalSeconds, 2)
			Phases        = $phaseSeconds
			RecordedAt    = [DateTimeOffset]::Now
		}
	}
}
