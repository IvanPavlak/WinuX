function Get-WinGetInstalledApps {
	<#
	.SYNOPSIS
		Lists the installed apps winget can manage, each with its version, source and whether an update is listed.

	.DESCRIPTION
		Reads the installed apps from `winget export`, which writes JSON, and marks the ones that appear
		in `winget upgrade --include-unknown`. Both calls go through `Invoke-PackageManagerCommand`.

		`winget upgrade` prints a table whose headers and columns depend on the installed language, so it
		is never parsed by position: an app has an update when its ID appears in the table as a whole
		whitespace-delimited token, the way `Get-WinGetPinnedIds` reads the pins. winget does not shorten
		a table it writes to a pipe; if a shortened cell does appear, it is reported, since the app
		behind it would otherwise be passed over in silence.

		An app with a blocking pin is not in winget's update list, so UpdateAvailable is false for it.
		Apps winget only updates when named (its "require explicit targeting" list) are included.

		Throws when either list cannot be read, so a failed read never looks like "nothing installed" or
		"nothing to update".

	.OUTPUTS
		[pscustomobject] per app: Id, Version, Source ("winget", "msstore") and UpdateAvailable.

	.EXAMPLE
		Get-WinGetInstalledApps | Where-Object UpdateAvailable
		The apps winget has an update for.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param ()

	$exportFile = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "WinuX-WinGetExport_$([guid]::NewGuid().ToString('N')).json"
	try {
		Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'export', '--output', $exportFile, '--include-versions', '--accept-source-agreements', '--disable-interactivity' -TimeoutSeconds 180 | Out-Null
		if (-not (Test-Path -LiteralPath $exportFile)) { throw "winget export wrote no list (exit code $LASTEXITCODE)" }
		$export = Get-Content -LiteralPath $exportFile -Raw -Encoding utf8 | ConvertFrom-Json -ErrorAction Stop
	}
	finally {
		Remove-Item -LiteralPath $exportFile -Force -Confirm:$false -ErrorAction SilentlyContinue
	}

	$updateLines = @(Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'upgrade', '--include-unknown', '--accept-source-agreements', '--disable-interactivity' -TimeoutSeconds 180)

	# 0x8a150014 (no packages found) and 0x8a15002b (no applicable update) both mean an empty list.
	if ($LASTEXITCODE -notin 0, -1978335212, -1978335189) {
		throw "winget upgrade could not list the updates (exit code $LASTEXITCODE)"
	}

	if ($updateLines -match [char]0x2026) {
		Write-LogWarning "winget shortened part of its update list - an app with a long ID may be missing from this run"
	}

	$tokens = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($line in $updateLines) {
		foreach ($token in ("$line" -split '\s+')) { if ($token) { $null = $tokens.Add($token) } }
	}

	foreach ($source in $export.Sources) {
		foreach ($package in $source.Packages) {
			[pscustomobject]@{
				Id              = [string]$package.PackageIdentifier
				Version         = [string]$package.Version
				Source          = [string]$source.SourceDetails.Name
				UpdateAvailable = $tokens.Contains([string]$package.PackageIdentifier)
			}
		}
	}
}
