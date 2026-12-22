function Invoke-LoggedCommand {
	<#
	.SYNOPSIS
		Runs a program so that its output is shown on the console and kept in the transcript.

	.DESCRIPTION
		A program started directly writes straight to the console, past PowerShell, and the transcript
		`Start-Logging` records (the Bootstrap log) misses it. This runs the script block with its output
		sent through PowerShell, line by line, so both see the same text. Write `2>&1` after the
		program, inside the block: its errors are logged only then.

		Nothing is returned, so a program's output can never end up in the output of the calling
		function. `$LASTEXITCODE` is left as the program set it. Objects and PowerShell errors that
		the block writes keep their usual formatting.

		Lines that only redraw progress are dropped: a spinner character, a bar with a percentage or a
		size, a text ending in "... 45%". Blank lines in a row become one.

		For the length of the call the console encoding is UTF-8, and `WSL_UTF8` and
		`PYTHONIOENCODING` ask wsl.exe and Python for the same: without them they write UTF-16 and the
		ANSI code page to anything that is not a console.

		The program no longer writes to a console, so it may leave out its colours and progress bar,
		and a question it asks on stdout is hidden until the line is complete. Call a program that asks
		something, or prints a secret, directly instead.

	.PARAMETER ScriptBlock
		The call to run, e.g. { choco upgrade all -y 2>&1 }. It sees the caller's variables.

	.EXAMPLE
		Invoke-LoggedCommand { conda env create -n $name -f $file 2>&1 }
		if ($LASTEXITCODE -ne 0) { Write-LogError "Failed to create [$name]" }
		Shows and logs conda's output, then reads its exit code.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[scriptblock]$ScriptBlock
	)

	# What a line looks like when it only redraws progress. A percentage alone is not enough: a line
	# such as "Coverage: 85%" is a result.
	$progressPattern = @(
		'^\s*[-\\|/]\s*$'                                  # spinner
		'[\u2580-\u2595].*(\d\s*%|[KMG]?i?B\s*/\s*\d)'     # block bar with a percentage or size
		'\|[#>=\-\s\d.]*\|\s*\d{1,3}(\.\d+)?\s*%'          # |####5     |  45%
		'\[[#>=\-\s.]*\]?\s*\d{1,3}(\.\d+)?\s*%'           # [===   ] 45% and [===  45%   ]
		'\.{2,3}\s*\d{1,3}\s*%\s*$'                        # Downloading ... 45%
	) -join '|'

	$utf8Variables = @{ WSL_UTF8 = '1'; PYTHONIOENCODING = 'utf-8' }
	$previousVariables = @{}
	$previousEncoding = $null

	try {
		foreach ($name in $utf8Variables.Keys) {
			$previousVariables[$name] = [Environment]::GetEnvironmentVariable($name)
			[Environment]::SetEnvironmentVariable($name, $utf8Variables[$name])
		}
		try {
			$encoding = [Console]::OutputEncoding
			[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
			$previousEncoding = $encoding
		}
		catch {
			Write-LogDebug "No console to set to UTF-8 => $($_.Exception.Message)"
		}

		$lastWasBlank = $false
		# No 2>&1 here: PowerShell transcribes the errors of a merged block a second time, before
		# the filter below sees them. Merged at the program, inside the block, they are logged once.
		& $ScriptBlock | ForEach-Object {
			# A program's stderr arrives as error records; anything else that is not text is left as it is.
			$isProgramError = $_ -is [System.Management.Automation.ErrorRecord] -and $_.FullyQualifiedErrorId -like 'NativeCommandError*'
			if ($_ -isnot [string] -and -not $isProgramError) {
				$lastWasBlank = $false
				return $_
			}

			$raw = "$_"
			# Keep colours (codes ending in a lowercase m), drop the codes that move the cursor or erase.
			$line = ($raw -creplace '\e\[[0-9;?]*[A-Za-ln-z]').TrimEnd()
			$text = $line -replace '\e\[[0-9;]*m'

			if ($text -match $progressPattern) { return }
			if ([string]::IsNullOrWhiteSpace($text)) {
				# Not empty as it came: the spaces that wipe a progress line.
				if ($raw -or $lastWasBlank) { return }
				$lastWasBlank = $true
				return ''
			}
			$lastWasBlank = $false
			$line
		} | Out-Host
	}
	finally {
		foreach ($name in $previousVariables.Keys) {
			# A plain $null would reach .NET as an empty string and leave the variable set.
			[Environment]::SetEnvironmentVariable($name, ($previousVariables[$name] ?? [NullString]::Value))
		}
		if ($previousEncoding) { [Console]::OutputEncoding = $previousEncoding }
	}
}
