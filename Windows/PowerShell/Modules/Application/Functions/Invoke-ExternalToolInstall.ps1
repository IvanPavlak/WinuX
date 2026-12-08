function Invoke-ExternalToolInstall {
	<#
	.SYNOPSIS
		Installs one package with winget, scoop or choco and returns the exit code.

	.DESCRIPTION
		Runs the install inline, with no time limit, and shows the installer's own output as
		it comes (it is written to the host, so it never becomes the output of the command
		that asked for the tool):

		- WinGet: `winget install --id <Id> --exact --source winget --accept-package-agreements
		  --accept-source-agreements --disable-interactivity`
		- Scoop: `scoop install <Id>`
		- Chocolatey: `choco install <Id> -y`

		Always the latest version; nothing is pinned and no app list is touched. No elevation
		is requested here: a package that needs it raises its own prompt.

		The exit code alone does not say whether the tool is usable (winget returns non-zero
		for more than failures), so the caller checks for the tool afterwards.
		Confirm-ExternalTool is that caller; this is the only function that starts an
		installer on its behalf.

	.PARAMETER PackageManager
		"WinGet", "Scoop" or "Chocolatey".

	.PARAMETER Id
		The package id in that package manager (for example "yt-dlp.yt-dlp").

	.OUTPUTS
		[int] The installer's exit code.

	.EXAMPLE
		Invoke-ExternalToolInstall -PackageManager WinGet -Id yt-dlp.yt-dlp
		Installs yt-dlp with winget and returns winget's exit code.
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateSet('WinGet', 'Scoop', 'Chocolatey')]
		[string]$PackageManager,

		[Parameter(Mandatory = $true, Position = 1)]
		[ValidateNotNullOrEmpty()]
		[string]$Id
	)

	# scoop is a script: it leaves $LASTEXITCODE alone when it succeeds.
	$global:LASTEXITCODE = 0

	switch ($PackageManager) {
		'WinGet' { winget install --id $Id --exact --source winget --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Host }
		'Scoop' { scoop install $Id | Out-Host }
		'Chocolatey' { choco install $Id -y | Out-Host }
	}

	return [int]$global:LASTEXITCODE
}
