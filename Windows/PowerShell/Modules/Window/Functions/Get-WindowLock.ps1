function Get-WindowLock {
	<#
	.SYNOPSIS
		Reads the window locks that still hold.

	.DESCRIPTION
		Lock-Windows stores each lock with its end, and nothing has to run at that moment: a lock that
		has ended is left out here, and disappears from the file the next time locks are saved.

		- A Session lock ends with the shell it was made in. The shell's start time is compared too,
		  so another process that got the same ID does not keep it.
		- A Login lock ends when the user signs out, which a restart or a shutdown does as well
		  (Get-SignInTime).
		- A window picked in the menu also ends with that window. A lock on a text stays, because a
		  matching window can be opened later.

	.PARAMETER Path
		Full path of the lock file. Defaults to Get-WindowLockPath.

	.OUTPUTS
		One object per lock: Name, Pattern (empty for a picked window), Until, CreatedUtc, ShellId,
		ShellStartUtc and Windows (Handle, ProcessId, ProcessName, Title as they were when locked).

	.EXAMPLE
		Get-WindowLock | Format-Table Name, Until, CreatedUtc
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter()]
		[string]$Path = (Get-WindowLockPath)
	)

	if (-not (Test-Path -LiteralPath $Path)) { return }

	try {
		$stored = @((Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop).Locks | Where-Object { $_ })
	}
	catch {
		Write-LogWarning "The window locks could not be read, so no window is locked => $($_.Exception.Message)"
		return
	}

	if ($stored.Count -eq 0) { return }
	$signedIn = Get-SignInTime

	foreach ($lock in $stored) {
		if (([datetime]$lock.CreatedUtc).ToUniversalTime() -lt $signedIn) { continue }

		if ($lock.Until -eq 'Session') {
			$shell = Get-Process -Id $lock.ShellId -ErrorAction SilentlyContinue
			if (-not $shell) { continue }

			# An elevated shell can hide its start time from this one. It is running, so the lock holds.
			$shellStart = try { $shell.StartTime } catch { $null }
			if ($shellStart -and [math]::Abs(($shellStart.ToUniversalTime() - ([datetime]$lock.ShellStartUtc).ToUniversalTime()).TotalSeconds) -gt 1) { continue }
		}

		if (-not $lock.Pattern) {
			$existing = @($lock.Windows | Where-Object { $_ -and (Test-WindowExists -Handle ([IntPtr][int64]$_.Handle) -ProcessId $_.ProcessId) })
			if ($existing.Count -eq 0) { continue }
		}

		$lock
	}
}
