function Configure-NuGetConfig {
	<#
    .SYNOPSIS
        Configures NuGet package source settings.

    .DESCRIPTION
        Copies a NuGet.config file from the WinuX repository to the user's AppData NuGet
        folder. The source and destination paths are read from `MachineSpecificPaths.NuGetConfig`
        (the expanded `PathTemplates.NuGetConfig`).

        When the destination already exists and `-Override` is not set, its packageSources are
        compared with the template's by key and URL: a match returns without changes, any
        missing, extra or differing source triggers a reconfigure. Without a readable template
        it warns to use `-Override` and returns.

        A reconfigure prompts for the GitHub username and personal access token (the token as a
        secure string), substitutes them for the `[Username]` and `[Token]` placeholders in the
        template, and writes the result as UTF-8. An existing real (non-symlink) destination
        file is first copied into the backup sink (Backup-RepositoryItem, category System, key
        NuGetConfig) with every ClearTextPassword and Password value replaced by REDACTED, so the
        undo keeps the sources but never a token; if that backup fails the write is skipped. A
        token with whitespace in it is asked again: GitHub tokens have none, so it is something
        else pasted by mistake.

    .PARAMETER Override
        Force reconfiguration of NuGet settings even if already configured.

    .PARAMETER UserName
        The GitHub username, given in advance instead of asked.

    .PARAMETER AccessToken
        The GitHub personal access token as a secure string, given in advance instead of asked. One
        that is empty skips the step, one with whitespace in it is reported; both change nothing.

    .PARAMETER AskOnly
        Asks for the username and token when a run would need them and returns them as a hashtable
        of parameters for the real run (the token as a secure string). Enter at either question
        skips the step: the token is then empty. Writes nothing. Used by Request-BootstrapAnswers.

    .PARAMETER BackupRoot
        Root of the unified backup sink an existing real config is copied into before it is
        overwritten. Defaults to <Repo>\Backups\Windows resolved inside Backup-RepositoryItem.

    .EXAMPLE
        Configure-NuGetConfig
        Configures NuGet settings if not already done.

    .EXAMPLE
        Configure-NuGetConfig -Override
        Reconfigures NuGet settings.
    #>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[switch]$Override,

		[Parameter(Mandatory = $false)]
		[string]$UserName,

		[Parameter(Mandatory = $false)]
		[securestring]$AccessToken,

		[Parameter(Mandatory = $false)]
		[switch]$AskOnly,

		[string]$BackupRoot = ""
	)

	if (-not $AskOnly) { Write-LogTitle "NuGet Config Setup" }

	$sourceConfigPath = $MachineSpecificPaths.NuGetConfig.SourcePath
	$destinationPath = $MachineSpecificPaths.NuGetConfig.DestinationPath

	$needsReconfiguration = $false

	if ((Test-Path $destinationPath) -and -not $Override) {
		if (-not $AskOnly) { Write-LogWarning "NuGet config already exists at => [$destinationPath]" }

		if (Test-Path $sourceConfigPath) {
			try {
				[xml]$sourceXml = Get-Content $sourceConfigPath
				[xml]$destXml = Get-Content $destinationPath

				$sourceSources = $sourceXml.configuration.packageSources.add
				$destSources = $destXml.configuration.packageSources.add

				$mismatch = $false

				foreach ($source in $sourceSources) {
					$matchingDest = $destSources | Where-Object { $_.key -eq $source.key }

					if (-not $matchingDest) {
						Write-LogError "Package source [$($source.key)] is missing in the existing config!"
						$mismatch = $true
					}
					elseif ($matchingDest.value -ne $source.value) {
						Write-LogError "Package source [$($source.key)] has different URL:"
						Write-LogError "   Repository => [$($source.value)]"
						Write-LogError "   Actual => [$($matchingDest.value)]"
						$mismatch = $true
					}
				}

				foreach ($dest in $destSources) {
					$matchingSource = $sourceSources | Where-Object { $_.key -eq $dest.key }

					if (-not $matchingSource) {
						Write-LogWarning "Package source [$($dest.key)] exists in actual config but not in repository!"
						$mismatch = $true
					}
				}

				if ($mismatch) {
					Write-LogWarning "Package sources differ between repository and actual config!"
					Write-LogWarning "Proceeding to reconfigure with correct settings..."
					$needsReconfiguration = $true
				}
				else {
					if (-not $AskOnly) { Write-LogSuccess "NuGet config is already correctly configured (package sources match)" }
					return
				}
			}
			catch {
				Write-LogWarning "Could not validate config contents => $($_.Exception.Message)"
				Write-LogWarning "Proceeding to reconfigure..."
				$needsReconfiguration = $true
			}
		}
		else {
			if (-not $AskOnly) { Write-LogWarning "Use [-Override] flag to overwrite existing configuration!" }
			return
		}
	}

	if ($AccessToken -and $AccessToken.Length -eq 0) {
		Write-LogWarning "NuGet config skipped, no token given"
		return
	}

	if ($needsReconfiguration -or $Override) {
		if ((Test-Path $destinationPath) -and -not $AskOnly) {
			Write-LogStep "=> Overriding existing NuGet config at => [$destinationPath]"
		}
	}

	if (-not (Test-Path $sourceConfigPath)) {
		if (-not $AskOnly) { Write-LogError "Source nuget.config not found at => [$sourceConfigPath]" }
		return
	}

	# At the start of a Bootstrap run Enter means no: an empty token makes the real step skip.
	$skipHint = if ($AskOnly) { " (or press Enter to skip)" } else { "" }

	while ([string]::IsNullOrWhiteSpace($username)) {
		$username = Custom-ReadHost "`nEnter GitHub username for NuGet${skipHint}: " -AddNewLine:$false
		if ([string]::IsNullOrWhiteSpace($username)) {
			if ($AskOnly) { return @{ AccessToken = [securestring]::new() } }
			Write-LogError "Username cannot be empty! Try again!"
		}
	}

	$token = ""
	while ([string]::IsNullOrWhiteSpace($token)) {
		$secureToken = $AccessToken ?? (Custom-ReadHost "`nEnter GitHub Personal Access Token (PAT) for NuGet${skipHint}: " -AsSecureString -AddNewLine:$false)
		if ($AskOnly -and $secureToken.Length -eq 0) { return @{ AccessToken = [securestring]::new() } }

		$BSTR = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
		try {
			$token = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($BSTR)

			if ([string]::IsNullOrWhiteSpace($token)) {
				Write-LogError "Token cannot be empty! Try again!"
			}
			elseif ($token -match '\s') {
				# GitHub tokens have no whitespace: one that does is something else pasted by mistake.
				Write-LogError "A token has no spaces - that looks like something else pasted! Try again!"
				$token = ""
			}
		}
		finally {
			[System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($BSTR)
		}

		# A token given in advance would only fail the same way again.
		if ($AccessToken -and [string]::IsNullOrWhiteSpace($token)) {
			Write-LogError "NuGet config not changed"
			return
		}
	}

	if ($AskOnly) { return @{ UserName = $username; AccessToken = $secureToken } }

	$configContent = Get-Content $sourceConfigPath -Raw

	$configContent = $configContent -replace '\[Username\]', $username
	$configContent = $configContent -replace '\[Token\]', $token

	$destinationDir = Split-Path $destinationPath -Parent
	if (-not (Test-Path $destinationDir)) {
		New-Item -Path $destinationDir -ItemType Directory -Force | Out-Null
	}

	# An existing real config may carry sources this template knows nothing about; keep an undo in
	# the unified backup sink before overwriting it. A backup that cannot be taken aborts the write.
	# Its tokens are redacted (every ClearTextPassword and Password value, either attribute order):
	# a copy of a token is a second place it leaks from, and the token is asked again anyway. The
	# redacted copy is made in a temporary folder and removed after.
	$existingConfig = Get-Item -LiteralPath $destinationPath -Force -ErrorAction SilentlyContinue
	if ($existingConfig -and -not $existingConfig.LinkType) {
		$redactedDir = Join-Path ([System.IO.Path]::GetTempPath()) ("nuget-" + [guid]::NewGuid().ToString("N"))
		try {
			New-Item -Path $redactedDir -ItemType Directory -Force | Out-Null
			$redactedPath = Join-Path $redactedDir (Split-Path $destinationPath -Leaf)
			$redacted = [System.IO.File]::ReadAllText($destinationPath)
			$redacted = [regex]::Replace($redacted, '(<add\b[^>]*\bkey="(?:ClearTextPassword|Password)"[^>]*\bvalue=")[^"]*(")', '${1}REDACTED${2}')
			$redacted = [regex]::Replace($redacted, '(<add\b[^>]*\bvalue=")[^"]*("[^>]*\bkey="(?:ClearTextPassword|Password)")', '${1}REDACTED${2}')
			[System.IO.File]::WriteAllText($redactedPath, $redacted, [System.Text.UTF8Encoding]::new($false))
			$backupDir = Backup-RepositoryItem -Path $redactedPath -Category "System" -Key "NuGetConfig" -BackupRoot $BackupRoot
			Write-LogWarning "Backed up existing NuGet config, tokens redacted => [$destinationPath] => [$backupDir]"
		}
		catch {
			Write-LogError "Skipped NuGet config (could not back up the existing file) => [$destinationPath] => $($_.Exception.Message)"
			return
		}
		finally {
			Remove-Item -LiteralPath $redactedDir -Recurse -Force -ErrorAction SilentlyContinue
		}
	}

	$configContent | Set-Content -Path $destinationPath -Encoding UTF8

	Write-LogSuccess "NuGet config successfully created at => [$destinationPath]"
}
