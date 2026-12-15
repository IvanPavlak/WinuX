function Wait-BrowserWindowReady {
	<#
	.SYNOPSIS
		Waits until a browser has at least one visible window.

	.DESCRIPTION
		Polls the window list until at least one window of the given process
		(optionally narrowed by a title regex) is present, or the timeout
		expires. Returns `$true` when a window appeared, `$false` on timeout.

		Used by `Open-Browser`'s `-Instances` mode as a cold-start gate: when
		the browser is not running yet, launches fired while the first instance
		is still bootstrapping are silently dropped (Chromium's process
		singleton is not accepting hand-offs yet). Waiting for the first window
		before bursting the remaining launches makes the requested instance
		count reliable.

	.PARAMETER ProcessName
		Process name (without .exe) whose windows to wait for, e.g. "msedge".

	.PARAMETER TitlePattern
		Optional title regex a window must also match - used to count only the
		browser's own windows (Get-BrowserTitlePattern), not helper windows of
		the same process such as a Picture-in-Picture player.

	.PARAMETER ExcludeHandles
		Window handles that do not count: the browser's windows from before a launch, so the
		wait ends only when the launch's own window has appeared. Used by `Open-Browser` with
		tab-aware matching on, so the next group's in-place repair does not hand its tab to a
		window that is still appearing (the browser puts a new tab into its newest window).

	.PARAMETER TimeoutSeconds
		Maximum time to wait. Defaults to 30 seconds; fast browsers exit the
		poll in well under a second per 250ms tick.

	.PARAMETER Clock
		The wait clock (New-WaitClock) to read and sleep through. Defaults to a
		real one; tests hand in a fake.

	.EXAMPLE
		Wait-BrowserWindowReady -ProcessName "brave"
		Waits until a Brave window exists (or 30s pass).

	.EXAMPLE
		Wait-BrowserWindowReady -ProcessName "msedge" -TitlePattern "Microsoft.{0,2}Edge" -TimeoutSeconds 10
		Waits up to 10s for an Edge window.

	.EXAMPLE
		Wait-BrowserWindowReady -ProcessName "firefox" -ExcludeHandles $handlesBefore -TimeoutSeconds 10
		Waits up to 10s for a Firefox window that was not there before the launch.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$ProcessName,

		[Parameter()]
		[string]$TitlePattern,

		[Parameter()]
		[int]$TimeoutSeconds = 30,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[IntPtr[]]$ExcludeHandles,

		[Parameter()]
		[AllowNull()]
		[object]$Clock
	)

	$appeared = Wait-Until -TimeoutMs ($TimeoutSeconds * 1000) -PollIntervalMs 250 -Clock $Clock -Condition {
		$browserWindows = @(Get-WindowHandle -ProcessName $ProcessName -ErrorAction SilentlyContinue)
		if ($TitlePattern) {
			$browserWindows = @($browserWindows | Where-Object { $_.Title -match $TitlePattern })
		}
		if ($ExcludeHandles) {
			$browserWindows = @($browserWindows | Where-Object { $ExcludeHandles -notcontains $_.Handle })
		}
		return ($browserWindows.Count -gt 0)
	}

	if ($appeared) {
		return $true
	}

	Write-LogDebug " [Wait-BrowserWindowReady] No [$ProcessName] window appeared within [$TimeoutSeconds]s - continuing anyway" -Style Warning
	return $false
}
