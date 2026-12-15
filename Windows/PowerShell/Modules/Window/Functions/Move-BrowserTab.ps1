function Move-BrowserTab {
	<#
	.SYNOPSIS
		Moves a browser tab to another position of its window's tab strip.

	.DESCRIPTION
		Selects the tab at `FromIndex` (Select-BrowserTab), then moves it one position at a time
		with Ctrl+Shift+PgUp or Ctrl+Shift+PgDn (Send-KeyStroke), the tab-move shortcut Firefox,
		Chrome and Edge share. Before every keystroke the window's foreground focus is confirmed
		(Confirm-WindowForeground), so a key never lands in another application; after every
		keystroke the tab strip is read again (Get-BrowserTab) to confirm the tab moved.

		The move stops and returns $false when focus cannot be confirmed or a keystroke did not
		move the tab (a pinned tab or a tab group edge blocks it), so a blocked move never loops.
		Modifier keys are released afterwards (Reset-KeyboardModifiers).

	.PARAMETER WindowHandle
		Handle of the browser window.

	.PARAMETER FromIndex
		Current zero-based index of the tab to move.

	.PARAMETER ToIndex
		Zero-based index the tab should end at.

	.OUTPUTS
		Boolean. $true when the tab ended at `ToIndex`, otherwise $false.

	.EXAMPLE
		Move-BrowserTab -WindowHandle $handle -FromIndex 2 -ToIndex 0
		Moves the third tab of the window to the front.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory)]
		[IntPtr]$WindowHandle,

		[Parameter(Mandatory)]
		[int]$FromIndex,

		[Parameter(Mandatory)]
		[int]$ToIndex
	)

	if ($FromIndex -eq $ToIndex) {
		return $true
	}

	$tabs = @(Get-BrowserTab -WindowHandle $WindowHandle)
	if ($FromIndex -lt 0 -or $ToIndex -lt 0 -or $FromIndex -ge $tabs.Count -or $ToIndex -ge $tabs.Count) {
		Write-LogDebug "  [Move-BrowserTab] Index out of range (from $FromIndex to $ToIndex, $($tabs.Count) tab(s))" -Style Warning
		return $false
	}

	if (-not (Select-BrowserTab -Tab $tabs[$FromIndex])) {
		return $false
	}

	$keyDelayMs = if ($script:WindowModuleDelays -and $script:WindowModuleDelays.KeyboardShortcutMs) { [int]$script:WindowModuleDelays.KeyboardShortcutMs } else { 100 }

	$currentIndex = $FromIndex
	# One keystroke per position, plus slack: a move that wanders never loops.
	$stepsLeft = [Math]::Abs($FromIndex - $ToIndex) + 2
	try {
		while ($currentIndex -ne $ToIndex) {
			if ($stepsLeft-- -le 0) {
				Write-LogDebug "  [Move-BrowserTab] Tab did not reach index $ToIndex (at $currentIndex) - stopping" -Style Warning
				return $false
			}

			if (-not (Confirm-WindowForeground -WindowHandle $WindowHandle)) {
				Write-LogDebug "  [Move-BrowserTab] Could not confirm focus on window [$WindowHandle] - no key sent" -Style Warning
				return $false
			}

			$KeySequence = if ($ToIndex -lt $currentIndex) { '^+{PGUP}' } else { '^+{PGDN}' }
			Send-KeyStroke -KeySequence $KeySequence
			Start-Sleep -Milliseconds $keyDelayMs

			$selectedTab = @(Get-BrowserTab -WindowHandle $WindowHandle) | Where-Object { $_.IsSelected } | Select-Object -First 1
			if (-not $selectedTab -or $selectedTab.Index -eq $currentIndex) {
				Write-LogDebug "  [Move-BrowserTab] Tab did not move from index $currentIndex - stopping" -Style Warning
				return $false
			}
			$currentIndex = $selectedTab.Index
		}
		return $true
	}
	finally {
		if (Get-Command Reset-KeyboardModifiers -ErrorAction SilentlyContinue) {
			$null = Reset-KeyboardModifiers
		}
	}
}
