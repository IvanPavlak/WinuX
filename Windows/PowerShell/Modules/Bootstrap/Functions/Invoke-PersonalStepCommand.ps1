function Invoke-PersonalStepCommand {
	<#
	.SYNOPSIS
		Runs one external program or script of a PersonalSteps Command entry and returns its exit code.

	.DESCRIPTION
		Starts the program in the current console and waits for it, so its prompts, colour and
		progress reach the terminal as if it had been typed there. Nothing it prints reaches the
		PowerShell pipeline, and the Bootstrap log file does not carry its output; the only thing
		written to the pipeline is the exit code.

		A .ps1 script runs in a child pwsh (the one in $PSHOME) with -NoProfile -File, so it cannot
		change the calling session. A .exe, .cmd or .bat starts directly. Any other file type is
		refused with an error and exit code 1, because its exit code could not be read.

		Each argument is passed as one argument: one that contains a space or a double quote is
		quoted for the Windows command line.

		Called by Invoke-PersonalSteps for every Command entry; it validates and expands the entry
		before it gets here.

	.PARAMETER Path
		Full path of the program or script to run.

	.PARAMETER Arguments
		Arguments passed to it, in order.

	.PARAMETER WorkingDirectory
		Folder the program starts in. Empty => the current location.

	.EXAMPLE
		Invoke-PersonalStepCommand -Path "C:\Dev\MyRepo\install.ps1" -Arguments "deploy" -WorkingDirectory "C:\Dev\MyRepo"
		Runs install.ps1 deploy from the MyRepo folder and returns its exit code.
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$Path,

		[Parameter()]
		[string[]]$Arguments = @(),

		[Parameter()]
		[string]$WorkingDirectory
	)

	$quoted = @(foreach ($argument in @($Arguments | Where-Object { $null -ne $_ })) {
			if ($argument -eq '' -or $argument -match '[\s"]') {
				'"' + ($argument -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
			}
			else {
				$argument
			}
		})

	$extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
	switch ($extension) {
		'.ps1' {
			$filePath = Join-Path $PSHOME 'pwsh.exe'
			$argumentList = @('-NoProfile', '-File', ('"' + $Path + '"')) + $quoted
		}
		{ $_ -in '.exe', '.cmd', '.bat' } {
			$filePath = $Path
			$argumentList = $quoted
		}
		default {
			Write-LogError "Personal step [$Path] cannot run - supported file types are .ps1, .exe, .cmd and .bat"
			return 1
		}
	}

	# No -Wait: in PowerShell 7 it also waits for every process the program starts, so an installer
	# that launches the installed app or a tray agent would hold Bootstrap until that app exits.
	# WaitForExit waits for the program alone; reading Handle first keeps ExitCode readable.
	$startArguments = @{
		FilePath    = $filePath
		NoNewWindow = $true
		PassThru    = $true
	}
	if ($argumentList.Count -gt 0) { $startArguments.ArgumentList = $argumentList }
	if ($WorkingDirectory) { $startArguments.WorkingDirectory = $WorkingDirectory }

	$process = Start-Process @startArguments
	$null = $process.Handle
	$process.WaitForExit()
	return [int]$process.ExitCode
}
