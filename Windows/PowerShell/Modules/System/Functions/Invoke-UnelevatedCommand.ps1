function Invoke-UnelevatedCommand {
	<#
	.SYNOPSIS
		Runs a program as the signed-in user without Administrator privileges, also from an elevated shell.

	.DESCRIPTION
		Some programs refuse to work elevated - winget, for one, does not update a per-user app from an
		Administrator shell. From an elevated shell the program is started through a temporary scheduled
		task (run level Limited, under `\WinuX\`), its output and exit code come back through a temporary
		folder, and both the task and the folder are removed again, also after an error. From a shell
		that is not elevated the program is simply run, through `Invoke-ProcessWithTimeout`.

		The program runs without a window, so it cannot ask anything. Its output is returned when it has
		finished, not while it runs. A program that has not exited within -TimeoutSeconds is stopped
		together with everything it started: an installer waiting on a UAC prompt nobody answers must
		not hold up an unattended run.

		Throws when the program could not be run at all: the task cannot be registered, or it does not
		start - which is what happens when the elevated shell belongs to another account than the one
		signed in to Windows. A non-zero exit code and a timeout are not errors; the caller decides.

	.PARAMETER FilePath
		The program to run, by name on PATH or by full path.

	.PARAMETER ArgumentList
		The arguments, one element per argument, each passed as given.

	.PARAMETER TimeoutSeconds
		Longest wait for the program to exit. Default 1800 (30 minutes).

	.OUTPUTS
		[pscustomobject] with Output (the non-blank lines), ExitCode (null after a timeout) and TimedOut,
		the same shape as `Invoke-ProcessWithTimeout`.

	.EXAMPLE
		Invoke-UnelevatedCommand -FilePath "winget" -ArgumentList "upgrade", "--id", "sharkdp.fd", "--exact"
		Updates a per-user app from an Administrator shell.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param (
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$FilePath,

		[Parameter(Position = 1)]
		[string[]]$ArgumentList = @(),

		[Parameter()]
		[ValidateRange(1, 3600)]
		[int]$TimeoutSeconds = 1800
	)

	if (-not (Test-AdminPrivileges -CheckOnly)) {
		return Invoke-ProcessWithTimeout -FilePath $FilePath -ArgumentList $ArgumentList -TimeoutSeconds $TimeoutSeconds
	}

	$startTimeoutSeconds = 60
	$id = [guid]::NewGuid().ToString('N')
	$folder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "WinuX-Unelevated_$id"
	$processIdFile = Join-Path -Path $folder -ChildPath 'process.id'
	$resultFile = Join-Path -Path $folder -ChildPath 'result.json'
	$taskPath = '\WinuX\'
	$taskName = "Unelevated-$id"

	New-Item -ItemType Directory -Path $folder -Force | Out-Null

	try {
		# The arguments travel as encoded data and are read back as data, so nothing in them can be
		# taken for PowerShell, whatever quotes or dollar signs they hold.
		$payload = @{ FilePath = $FilePath; Arguments = @($ArgumentList); Folder = $folder } | ConvertTo-Json -Compress
		$data = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($payload))

		# The result is written under another name and moved into place, so it is never read half-written.
		$runner = @"
`$payload = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$data')) | ConvertFrom-Json
Set-Content -LiteralPath (Join-Path `$payload.Folder 'process.id') -Value `$PID
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
`$result = @{ ExitCode = `$null; Output = @(); Error = `$null }
try {
	`$arguments = @(`$payload.Arguments)
	`$result.Output = @(& `$payload.FilePath @arguments 2>&1 | ForEach-Object { "`$_" })
	`$result.ExitCode = `$LASTEXITCODE
}
catch { `$result.Error = `$_.Exception.Message }
`$partFile = Join-Path `$payload.Folder 'result.part'
`$result | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath `$partFile -Encoding utf8
Move-Item -LiteralPath `$partFile -Destination (Join-Path `$payload.Folder 'result.json')
"@
		$encodedRunner = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($runner))

		# conhost --headless gives the shell a console without a window, as Set-StartupTasks does.
		$action = New-ScheduledTaskAction -Execute (Join-Path $env:SystemRoot 'System32\conhost.exe') -Argument "--headless `"$(Get-PwshPath)`" -NoLogo -NoProfile -NonInteractive -EncodedCommand $encodedRunner"
		$user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
		$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
		$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([timespan]::FromSeconds($TimeoutSeconds + 120))

		Register-ScheduledTask -TaskPath $taskPath -TaskName $taskName -Action $action -Principal $principal -Settings $settings -Description 'Temporary: runs one command without Administrator privileges' -ErrorAction Stop | Out-Null
		Start-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction Stop

		# The runner reports its process ID first, so a task that never starts is told apart from a
		# program that takes long.
		$watch = [System.Diagnostics.Stopwatch]::StartNew()
		$runnerId = 0
		while (-not $runnerId -and $watch.Elapsed.TotalSeconds -lt $startTimeoutSeconds) {
			if (Test-Path -LiteralPath $processIdFile) { $runnerId = [int]"$(Get-Content -LiteralPath $processIdFile -Raw -ErrorAction SilentlyContinue)".Trim() }
			if (-not $runnerId) { Start-Sleep -Milliseconds 200 }
		}
		if (-not $runnerId) {
			throw "[$FilePath] could not be started without Administrator privileges - the account of this shell [$user] must be the one signed in to Windows"
		}

		$process = Get-Process -Id $runnerId -ErrorAction SilentlyContinue
		$watch.Restart()
		while (-not (Test-Path -LiteralPath $resultFile)) {
			if ($watch.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
				if ($process) {
					try { $process.Kill($true) } catch { Write-LogDebug "Could not stop the timed-out [$FilePath] => $($_.Exception.Message)" -Style Warning }
				}
				return [pscustomobject]@{ Output = @(); ExitCode = $null; TimedOut = $true }
			}
			# Gone without an answer: checked once more, since the answer may have landed in between.
			if ((-not $process -or $process.HasExited) -and -not (Test-Path -LiteralPath $resultFile)) {
				throw "[$FilePath] was started without Administrator privileges but ended without a result"
			}
			Start-Sleep -Milliseconds 250
		}

		$result = Get-Content -LiteralPath $resultFile -Raw -Encoding utf8 | ConvertFrom-Json
		if ($result.Error) { throw "[$FilePath] could not be run without Administrator privileges => $($result.Error)" }

		[pscustomobject]@{
			Output   = @($result.Output | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
			ExitCode = $result.ExitCode
			TimedOut = $false
		}
	}
	finally {
		Unregister-ScheduledTask -TaskPath $taskPath -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
		Remove-Item -LiteralPath $folder -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue
	}
}
