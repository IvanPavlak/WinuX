function Send-FancyZonesDragAnnouncement {
	<#
	.SYNOPSIS
		Announces a drag of no length for the given windows, with the cursor at one point.

	.DESCRIPTION
		One step of Clear-FancyZonesWindowZoneMap, which picks the points and visits every monitor.
		FancyZones drops a window from the window-to-zone map of the monitor the cursor is on when a
		drag of it starts. The cursor is put at the point, the move-size start and end events are
		raised for every window (WindowModule.Native.AnnounceWindowDrags), and the cursor is put
		back once FancyZones has reacted or the time is up. The windows do not move and no mouse
		button or key is pressed.

		Nothing is announced while Shift or a mouse button is held, or for a point outside every
		monitor. Nothing is confirmed when the mouse is moved to another monitor meanwhile; the
		cursor is then left where the user moved it.

	.PARAMETER WindowHandle
		The windows to announce. They have to be on the desktop that is showing.

	.PARAMETER X
		Screen X of the point, in physical pixels.

	.PARAMETER Y
		Screen Y of the point, in physical pixels.

	.PARAMETER TimeoutMs
		How long to wait for FancyZones' confirmation. Default is 100.

	.OUTPUTS
		[IntPtr] for every window FancyZones confirmed. Nothing when there is none.

	.EXAMPLE
		$confirmed = @(Send-FancyZonesDragAnnouncement -WindowHandle $handles -X 860 -Y 360)
	#>
	[CmdletBinding()]
	[OutputType([IntPtr])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[IntPtr[]]$WindowHandle,

		[Parameter(Mandatory = $true)]
		[int]$X,

		[Parameter(Mandatory = $true)]
		[int]$Y,

		[Parameter()]
		[int]$TimeoutMs = 100
	)

	if ($WindowHandle.Count -eq 0) { return }

	return [WindowModule.Native]::AnnounceWindowDrags($WindowHandle, $X, $Y, $TimeoutMs)
}
