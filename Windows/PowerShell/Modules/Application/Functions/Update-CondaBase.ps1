function Update-CondaBase {
	<#
	.SYNOPSIS
		Updates conda in the base environment to the newest version offered.

	.DESCRIPTION
		Asks for the newest version by number (conda install -n base -c defaults conda=<version> -y).
		`conda update` alone can answer "All requested packages already installed" with exit code 0
		while a newer version exists, and then never moves.

		The newest version is the highest one `conda search -c defaults conda --json` lists. When base
		has it already, nothing is installed. When the install fails, for example because the newest
		conda does not support the Python of base, `conda update -n base -c defaults conda -y` runs
		instead.

		The version conda reports afterwards decides the result, not the exit codes. Returns $true when
		base has the newest version, and $false, with a warning, when it does not or when a version
		cannot be read. Never throws for a conda failure.

		Create-CondaEnvironments runs it when CondaUpdateBase is on.

	.PARAMETER CondaExe
		The full path of conda.exe.

	.PARAMETER DryRun
		Reads both versions and prints the install command, but installs nothing. Returns $true when
		both could be read.

	.EXAMPLE
		Update-CondaBase -CondaExe "$env:Conda\Scripts\conda.exe"
		Updates conda in base when a newer version is offered.

	.EXAMPLE
		Update-CondaBase -CondaExe "$env:Conda\Scripts\conda.exe" -DryRun
		Shows the command an update would run.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$CondaExe,

		[Parameter()]
		[switch]$DryRun
	)

	$versionPattern = '(?m)^conda (\d+(\.\d+)+)\s*$'

	$installed = $null
	if ((& $CondaExe --version 2>$null | Out-String) -match $versionPattern) {
		$installed = $Matches[1] -as [version]
	}
	if (-not $installed) {
		Write-LogWarning "Could not read the installed conda version => conda not updated!"
		return $false
	}

	# On a failure conda prints JSON too, with the reason in `message`.
	$search = $null
	$reason = "no version list"
	try {
		$search = & $CondaExe search -c defaults conda --json 2>$null | Out-String | ConvertFrom-Json -AsHashtable -ErrorAction Stop
		if ($search.message) { $reason = $search.message }
	}
	catch {
		Write-LogDebug "conda search printed no JSON => $($_.Exception.Message)"
	}

	# Compared as versions (26.11 is newer than 26.9); one that is not plain numbers, such as a
	# release candidate, is left out.
	$newest = $search.conda.version | ForEach-Object { $_ -as [version] } | Sort-Object -Descending | Select-Object -First 1
	if (-not $newest) {
		Write-LogWarning "Could not find the newest conda version => conda not updated: $reason"
		return $false
	}

	if ($installed -ge $newest) {
		Write-LogSuccess " conda is already the newest version => [$installed]"
		return $true
	}

	if ($DryRun) {
		Write-LogStep " conda install -n base -c defaults conda=$newest -y"
		return $true
	}

	Write-LogStep " Updating conda [$installed] => [$newest]..."
	Invoke-LoggedCommand { & $CondaExe install -n base -c defaults "conda=$newest" -y 2>&1 }
	if ($LASTEXITCODE -ne 0) {
		Write-LogWarning "conda $newest could not be installed in base, trying conda update!"
		Invoke-LoggedCommand { & $CondaExe update -n base -c defaults conda -y 2>&1 }
	}

	$current = $null
	if ((& $CondaExe --version 2>$null | Out-String) -match $versionPattern) {
		$current = $Matches[1] -as [version]
	}
	if ($current -and $current -ge $newest) {
		Write-LogSuccess " Updated conda => [$current]"
		return $true
	}

	Write-LogWarning "conda in base is [$($current ?? 'unreadable')], the newest is [$newest]!"
	return $false
}
