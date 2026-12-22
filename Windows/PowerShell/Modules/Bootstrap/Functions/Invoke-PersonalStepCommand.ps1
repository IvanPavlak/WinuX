function Invoke-PersonalStepCommand {
	<#
	.SYNOPSIS
		Runs one external program or script of a PersonalSteps Command entry and returns its exit code.

	.DESCRIPTION
		Starts the program and waits for it. What it prints, errors included, is shown line by line
		through Invoke-LoggedCommand, so the Bootstrap log has it too. Nothing of it reaches the
		PowerShell pipeline: the only thing returned is the exit code.

		The program does not write to a console that way, so it may leave out colour and progress, and
		a question it asks can stay hidden. -Interactive starts it in the current console instead, as
		if it had been typed there; the log then has none of its output.

		Only the program itself is waited for, not an app it leaves running. Such an app loses its
		output pipe when the program has exited.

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

	.PARAMETER Interactive
		Give the program the console itself: for one that asks something, draws a menu, or prints
		what must not end up in the log.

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
		[string]$WorkingDirectory,

		[Parameter()]
		[switch]$Interactive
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

	if (-not $Interactive) {
		$startInfo = [System.Diagnostics.ProcessStartInfo]::new($filePath, ($argumentList -join ' '))
		$startInfo.UseShellExecute = $false
		$startInfo.WorkingDirectory = if ($WorkingDirectory) { $WorkingDirectory } else { (Get-Location -PSProvider FileSystem).ProviderPath }
		$startInfo.RedirectStandardOutput = $true
		$startInfo.RedirectStandardError = $true
		$startInfo.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
		$startInfo.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)

		# Started inside the block, so the program finds the console already set to UTF-8.
		Invoke-LoggedCommand {
			try { $process = [System.Diagnostics.Process]::Start($startInfo) }
			catch {
				Write-LogError "Personal step [$Path] could not be started => $($_.Exception.Message)"
				$global:LASTEXITCODE = 1
				return
			}
			try {
				$reads = [System.Collections.Generic.List[object]]::new()
				foreach ($reader in $process.StandardOutput, $process.StandardError) {
					$reads.Add([pscustomobject]@{ Reader = $reader; Task = $reader.ReadLineAsync() })
				}
				# Until both streams end. An app the program left running keeps them open, so once the
				# program has exited a quiet moment, or five seconds of that app's output, ends it too.
				$sinceExit = $null
				while ($reads.Count -gt 0) {
					$index = [System.Threading.Tasks.Task]::WaitAny([System.Threading.Tasks.Task[]]@($reads.Task), 200)
					if ($index -ge 0) {
						$line = $reads[$index].Task.Result
						if ($null -eq $line) { $reads.RemoveAt($index) }
						else {
							$line
							$reads[$index].Task = $reads[$index].Reader.ReadLineAsync()
						}
					}
					if ($process.HasExited) {
						if (-not $sinceExit) { $sinceExit = [System.Diagnostics.Stopwatch]::StartNew() }
						if ($index -lt 0 -or $sinceExit.Elapsed.TotalSeconds -gt 5) { break }
					}
				}
				$process.WaitForExit()
				$global:LASTEXITCODE = $process.ExitCode
			}
			finally {
				# Closed by hand, Dispose leaves them open: an app still writing would fill the pipe and stall.
				$process.StandardOutput.Dispose()
				$process.StandardError.Dispose()
				$process.Dispose()
			}
		}
		return [int]$global:LASTEXITCODE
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
