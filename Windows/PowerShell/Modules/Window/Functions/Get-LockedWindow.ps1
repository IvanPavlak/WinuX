function Get-LockedWindow {
	<#
	.SYNOPSIS
		Lists the windows that are locked right now.

	.DESCRIPTION
		What Kill-All and Close-Workspace ask before they close anything. A window is locked when its
		handle was recorded by Lock-Windows and it still exists, whatever its title says by now, or
		when its title or process name matches a locked text. An app hidden in the tray keeps its window
		and stays in the list.

		Without locks nothing is enumerated, so asking costs next to nothing.

	.PARAMETER Lock
		The locks to go by. Defaults to every lock that still holds (Get-WindowLock).

	.OUTPUTS
		One object per window: Handle, ProcessId, ProcessName, Title (the current one while the window
		is on screen) and Lock, the first lock that covers it.

	.EXAMPLE
		Get-LockedWindow | Format-Table ProcessName, Title
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter()]
		[AllowEmptyCollection()]
		[object[]]$Lock = @(Get-WindowLock)
	)

	if (@($Lock).Count -eq 0) { return }

	$openWindows = @(Get-LockableWindow)
	$listed = [System.Collections.Generic.HashSet[int64]]::new()

	foreach ($entry in $Lock) {
		$covered = @($entry.Windows | Where-Object { $_ -and (Test-WindowExists -Handle ([IntPtr][int64]$_.Handle) -ProcessId $_.ProcessId) })
		if ($entry.Pattern) {
			$covered += @($openWindows | Where-Object { Test-WindowLockMatch -Window $_ -Pattern $entry.Pattern })
		}

		foreach ($window in $covered) {
			if (-not $listed.Add([int64]$window.Handle)) { continue }

			$current = $openWindows | Where-Object { $_.Handle -eq [int64]$window.Handle } | Select-Object -First 1
			[PSCustomObject]@{
				Handle      = [int64]$window.Handle
				ProcessId   = [int]$window.ProcessId
				ProcessName = [string]$window.ProcessName
				Title       = if ($current) { $current.Title } else { [string]$window.Title }
				Lock        = $entry
			}
		}
	}
}
