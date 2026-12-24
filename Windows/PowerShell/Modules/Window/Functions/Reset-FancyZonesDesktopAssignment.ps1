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

		So the assignment is reset before the desktop's windows are snapped. Every given window that
		carries a marker has it cleared (Clear-FancyZonesWindowAssignment), and when the desktop is
		the one showing, the active desktop is moved to a neighbouring desktop, so the caller's switch
		to the target desktop enters it fresh. A desktop that is not showing is entered fresh by the
		caller's switch anyway.

		With a single desktop there is nowhere to go, so FancyZones is made to forget the windows
		where they are (Clear-FancyZonesWindowZoneMap), those without a marker included. A window it
		does not confirm still has its marker cleared and keeps the shift-drag fallback of its snap.

		The caller switches to the target desktop afterwards (Snap-AllWindows does so for every
		desktop it snaps).

	.PARAMETER WindowHandle
		The windows about to be snapped on the desktop.

	.PARAMETER DesktopIndex
		The 0-based index of the desktop the windows are on.

	.OUTPUTS
		PSCustomObject with:
		- Cleared      : how many windows had a marker that was cleared
		- Released     : how many windows FancyZones confirmed it forgot in place, with a marker or
		  without (single desktop)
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

	$marked = @($WindowHandle | Where-Object { (Get-FancyZonesWindowAssignment -WindowHandle $_) -ne 0 })

	$awayIndex = -1
	$released = @()
	if ($WindowHandle.Count -gt 0) {
		try {
			if ((Get-CurrentVirtualDesktopIndex) -eq $DesktopIndex) {
				$awayIndex = if ($DesktopIndex -gt 0) { $DesktopIndex - 1 } elseif ((Get-VirtualDesktopCount) -gt 1) { 1 } else { -1 }
				if ($awayIndex -lt 0) { $released = @(Clear-FancyZonesWindowZoneMap -WindowHandle $WindowHandle) }
			}
		}
		catch {
			Write-LogDebug "  ⚠ Could not reset the zone assignments of desktop [$($DesktopIndex + 1)] in FancyZones => $_" -Style Warning
		}
	}

	$cleared = 0
	foreach ($handle in $marked) {
		if ($released -contains $handle -or (Clear-FancyZonesWindowAssignment -WindowHandle $handle)) { $cleared++ }
	}

	$switchedAway = $false
	if ($cleared -gt 0 -and $awayIndex -ge 0) {
		try {
			$switchedAway = [bool](Switch-VirtualDesktop -Index $awayIndex)
		}
		catch {
			Write-LogDebug "  ⚠ Could not leave desktop [$($DesktopIndex + 1)] to reset its zone assignments => $_" -Style Warning
		}
	}

	if ($cleared -gt 0 -or $released.Count -gt 0) {
		$how = if ($switchedAway) { ', entering it fresh' } elseif ($released.Count -gt 0) { ", [$($released.Count)] of [$($WindowHandle.Count)] forgotten in place" }
		Write-LogDebug "     Cleared the FancyZones assignment of [$cleared] window(s) on desktop [$($DesktopIndex + 1)]$how"
	}

	return [PSCustomObject]@{
		Cleared      = $cleared
		Released     = $released.Count
		SwitchedAway = $switchedAway
	}
}
