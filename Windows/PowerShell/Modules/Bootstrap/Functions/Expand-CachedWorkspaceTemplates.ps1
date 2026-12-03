function Expand-CachedWorkspaceTemplates {
	<#
	.SYNOPSIS
		Expand-WorkspaceTemplates through a cache file, so a shell start reads the expanded
		workspaces back instead of expanding them again.

	.DESCRIPTION
		Expanding the templated WorkspaceActions entries was measured at 230-330 ms on every call
		with fifteen templated workspaces - the work itself, not a first-call cost - and the profile
		paid it on every shell start for something only Open-Workspace and its kin read. Its result
		depends only on the configuration files and the expanding code, so it is cached.

		The cache file holds a key and the three values Expand-WorkspaceTemplates leaves in the
		configuration: the expanded WorkspaceActions, WorkspaceTemplateEntries (stored as a list of
		Name / Definition pairs, because a data file cannot hold an ordered dictionary) and
		WorkspaceTemplateErrors. The key lists the path, length and last-write time of every
		-SourceFile and of the files that define Expand-WorkspaceTemplates,
		Resolve-WorkspaceTemplate, ConvertTo-PowerShellDataLiteral and this function, so editing a
		configuration file or the expanding code invalidates it.

		- Hit: the cached values are put into the configuration and the errors are reported as
		  Expand-WorkspaceTemplates reports them (unless -Quiet).
		- Miss, unreadable or torn file: Expand-WorkspaceTemplates runs as before and the result is
		  written for the next start. The write goes to a temporary file in the same folder that is
		  then moved over the cache in one step, so shells starting at the same time never read a
		  half-written cache. A value a data file cannot hold exactly makes the write fail quietly;
		  the expansion is still used.

		A configuration with no WorkspaceActions, or one already expanded (it carries
		WorkspaceTemplateEntries), goes straight to Expand-WorkspaceTemplates without the cache.

	.PARAMETER Configuration
		The merged configuration to expand into.

	.PARAMETER CacheFile
		The cache file to read and write.

	.PARAMETER SourceFile
		The files the configuration was read from (Configuration.psd1, Configuration.local.psd1).
		A file that does not exist counts as part of the key too, so creating it invalidates the
		cache.

	.PARAMETER Quiet
		Do not report the expansion errors (passed to Expand-WorkspaceTemplates on a miss).

	.OUTPUTS
		[pscustomobject] with Expanded and Errors, like Expand-WorkspaceTemplates, plus CacheHit.

	.EXAMPLE
		Expand-CachedWorkspaceTemplates -Configuration $global:Configuration -CacheFile $cache -SourceFile $base, $local -Quiet
		Expanded from the cache when neither file nor the expanding code changed since it was written.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[hashtable]$Configuration,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$CacheFile,

		[Parameter()]
		[string[]]$SourceFile = @(),

		[Parameter()]
		[switch]$Quiet
	)

	if (-not $Configuration.Contains('WorkspaceActions') -or $Configuration.Contains('WorkspaceTemplateEntries')) {
		$summary = Expand-WorkspaceTemplates -Configuration $Configuration -Quiet:$Quiet
		$summary | Add-Member -NotePropertyName CacheHit -NotePropertyValue $false -Force
		return $summary
	}

	# The key: every file whose change could change the result.
	$keyFiles = [System.Collections.Generic.List[string]]::new()
	foreach ($path in $SourceFile) { if ($path) { $keyFiles.Add($path) } }
	foreach ($commandName in "Expand-WorkspaceTemplates", "Resolve-WorkspaceTemplate", "ConvertTo-PowerShellDataLiteral") {
		# The Function: drive, not Get-Command: a lookup by name autoloads the module that exports it.
		$command = Get-Item -LiteralPath "Function:\$commandName" -ErrorAction SilentlyContinue
		if ($command -and $command.ScriptBlock.File) { $keyFiles.Add($command.ScriptBlock.File) }
	}
	if ($MyInvocation.MyCommand.ScriptBlock.File) { $keyFiles.Add($MyInvocation.MyCommand.ScriptBlock.File) }
	$key = @(foreach ($path in $keyFiles) {
			$item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
			if ($item) { "{0}|{1}|{2}" -f $item.FullName, $item.Length, $item.LastWriteTimeUtc.Ticks } else { "$path|missing" }
		}) -join "`n"

	if (Test-Path -LiteralPath $CacheFile -PathType Leaf) {
		try {
			$cached = Import-PowerShellDataFile -LiteralPath $CacheFile -SkipLimitCheck -ErrorAction Stop
			if ($cached -is [hashtable] -and $cached['Key'] -ceq $key) {
				$entries = [ordered]@{}
				foreach ($pair in @($cached['Entries'])) { $entries[[string]$pair['Name']] = $pair['Definition'] }
				[string[]]$errors = @($cached['Errors'] | Where-Object { $null -ne $_ })

				$Configuration['WorkspaceActions'] = $cached['WorkspaceActions']
				$Configuration['WorkspaceTemplateEntries'] = $entries
				$Configuration['WorkspaceTemplateErrors'] = $errors

				if (-not $Quiet) {
					foreach ($message in $errors) {
						Write-LogError "$message - the workspace opens nothing until this is fixed"
					}
				}

				return [pscustomobject]@{
					Expanded = [string[]]@($cached['Expanded'] | Where-Object { $null -ne $_ })
					Errors   = $errors
					CacheHit = $true
				}
			}
			Write-LogDebug "[Expand-CachedWorkspaceTemplates] cache [$CacheFile] is stale - expanding"
		}
		catch {
			Write-LogDebug "[Expand-CachedWorkspaceTemplates] cache [$CacheFile] is unreadable - expanding => $($_.Exception.Message)"
		}
	}

	$summary = Expand-WorkspaceTemplates -Configuration $Configuration -Quiet:$Quiet

	$temporary = "$CacheFile.$PID.tmp"
	try {
		$entryPairs = @(foreach ($name in $Configuration['WorkspaceTemplateEntries'].Keys) {
				@{ Name = [string]$name; Definition = $Configuration['WorkspaceTemplateEntries'][$name] }
			})
		$text = "@{{Key={0};WorkspaceActions={1};Entries={2};Errors={3};Expanded={4}}}" -f @(
			(ConvertTo-PowerShellDataLiteral -InputObject $key)
			(ConvertTo-PowerShellDataLiteral -InputObject $Configuration['WorkspaceActions'])
			(ConvertTo-PowerShellDataLiteral -InputObject $entryPairs)
			(ConvertTo-PowerShellDataLiteral -InputObject @($Configuration['WorkspaceTemplateErrors']))
			(ConvertTo-PowerShellDataLiteral -InputObject @($summary.Expanded))
		)
		$directory = Split-Path -Path $CacheFile -Parent
		if ($directory -and -not (Test-Path -LiteralPath $directory)) {
			New-Item -ItemType Directory -Path $directory -Force | Out-Null
		}
		[System.IO.File]::WriteAllText($temporary, $text, [System.Text.UTF8Encoding]::new($false))
		[System.IO.File]::Move($temporary, $CacheFile, $true)
	}
	catch {
		Write-LogDebug "[Expand-CachedWorkspaceTemplates] cache [$CacheFile] not written => $($_.Exception.Message)"
		Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
	}

	$summary | Add-Member -NotePropertyName CacheHit -NotePropertyValue $false -Force
	return $summary
}
