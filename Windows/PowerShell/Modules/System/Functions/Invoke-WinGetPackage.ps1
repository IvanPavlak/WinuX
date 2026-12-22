function Invoke-WinGetPackage {
	<#
	.SYNOPSIS
		Installs or updates one app with winget and reports what happened, in one result object.

	.DESCRIPTION
		The single place `Install-WinGetApps` and `Upgrade-All` run a winget install or upgrade through.
		winget's output is shown as it runs. Two refusals are answered with another attempt instead of
		being reported straight away:

		- 0x8a15007d: the app is installed per user, and winget does not touch such an app from an
		  Administrator shell. The same command runs once more without Administrator privileges,
		  through `Invoke-UnelevatedCommand`.
		- 0x8a15002b on an update: winget lists an update but finds no installer for this machine. That
		  is what it answers when an app ships one installer per language and none is in a language
		  Windows is set to. The update is tried again with the English installer (`--locale en`, then
		  `en-US`, since winget matches the tag exactly).

		Every other exit code is returned with winget's own description of it (`winget error`).

		An install with -Scope user runs without Administrator privileges from the start, so the app
		ends up in the signed-in user's profile.

		Throws nothing for a failed app: the caller goes on with the next one.

	.PARAMETER AppId
		The app to install or update: its winget ID or, for an install, any name `winget install` finds
		exactly one app for.

	.PARAMETER Action
		"Install" or "Upgrade".

	.PARAMETER Version
		Version to install. Omit for the latest.

	.PARAMETER Scope
		"machine" or "user", for an install. Omit to leave the choice to winget. An update always stays
		where the app is installed.

	.PARAMETER Source
		The winget source to use: "winget" or "msstore". Omit to search all.

	.PARAMETER Interactive
		Let the installer show its own window and ask its questions.

	.OUTPUTS
		[pscustomobject] with Manager, App, Action, Outcome (Installed, Updated, Current, NotSupported or
		Failed), ExitCode, Reason (empty on success) and Unelevated (the last attempt ran without
		Administrator privileges).

	.EXAMPLE
		Invoke-WinGetPackage -AppId "sharkdp.fd" -Action Upgrade
		Updates one app, wherever it is installed.

	.EXAMPLE
		Invoke-WinGetPackage -AppId "Git.Git" -Action Install -Scope machine -Source winget
		Installs one app for every user of the computer.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param (
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$AppId,

		[Parameter(Mandatory = $true, Position = 1)]
		[ValidateSet('Install', 'Upgrade')]
		[string]$Action,

		[Parameter()]
		[string]$Version,

		[Parameter()]
		[ValidateSet('machine', 'user')]
		[string]$Scope,

		[Parameter()]
		[string]$Source,

		[Parameter()]
		[switch]$Interactive
	)

	$refusedElevated = -1978335107    # 0x8a15007d
	$noApplicableUpdate = -1978335189 # 0x8a15002b
	$alreadyInstalled = -1978335135   # 0x8a150061
	$installerFailed = -1978335226    # 0x8a150006
	# Done, once the PC restarts (0x8a150109, 0x8a15010b).
	$doneAfterRestart = -1978334967, -1978334965
	# A different install technology (0x8a15008e), or an installer that cannot upgrade (0x8a150114).
	$cannotUpgrade = -1978335090, -1978334956

	# An install takes the name the way the app lists always did, so a list that names an app by its
	# moniker keeps working; an update names an app read from winget itself, so it is matched exactly.
	if ($Action -eq 'Install') {
		$arguments = @('install', $AppId)
		if ($Version) { $arguments += '--version', $Version }
		if ($Scope) { $arguments += '--scope', $Scope }
	}
	else {
		$arguments = @('upgrade', '--id', $AppId, '--exact', '--include-unknown')
		if (-not $Interactive) { $arguments += '--silent' }
	}
	if ($Source) { $arguments += '--source', $Source }
	$arguments += '--accept-package-agreements', '--accept-source-agreements'
	# --disable-interactivity and -i exclude each other.
	$arguments += if ($Interactive) { '--interactive' } else { '--disable-interactivity' }

	$isElevated = [bool](Test-AdminPrivileges -CheckOnly)
	$unelevated = $isElevated -and $Action -eq 'Install' -and $Scope -eq 'user'
	$locales = [System.Collections.Generic.Queue[string]]::new([string[]]@('en', 'en-US'))
	$localeArguments = @()

	while ($true) {
		$output = @()
		$exitCode = $null
		$reason = ''

		if ($unelevated) {
			Write-LogStep "Running winget for [$AppId] without Administrator privileges..."
			try {
				$run = Invoke-UnelevatedCommand -FilePath 'winget' -ArgumentList ($arguments + $localeArguments)
				$output = @($run.Output)
				$exitCode = $run.ExitCode
				if ($run.TimedOut) { $reason = 'winget did not finish in time and was stopped' }
				$output | Out-Host
			}
			catch {
				$reason = $_.Exception.Message
			}
		}
		else {
			$lines = [System.Collections.Generic.List[string]]::new()
			$runArguments = $arguments + $localeArguments
			# Through the pipeline, so nothing winget prints ends up in this function's own output.
			& winget @runArguments 2>&1 | ForEach-Object {
				$line = "$_".TrimEnd()
				# Blank lines, the spinner and the progress bar.
				if ($line -notmatch '^\s*[-\\|/]?$' -and $line -notmatch '[\u2588\u2592]') {
					$lines.Add($line)
					$line
				}
			} | Out-Host
			$exitCode = $LASTEXITCODE
			$output = @($lines)
		}

		if ($exitCode -eq $refusedElevated -and $isElevated -and -not $unelevated) {
			$unelevated = $true
			continue
		}
		if ($exitCode -eq $noApplicableUpdate -and $Action -eq 'Upgrade' -and $locales.Count -gt 0) {
			$localeArguments = @('--locale', $locales.Dequeue())
			Write-LogStep "No installer of [$AppId] fits the languages of Windows - trying [$($localeArguments[1])]..."
			continue
		}
		break
	}

	$outcome = if ($null -eq $exitCode) { 'Failed' }
	elseif ($exitCode -eq 0 -or $exitCode -in $doneAfterRestart) { if ($Action -eq 'Install') { 'Installed' } else { 'Updated' } }
	# An install of an app that is already there turns into an update, so these mean it is current.
	elseif ($Action -eq 'Install' -and $exitCode -in $noApplicableUpdate, $alreadyInstalled) { 'Current' }
	elseif ($exitCode -eq $noApplicableUpdate -or $exitCode -in $cannotUpgrade) { 'NotSupported' }
	else { 'Failed' }

	if ($null -ne $exitCode -and $exitCode -ne 0 -and $outcome -ne 'Current') {
		try {
			# The first line repeats the code and its constant; the description follows.
			$reason = (@(Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'error', "--input=$exitCode", '--disable-interactivity') | Select-Object -Skip 1) -join ' '
		}
		catch {
			$reason = ''
		}
		# "Running the installer failed" says nothing on its own: winget's last line has the
		# installer's own exit code.
		if (-not $reason -or $exitCode -eq $installerFailed) {
			$reason = (@($reason, ($output | Select-Object -Last 1)) | Where-Object { $_ }) -join ' - '
		}
	}

	[pscustomobject]@{
		Manager    = 'WinGet'
		App        = $AppId
		Action     = $Action
		Outcome    = $outcome
		ExitCode   = $exitCode
		Reason     = $reason
		Unelevated = $unelevated
	}
}
