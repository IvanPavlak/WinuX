function Save-WindowLock {
	<#
	.SYNOPSIS
		Writes the window locks, replacing the ones stored before.

	.DESCRIPTION
		Writes to a temporary file next to the real one and moves it into place, so a Kill-All that
		reads the locks at the same moment sees the old list or the new one, never half of one. A failed
		write throws, because the caller must not say that a window is locked when it is not.

	.PARAMETER Lock
		Every lock to keep. An empty array releases them all.

	.PARAMETER Path
		Full path of the lock file. Defaults to Get-WindowLockPath.

	.EXAMPLE
		Save-WindowLock -Lock @()
		Releases every lock.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[object[]]$Lock,

		[Parameter()]
		[string]$Path = (Get-WindowLockPath)
	)

	$directory = Split-Path -Path $Path -Parent
	if (-not (Test-Path -LiteralPath $directory)) {
		New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop | Out-Null
	}

	$temporaryPath = "$Path.$PID.tmp"
	Set-Content -LiteralPath $temporaryPath -Value (ConvertTo-Json -InputObject @{ Locks = @($Lock) } -Depth 5) -Encoding utf8 -ErrorAction Stop
	Move-Item -LiteralPath $temporaryPath -Destination $Path -Force -ErrorAction Stop
}
