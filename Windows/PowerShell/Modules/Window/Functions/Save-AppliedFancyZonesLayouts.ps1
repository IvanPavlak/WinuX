function Save-AppliedFancyZonesLayouts {
	<#
	.SYNOPSIS
		Replaces the entries of FancyZones' applied-layouts.json in one atomic write FancyZones notices.

	.DESCRIPTION
		The write half shared by Write-AppliedFancyZonesLayouts and Repair-FancyZonesMonitorIdentity.
		The entries are serialized the way FancyZones writes them (one compact line, the array under
		"applied-layouts") into a temporary file in the same directory, which then replaces
		applied-layouts.json. The replace is retried once after 50 ms while another process holds the
		file open; only when both attempts fail is the file written in place as a last resort. The
		file's last-write time is bumped afterwards, because the FancyZones watcher only wakes on
		last-write-time changes and a rename alone would go unnoticed. The module's cached copy of the
		file (Get-AppliedFancyZonesState) is dropped, since it now describes a stale file.

		It writes what it is given: reading the file first, and leaving a file that does not parse
		alone, is the caller's part.

	.PARAMETER Entries
		Every entry the file should hold, each with a device and an applied-layout block.

	.PARAMETER AppliedLayoutsPath
		Path of applied-layouts.json. Defaults to the FancyZones data directory under %LOCALAPPDATA%.

	.OUTPUTS
		PSCustomObject with Written (bool), WrittenAtUtc (the last-write time stamped on the file, or
		$null) and Error (the message of a failed write, or $null).

	.EXAMPLE
		$saved = Save-AppliedFancyZonesLayouts -Entries $entries
		if (-not $saved.Written) { Write-LogDebug $saved.Error }
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[object[]]$Entries,

		[Parameter()]
		[string]$AppliedLayoutsPath
	)

	if ([string]::IsNullOrWhiteSpace($AppliedLayoutsPath)) {
		$AppliedLayoutsPath = Join-Path $env:LOCALAPPDATA "Microsoft\PowerToys\FancyZones\applied-layouts.json"
	}

	# Same shape FancyZones writes: one compact line, the array under "applied-layouts".
	$json = [PSCustomObject]@{ 'applied-layouts' = [object[]]$Entries } | ConvertTo-Json -Depth 10 -Compress
	$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
	$tempPath = "$AppliedLayoutsPath.$PID.tmp"
	$writtenAtUtc = $null

	try {
		[System.IO.File]::WriteAllText($tempPath, $json, $utf8NoBom)

		# ReplaceFile is atomic: a reader sees either the old file or the new one, never a torn
		# write. It fails while another process holds the file open; FancyZones holds it only for
		# the length of a read, so one short retry covers that, then an in-place write is the
		# last resort.
		$replaced = $false
		for ($attempt = 0; $attempt -lt 2 -and -not $replaced; $attempt++) {
			try {
				[System.IO.File]::Replace($tempPath, $AppliedLayoutsPath, $null)
				$replaced = $true
			}
			catch {
				Start-Sleep -Milliseconds 50
			}
		}
		if (-not $replaced) {
			[System.IO.File]::WriteAllText($AppliedLayoutsPath, $json, $utf8NoBom)
			Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
		}

		# The FancyZones file watcher (a WIL folder change reader on LastWriteTime) compares the
		# file's last-write time with the one it saw last; a rename does not change that time,
		# so stamp it explicitly. This is also the mark Test-AppliedFancyZonesLayouts waits past.
		$writtenAtUtc = [datetime]::UtcNow
		[System.IO.File]::SetLastWriteTimeUtc($AppliedLayoutsPath, $writtenAtUtc)
	}
	catch {
		if (Test-Path -LiteralPath $tempPath) {
			Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
		}
		Write-LogDebug "  Could not write applied-layouts.json: $($_.Exception.Message)" -Style Warning
		return [PSCustomObject]@{ Written = $false; WrittenAtUtc = $null; Error = $_.Exception.Message }
	}

	# The module cache now describes a stale file.
	if ($script:AppliedLayoutsCache) {
		$script:AppliedLayoutsCache.Data = $null
		$script:AppliedLayoutsCache.Timestamp = [datetime]::MinValue
	}

	return [PSCustomObject]@{ Written = $true; WrittenAtUtc = $writtenAtUtc; Error = $null }
}
