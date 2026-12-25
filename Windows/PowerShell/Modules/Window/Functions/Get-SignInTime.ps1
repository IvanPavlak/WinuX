function Get-SignInTime {
	<#
	.SYNOPSIS
		Tells when the user signed in to this Windows session, in UTC.

	.DESCRIPTION
		What a lock made with Lock-Windows -Until Login is measured against. Windows keeps the time per
		session, and it moves on every sign-out, restart and shutdown - a Fast Startup shutdown included,
		because that signs the user out and only hibernates the system. Locking the screen or
		reconnecting to a remote session does not move it.

		When Windows does not answer, the time the machine started is used instead.

	.PARAMETER BootTime
		The fallback, in UTC. Defaults to the current time minus the system's uptime.

	.OUTPUTS
		[datetime] The sign-in time, in UTC.

	.EXAMPLE
		(Get-SignInTime).ToLocalTime()
		Shows when you signed in.
	#>
	[CmdletBinding()]
	[OutputType([datetime])]
	param(
		[Parameter()]
		[datetime]$BootTime = [datetime]::UtcNow.AddMilliseconds(-[Environment]::TickCount64)
	)

	try {
		$signedIn = [WindowModule.Native]::GetSessionLogonTimeUtc()
		if ($signedIn) { return $signedIn }
	}
	catch {
		# A shell that loaded the Window types before this method existed has no newer copy of them.
		Write-LogDebug " [Get-SignInTime] No sign-in time => $($_.Exception.Message)" -Style Warning
	}

	return $BootTime
}
