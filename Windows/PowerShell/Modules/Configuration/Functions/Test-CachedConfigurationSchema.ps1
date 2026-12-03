function Test-CachedConfigurationSchema {
	<#
	.SYNOPSIS
		Runs Test-ConfigurationSchema on the loaded configuration, or repeats the warnings it gave
		last time when neither the configuration files nor the checking code changed.

	.DESCRIPTION
		The profile checks the configuration against its schema at every shell start. The answer
		depends only on the configuration files and on the code that loads and checks them, yet the
		first call of Test-ConfigurationSchema in a new shell costs about 40 ms (a large function
		compiled for one run). This function keeps the warnings that check wrote in a cache file,
		keyed on the full name, length and last-write time of:

		- the configuration files given as -SourceFile (Configuration.psd1 and
		  Configuration.local.psd1);
		- Test-ConfigurationSchema, Test-ConfigurationKeyPath and this function (Configuration);
		- Test-ConfigValue, Resolve-WorkspaceTemplate and Expand-WorkspaceTemplates (Helper), whose
		  results the check reads.

		On a hit it writes the cached warnings again, word for word, and does not run the check.
		Otherwise it runs Test-ConfigurationSchema, passes its warnings on as they come, and caches
		them. The warnings respect -WarningAction like any other.

		The cache is only used for $global:Configuration as Load-PathConfiguration built it from
		those files; to check any other configuration, call Test-ConfigurationSchema. It is not
		used when WINUX_NO_MODULE_CACHE is 1, and a cache that cannot be read or written is
		ignored: the check then runs as usual.

	.PARAMETER CacheFile
		The cache file, for example Get-WinuXCachePath -Name ConfigurationSchema.psd1.

	.PARAMETER SourceFile
		The configuration files $global:Configuration was loaded from. A file that does not exist
		is part of the key as missing, so creating it later changes the key.

	.OUTPUTS
		None. Writes the schema warnings, if any.

	.EXAMPLE
		Test-CachedConfigurationSchema -CacheFile $cache -SourceFile $config, $localConfig -WarningAction Continue
		Reports the schema problems of the loaded configuration, running the check only when
		something it depends on changed.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$CacheFile,

		[Parameter()]
		[string[]]$SourceFile = @()
	)

	# The check's own warnings go out as they are (under this call's -WarningAction) and are only
	# recorded on the way: writing them again from here would put each one twice into a caller's
	# -WarningVariable, which collects nested warnings too, even silenced ones.
	$runCheck = {
		$found = $null
		Test-ConfigurationSchema -WarningVariable found
		[string[]]@(foreach ($warning in @($found)) { if ($null -ne $warning) { [string]$warning.Message } })
	}

	if ($env:WINUX_NO_MODULE_CACHE -eq "1") {
		$null = & $runCheck
		return
	}

	# Found from this file's folder, which stays the source folder inside a function bundle too.
	$modules = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetDirectoryName($PSScriptRoot))
	$keyFiles = @($SourceFile) + @(
		[System.IO.Path]::Combine($PSScriptRoot, "Test-ConfigurationSchema.ps1")
		[System.IO.Path]::Combine($PSScriptRoot, "Test-ConfigurationKeyPath.ps1")
		[System.IO.Path]::Combine($PSScriptRoot, "Test-CachedConfigurationSchema.ps1")
		[System.IO.Path]::Combine($modules, "Helper", "Functions", "Test-ConfigValue.ps1")
		[System.IO.Path]::Combine($modules, "Helper", "Functions", "Resolve-WorkspaceTemplate.ps1")
		[System.IO.Path]::Combine($modules, "Helper", "Functions", "Expand-WorkspaceTemplates.ps1")
	)
	$key = @(foreach ($path in $keyFiles) {
			if (-not $path) { continue }
			$item = [System.IO.FileInfo]::new($path)
			if ($item.Exists) { "{0}|{1}|{2}" -f $item.FullName, $item.Length, $item.LastWriteTimeUtc.Ticks } else { "$path|missing" }
		}) -join "`n"

	try {
		if ([System.IO.File]::Exists($CacheFile)) {
			$cached = Import-PowerShellDataFile -LiteralPath $CacheFile -ErrorAction Stop
			if ($cached -is [hashtable] -and $cached['Key'] -ceq $key) {
				foreach ($message in @($cached['Warnings'])) {
					if (-not [string]::IsNullOrEmpty($message)) { Write-Warning $message }
				}
				return
			}
		}
	}
	catch {
		# Unreadable: checked again below and written afresh.
	}

	$messages = & $runCheck

	$temporary = "$CacheFile.$PID.tmp"
	try {
		# Single-quoted literals; PowerShell treats the typographic single quotes as quotes too.
		$quote = { param($text) "'" + [regex]::Replace($text, "['‘’‚‛]", '$0$0') + "'" }
		$warningList = @(foreach ($message in $messages) { & $quote $message }) -join ", "
		$text = "@{`r`n`tKey = $(& $quote $key)`r`n`tWarnings = @($warningList)`r`n}`r`n"
		[void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($CacheFile))
		[System.IO.File]::WriteAllText($temporary, $text, [System.Text.UTF8Encoding]::new($true))
		[System.IO.File]::Move($temporary, $CacheFile, $true)
	}
	catch {
		# Not cached this time; the next shell checks again.
	}
	finally {
		if ([System.IO.File]::Exists($temporary)) { [System.IO.File]::Delete($temporary) }
	}
}
