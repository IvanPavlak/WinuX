function Terminate-AllProcessesByName {
	<#
	.SYNOPSIS
		Terminates specific processes by their names.

	.DESCRIPTION
		Forcefully terminates every process named in the
		Configuration.Universal.TerminateProcessNames list. Missing processes are
		silently ignored; when the list is absent or empty the function warns and
		terminates nothing. Docker is intentionally not part of this cleanup - it is
		handled separately by DockerWizard before this function runs.

		A process is spared when one of its windows matches -Exclude or is locked with Lock-Windows.
		With it go the listed processes it started and the listed processes that started it: VS Code
		runs as one process with a window and many without one, and a VirtualBox machine runs on a
		service process above it. Another instance of the same program is terminated.

	.PARAMETER Exclude
		Array of window title patterns to exclude from termination.
		Supports both wildcard and regex patterns (same format as layout .psd1 files):
		  Wildcard: "*YouTube*", "*Important Chat*"
		  Regex: ".*YouTube.*", "(.*Gmail.*|.*Inbox.*)"
		Matched against every window of a process and the process name.

	.EXAMPLE
		Terminate-AllProcessesByName

	.EXAMPLE
		Terminate-AllProcessesByName -Exclude "*Important Project*"
	#>
	[CmdletBinding()]
	param (
		[Parameter()]
		[string[]]$Exclude
	)

	Write-LogTitle "Terminating All Named Processes"

	$processNames = @(Get-ConfigSetting -Path 'Universal.TerminateProcessNames' -Default @())

	if (-not $processNames) {
		Write-LogWarning "No process names configured (Universal.TerminateProcessNames) - nothing to terminate!"
		return
	}

	Write-LogDebug " Target processes => [$($processNames -join ', ')]" -Style Step

	# The listed processes that own a window which has to stay. Read from the windows, because a
	# process itself only reports the title of its front one. Other owners do not count: VS Code
	# started from a kept terminal is not kept.
	$keptOwners = @(Get-LockedWindow | ForEach-Object { [PSCustomObject]@{ Name = $_.ProcessName; Id = [int]$_.ProcessId } })
	if ($Exclude) {
		$keptOwners += @(Get-VisibleWindowProcess | Where-Object {
				$owner = $_
				@($owner.WindowTitles | Where-Object { Test-WindowTitleMatch -ProcessName $owner.ProcessName -WindowTitle $_ -Patterns $Exclude }).Count -gt 0
			} | ForEach-Object { [PSCustomObject]@{ Name = $_.ProcessName; Id = [int]$_.Id } })
	}
	$keptOwners = @($keptOwners | Where-Object { $_.Name -in $processNames })

	# Each owner with everything above it, looked up before the first process is terminated.
	$keptLineage = @($keptOwners | ForEach-Object { Get-Process -Id $_.Id -ErrorAction SilentlyContinue } | ForEach-Object { Get-ProcessLineage -Process $_ })

	$processNames | ForEach-Object {
		$processName = $_
		$processes = Get-Process -Name $processName -ErrorAction SilentlyContinue

		if ($processes) {
			# Separate processes into those to terminate and those to exclude
			$processesToTerminate = @()
			$excludedProcesses = @()

			foreach ($process in $processes) {
				$isKept = $Exclude -and (Test-WindowTitleMatch -ProcessName $process.ProcessName -WindowTitle $process.MainWindowTitle -Patterns $Exclude)
				if (-not $isKept -and $keptOwners.Count -gt 0) {
					# Above a kept window's process, or below it
					$isKept = $process.Id -in $keptLineage -or
						@(Get-ProcessLineage -Process $process | Where-Object { $_ -in $keptOwners.Id }).Count -gt 0
				}

				if ($isKept) {
					$excludedProcesses += $process
				}
				else {
					$processesToTerminate += $process
				}
			}

			if ((Test-LogVerbose) -and $excludedProcesses) {
				Write-LogDebug " Excluding [$(@($excludedProcesses).Count)] [$processName] process(es) =>" -Style Warning
				$excludedProcesses | ForEach-Object {
					Write-LogDebug "   • $($_.ProcessName) [PID => $($_.Id) | Window => $($_.MainWindowTitle)]" -Style Warning
				}
			}

			if ($processesToTerminate) {
				Write-LogDebug " Found [$(@($processesToTerminate).Count)] [$processName] process(es) - terminating..." -Style Step
				$processesToTerminate | Stop-Process -Force
			}
			elseif ((Test-LogVerbose) -and -not $excludedProcesses) {
				Write-LogDebug " No [$processName] processes found!" -Style Warning
			}
		}
		else {
			Write-LogDebug " No [$processName] processes found!" -Style Warning
		}
	}

	Write-LogSuccess "Terminated all Named processes successfully!"
}
