function Save-WorkspaceState {
	<#
	.SYNOPSIS
		Records what an Open-Workspace invocation actually opened, so Close-Workspace can close it.

	.DESCRIPTION
		Called by Open-Workspace once per workspace, after its actions have run. Given the window
		handles and Windows Terminal tabs that existed BEFORE the open, this enumerates what exists
		now and stores the difference: the windows that appeared and the terminal tabs that appeared
		are, by definition, the ones this open produced.

		Deriving ownership from the delta rather than from WorkspaceActions is the whole point. A
		single-instance app is only ever recorded against the open that actually launched it -
		Obsidian already running because an earlier workspace opened it produces no new window, so it
		never enters a later workspace's entry and survives that workspace being closed. A
		config-derived record would list it under every workspace that names it and lose that.

		Terminal tabs are counted, not set-differenced, so a second tab with a title that already
		existed is still recognised as new.

		A plain open REPLACES the file: it resets the virtual desktops, so no earlier open survives
		it and the tracker describes exactly this workspace. Every -Alongside open APPENDS, including
		for a name that is already tracked - that is a genuinely separate instance with its own
		windows, and Close-Workspace closes all of them.

		Writing is best-effort. Any failure is logged as a warning and swallowed, because a snapshot
		write must never fail an otherwise successful workspace open; the cost is that
		Close-Workspace will report that workspace as untracked.

	.PARAMETER Workspace
		Name of the workspace this entry belongs to.

	.PARAMETER ExistingWindowHandles
		The window handles that existed before the open. Accepts what Open-Workspace already builds
		(a HashSet[IntPtr]), raw handle values, or window objects exposing .Handle.

	.PARAMETER ExistingTerminalTabs
		The Get-TerminalTabSnapshot taken before the open (window handle -> tab titles).

	.PARAMETER PreCapturedTerminalTabs
		The matching AFTER snapshot, taken by the caller while the terminal was still on the visible
		desktop. Forwarded to Get-WorkspaceOpenDelta, which otherwise reads it itself and pays a
		desktop round trip to do so - see that function's help.

	.PARAMETER DesktopOffset
		Desktop offset this open used (0 normally, +N for -Alongside). Recorded for context.

	.PARAMETER Alongside
		Present when the workspace was opened alongside existing desktops. Controls whether the file
		is appended to (preserve the workspaces already on screen) or replaced.

	.PARAMETER AdoptUnclaimed
		Forwarded to Get-WorkspaceOpenDelta: also claim what was already on screen, so an app that
		was already running becomes closable. Correct for the first workspace of a plain run only -
		see that function's help.

	.PARAMETER Append
		Add to the tracker instead of replacing it, without implying -Alongside. For a caller that
		records several workspaces of one plain open, which would otherwise each replace the
		previous one's entry. Open-Workspace opens one workspace per shell and does not need it.

	.PARAMETER PreserveEntry
		Tracker entries to carry forward through a plain (replacing) save - the live alongside
		entries Get-WorkspaceOpenProtection resolved. Seeded ahead of the new record on the plain
		non-Append path only: an -Alongside or -Append save reads the existing file back, which
		already holds them, and seeding again would duplicate every preserved entry.

	.PARAMETER ProtectedWindowHandles
		Window handles belonging to preserved alongside workspaces. Forwarded to
		Get-WorkspaceOpenDelta so adoption can never claim a preserved workspace's windows (or
		its terminal tabs) into this entry.

	.PARAMETER ShellWindowHandle
		Handle of the terminal window the open was typed in. Forwarded to Get-WorkspaceOpenDelta,
		which records it; 0 (the default) means it is not known.

	.PARAMETER PreviousEntry
		The entries this workspace had before a plain open of it. Forwarded to Get-WorkspaceOpenDelta,
		which carries over the terminal windows and tabs of theirs that are still open.

	.PARAMETER Entry
		Low-level form: write exactly these entries, replacing the file. Used by Close-Workspace to
		persist what remains open after a teardown, and by Kill-All to clear the tracker. Pass an
		empty array to clear it.

	.PARAMETER StatePath
		Full path to the state file. Defaults to Get-WorkspaceStatePath.

	.EXAMPLE
		Save-WorkspaceState -Workspace 'Server' -ExistingWindowHandles $before -ExistingTerminalTabs $tabsBefore
		Records every window and terminal tab that appeared while the Server workspace opened.

	.EXAMPLE
		Save-WorkspaceState -Entry $survivingEntries
		Rewrites the tracker with only the entries that are still open.
	#>
	[CmdletBinding(DefaultParameterSetName = 'Record')]
	param(
		[Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Record')]
		[string]$Workspace,

		[Parameter(ParameterSetName = 'Record')]
		[object]$ExistingWindowHandles,

		[Parameter(ParameterSetName = 'Record')]
		[hashtable]$ExistingTerminalTabs,

		[Parameter(ParameterSetName = 'Record')]
		[hashtable]$PreCapturedTerminalTabs,

		[Parameter(ParameterSetName = 'Record')]
		[int]$DesktopOffset = 0,

		[Parameter(ParameterSetName = 'Record')]
		[switch]$Alongside,

		[Parameter(ParameterSetName = 'Record')]
		[switch]$AdoptUnclaimed,

		[Parameter(ParameterSetName = 'Record')]
		[switch]$Append,

		[Parameter(ParameterSetName = 'Record')]
		[object[]]$PreserveEntry,

		[Parameter(ParameterSetName = 'Record')]
		[object]$ProtectedWindowHandles,

		[Parameter(ParameterSetName = 'Record')]
		[int64]$ShellWindowHandle = 0,

		[Parameter(ParameterSetName = 'Record')]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$PreviousEntry,

		[Parameter(Mandatory = $true, ParameterSetName = 'Entries')]
		[AllowEmptyCollection()]
		[object[]]$Entry,

		[Parameter()]
		[string]$StatePath
	)

	if ([string]::IsNullOrWhiteSpace($StatePath)) {
		$StatePath = Get-WorkspaceStatePath
	}

	try {
		if ($PSCmdlet.ParameterSetName -eq 'Entries') {
			$entries = @($Entry | Where-Object { $_ })
		}
		else {
			$deltaParams = @{
				Workspace               = $Workspace
				ExistingWindowHandles   = $ExistingWindowHandles
				ExistingTerminalTabs    = $ExistingTerminalTabs
				PreCapturedTerminalTabs = $PreCapturedTerminalTabs
				DesktopOffset           = $DesktopOffset
				Alongside               = [bool]$Alongside
				AdoptUnclaimed          = [bool]$AdoptUnclaimed
				ShellWindowHandle       = $ShellWindowHandle
			}
			# A preserved workspace's windows must never be adopted into this entry, or closing
			# this workspace would take them down with it.
			if ($PSBoundParameters.ContainsKey('ProtectedWindowHandles') -and $null -ne $ProtectedWindowHandles) {
				$deltaParams['ProtectedWindowHandles'] = $ProtectedWindowHandles
			}

			if ($PreviousEntry) { $deltaParams['PreviousEntry'] = $PreviousEntry }

			$recorded = Get-WorkspaceOpenDelta @deltaParams

			# A plain open reset the desktops, so nothing that was tracked before it is still on
			# screen - start clean. -Alongside added to what was already there, so keep it all.
			# -Append covers the remaining case: a further workspace of the same plain open, which must
			# add to the session the first one defined instead of replacing its entry and leaving it
			# untracked.
			#
			# -PreserveEntry seeds the clean plain path with the alongside entries a protecting
			# open resolved as still live, so they stay closable after the replace. Only the
			# plain non-Append path seeds: an Append (or Alongside) save reads the file back,
			# which ALREADY holds the preserved entries from the first workspace's save -
			# seeding again would duplicate them.
			$entries = @()
			if (-not ($Alongside -or $Append) -and $PreserveEntry) {
				$entries = @($PreserveEntry | Where-Object { $_ })
			}
			if ($Alongside -or $Append) {
				$existingState = Get-WorkspaceState -StatePath $StatePath
				if ($existingState) {
					$entries = @($existingState.Entries)
				}
			}
			$entries += $recorded
		}

		$stateDirectory = Split-Path -Path $StatePath -Parent
		if ($stateDirectory -and -not (Test-Path -LiteralPath $stateDirectory)) {
			New-Item -ItemType Directory -Path $stateDirectory -Force -ErrorAction Stop | Out-Null
		}

		Set-Content -LiteralPath $StatePath -Value (Format-WorkspaceStateContent -Entry $entries) -NoNewline -Encoding UTF8 -ErrorAction Stop

		if ($PSCmdlet.ParameterSetName -eq 'Record') {
			Write-LogDebug " [Save-WorkspaceState] Recorded [$Workspace] => $(@($recorded.Windows).Count) window(s), $(@($recorded.TerminalTabs).Count) terminal tab(s)" -Style Success
		}
	}
	catch {
		# Never fail an otherwise successful open because the tracker could not be written.
		Write-LogWarning "Could not write the workspace state file: $($_.Exception.Message)" -NoLeadingNewline
	}
}
