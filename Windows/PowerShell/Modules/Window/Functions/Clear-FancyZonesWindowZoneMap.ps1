function Clear-FancyZonesWindowZoneMap {
	<#
	.SYNOPSIS
		Has FancyZones itself forget which zones the given windows are in, without leaving the desktop.

	.DESCRIPTION
		FancyZones keeps its own window-to-zone map per monitor, and its position-based Win+Up skips
		the zones that map holds for a window. Clearing the window's FancyZones_zones marker does not
		touch the map (see Clear-FancyZonesWindowAssignment). FancyZones drops a window from the map
		when the user starts to drag it, so this function announces a drag of no length for every
		window (Send-FancyZonesDragAnnouncement): the
		windows do not move and no mouse button or key is pressed.

		FancyZones drops the window only from the map of the monitor the cursor is on, so the cursor
		visits every monitor and is put back afterwards. A window that moved between monitors is
		still in the map of the monitor it left, and FancyZones would pull it back there the next
		time that monitor's zone layout is applied, so every monitor counts, not only the window's
		own.

		FancyZones removes the marker as it drops the window, and that is the confirmation waited
		for, on every monitor. Only a window confirmed on all of them is returned; the caller has to
		reset any other window another way. When the mouse is moved to another monitor meanwhile,
		nothing is confirmed on this one, because the marker does not say which map was cleared.

		A window that is not returned may have lost its marker and still be in the map of a monitor.
		Every announced window also loses its app's last-zone entry for the layouts in use
		(app-zone-history.json), as after a real drag; the next snap writes it again.

		Nothing is announced, and nothing returned, when FancyZones is set to show zones without Shift
		(the drag would snap the window to the zone under the cursor) or to restore a window's size
		when it leaves its zone (the drag would resize it), when its settings cannot be read, or
		while Shift or a mouse button is held.

	.PARAMETER WindowHandle
		The windows to forget. They have to be on the desktop that is showing. A window without a
		marker counts as well: it can still be in the map, and Win+Up skips its zone all the same.

	.PARAMETER TimeoutMs
		How long to wait for FancyZones' confirmation per attempt, with four attempts per monitor.
		It normally takes about 15 ms. Default is 100.

	.OUTPUTS
		[IntPtr] for every window FancyZones confirmed on every monitor. Nothing when there is none.

	.EXAMPLE
		$released = @(Clear-FancyZonesWindowZoneMap -WindowHandle $handles)
	#>
	[CmdletBinding()]
	[OutputType([IntPtr])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[IntPtr[]]$WindowHandle,

		[Parameter()]
		[int]$TimeoutMs = 100
	)

	$pending = @($WindowHandle)
	if ($pending.Count -eq 0) { return }

	try {
		$settingsPath = Join-Path $env:LOCALAPPDATA 'Microsoft\PowerToys\FancyZones\settings.json'
		$settings = (Get-Content -LiteralPath $settingsPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop).properties
		if ($settings.fancyzones_shiftDrag.value -ne $true -or $settings.fancyzones_restoreSize.value -eq $true) {
			Write-LogDebug "     FancyZones' drag settings do not allow a drag of no length - its zone map is left as it is"
			return
		}

		# A monitor missing from a stale list would keep its map and still count as confirmed.
		Clear-MonitorCache
		$monitors = @(Get-CachedMonitors)
		if ($monitors.Count -eq 0) { return }

		foreach ($monitor in $monitors) {
			$bounds = $monitor.Bounds
			$confirmed = @()
			# FancyZones ignores a drag while the cursor has a resize shape. That is a window border
			# under the point, or a cursor that still shows the border it just came from, so other
			# points are tried for the windows not confirmed yet. None is on the middle of the
			# monitor, where the border between two zones usually is.
			foreach ($point in @(@(0.25, 0.25), @(0.4, 0.6), @(0.6, 0.4), @(0.75, 0.75))) {
				$x = $bounds.Left + [int](($bounds.Right - $bounds.Left) * $point[0])
				$y = $bounds.Top + [int](($bounds.Bottom - $bounds.Top) * $point[1])
				$waiting = @($pending | Where-Object { $confirmed -notcontains $_ })
				$confirmed += @(Send-FancyZonesDragAnnouncement -WindowHandle $waiting -X $x -Y $y -TimeoutMs $TimeoutMs)
				if ($confirmed.Count -eq $pending.Count) { break }
			}
			$pending = $confirmed
			if ($pending.Count -eq 0) { return }
		}
	}
	catch {
		# Also covers a session whose in-memory native type predates this helper.
		Write-LogDebug "  ⚠ Could not have FancyZones forget the windows' zones => $_" -Style Warning
		return
	}

	return $pending
}
