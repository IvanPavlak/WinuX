function Reset-FancyZonesDesktopAssignment {
	<#
	.SYNOPSIS
		Clears the FancyZones zone assignment of a desktop's windows so a keyboard snap lands on entering it.

	.DESCRIPTION
		FancyZones' position-based Win+Up skips the zones a window is already assigned to, and it
		reads that assignment from its own window-to-zone map, not from the window. A window
		FancyZones placed before (an earlier workspace open, a rerun, a different layout) is
		therefore sent to another zone or nowhere, and the snap falls back to the slow shift-drag.
		FancyZones only re-seeds that map from the windows' FancyZones_zones markers when it
		rebuilds a desktop's work area, which it does when the desktop is entered.

		So the assignment is reset in two steps, before the desktop's windows are snapped: every
		given window that carries a marker has it cleared (Clear-FancyZonesWindowAssignment), and
		when any marker was cleared while the desktop is the one showing, the active desktop is
		moved to a neighbouring desktop, so the caller's switch to the target desktop enters it
		fresh. A desktop that is not showing is entered fresh by the caller's switch anyway. With
		a single desktop there is nowhere to go: the markers are still cleared and the snap keeps
		its shift-drag fallback for those windows.

		The caller switches to the target desktop afterwards (Snap-AllWindows does so for every
		desktop it snaps).

	.PARAMETER WindowHandle
		The windows about to be snapped on the desktop.

	.PARAMETER DesktopIndex
		The 0-based index of the desktop the windows are on.

	.OUTPUTS
		PSCustomObject with:
		- Cleared      : how many windows had a marker that was cleared
		- SwitchedAway : $true when the active desktop was moved off the target desktop

	.EXAMPLE
		$reset = Reset-FancyZonesDesktopAssignment -WindowHandle $handles -DesktopIndex 1
		$null = Switch-VirtualDesktop -Index 1
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[IntPtr[]]$WindowHandle,

		[Parameter(Mandatory = $true)]
		[int]$DesktopIndex
	)

	$cleared = 0
	foreach ($handle in $WindowHandle) {
		if ((Get-FancyZonesWindowAssignment -WindowHandle $handle) -ne 0) {
			if (Clear-FancyZonesWindowAssignment -WindowHandle $handle) { $cleared++ }
		}
	}

	$switchedAway = $false
	if ($cleared -gt 0) {
		try {
			if ((Get-CurrentVirtualDesktopIndex) -eq $DesktopIndex) {
				$awayIndex = if ($DesktopIndex -gt 0) { $DesktopIndex - 1 } elseif ((Get-VirtualDesktopCount) -gt 1) { 1 } else { -1 }
				if ($awayIndex -ge 0) {
					$switchedAway = [bool](Switch-VirtualDesktop -Index $awayIndex)
				}
			}
		}
		catch {
			Write-LogDebug "  ⚠ Could not leave desktop [$($DesktopIndex + 1)] to reset its zone assignments => $_" -Style Warning
		}
		Write-LogDebug "     Cleared the FancyZones assignment of [$cleared] window(s) on desktop [$($DesktopIndex + 1)]$(if ($switchedAway) { ', entering it fresh' })"
	}

	return [PSCustomObject]@{
		Cleared      = $cleared
		SwitchedAway = $switchedAway
	}
}
