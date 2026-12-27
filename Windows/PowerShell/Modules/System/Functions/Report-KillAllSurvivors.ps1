function Report-KillAllSurvivors {
	<#
	.SYNOPSIS
		Audits what is still on screen after a Kill-All run and reports it.

	.DESCRIPTION
		The closing check of Kill-All. Once the browser, visible-window and named-process steps
		have all run, nothing that is not deliberately excluded should still own a window. This
		re-enumerates the visible, titled application windows (Get-VisibleWindowProcess), drops
		the ones the run was told to leave alone - processes named in
		Configuration.Universal.VisibleWindowExclusions and windows matching an -Exclude pattern
		(matched by title or process name through Test-WindowTitleMatch) and windows locked with
		Lock-Windows - and reports whatever remains as a warning with one line per window.

		After a Kill-All -Everything only the processes in KillAll.EverythingExclusions were meant to
		stay, so with -Everything those are the ones it drops.

		Browser windows are NOT exempt here: Terminate-AllBrowserProcesses closes them gracefully
		and waits for them to go, so a browser window still standing at this point is a genuine
		survivor (typically a dialog waiting for an answer) and the user should know.

		Returns the survivors so the caller can word its own closing line; prints nothing when
		there are none.

	.PARAMETER Exclude
		The -Exclude patterns the Kill-All run was given. Windows matching them were meant to
		survive and are not reported.

	.PARAMETER Everything
		The run was a Kill-All -Everything: go by KillAll.EverythingExclusions instead of
		Universal.VisibleWindowExclusions.

	.OUTPUTS
		One object per surviving window: ProcessName, Id, Title. Empty when the run was clean.

	.EXAMPLE
		$survivors = @(Report-KillAllSurvivors -Exclude $Exclude)
		if ($survivors.Count -eq 0) { Write-LogSuccess "Kill All finished successfully!" }
	#>
	[CmdletBinding()]
	[OutputType([object[]])]
	param(
		[Parameter()]
		[string[]]$Exclude,

		[Parameter()]
		[switch]$Everything
	)

	$configuredExclusions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($exclusion in @(Resolve-VisibleWindowExclusions -Everything:$Everything)) {
		$null = $configuredExclusions.Add($exclusion)
	}

	$lockedHandles = [System.Collections.Generic.HashSet[int64]]::new()
	foreach ($lockedWindow in @(Get-LockedWindow)) { [void]$lockedHandles.Add($lockedWindow.Handle) }

	$survivors = @()
	foreach ($process in @(Get-VisibleWindowProcess)) {
		if ($configuredExclusions.Contains($process.ProcessName)) { continue }

		foreach ($window in @($process.Windows)) {
			if ($lockedHandles.Contains([int64]$window.Handle)) { continue }
			if ($Exclude -and (Test-WindowTitleMatch -ProcessName $process.ProcessName -WindowTitle $window.Title -Patterns $Exclude)) {
				continue
			}

			$survivors += [PSCustomObject]@{
				ProcessName = $process.ProcessName
				Id          = $process.Id
				Title       = $window.Title
			}
		}
	}

	if ($survivors.Count -gt 0) {
		Write-LogWarning "$($survivors.Count) window(s) survived the cleanup:"
		Write-LogList -Items @($survivors | ForEach-Object { "$($_.Title) ($($_.ProcessName), PID $($_.Id))" })
	}

	return $survivors
}
