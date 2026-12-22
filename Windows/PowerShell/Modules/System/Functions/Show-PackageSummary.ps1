function Show-PackageSummary {
	<#
	.SYNOPSIS
		Shows what a package run did: installed, updated, current, pinned, not updatable and failed apps.

	.DESCRIPTION
		Takes the result objects `Install-WinGetApps -PassThru`, `Install-ChocolateyApps -PassThru` and
		`Upgrade-All -PassThru` return and prints them as one summary, so a failure is not lost in the
		output of the run. Every app that was not updated is named with the reason and the command to
		run by hand. An app that appears more than once, as when Bootstrap installs and then upgrades,
		counts with its last result.

		A pinned app is left alone on purpose and is never a failure.

	.PARAMETER Result
		The result objects: Manager, App, Action, Outcome, ExitCode and Reason. Nothing is printed for
		an empty list.

	.EXAMPLE
		Show-PackageSummary -Result (Upgrade-All -PassThru)
		Upgrades everything and shows the summary.
	#>
	[CmdletBinding()]
	param (
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$Result
	)

	$latest = [ordered]@{}
	foreach ($entry in $Result) {
		if ($entry -and $entry.App) { $latest["$($entry.Manager)|$($entry.App)".ToLowerInvariant()] = $entry }
	}
	if ($latest.Count -eq 0) { return }

	Write-LogTitle "Package Summary"

	foreach ($group in @(
			@{ Outcome = 'Installed'; Text = 'Installed' }
			@{ Outcome = 'Updated'; Text = 'Updated' }
			@{ Outcome = 'Pinned'; Text = 'Pinned, left alone' }
		)) {
		$apps = @($latest.Values | Where-Object { $_.Outcome -eq $group.Outcome } | ForEach-Object { $_.App })
		if ($apps.Count -gt 0) { Write-LogStep "$($group.Text) [$($apps.Count)] => $($apps -join ', ')" }
	}

	$current = @($latest.Values | Where-Object { $_.Outcome -eq 'Current' }).Count
	if ($current -gt 0) { Write-LogStep "Already current [$current]" }

	$problems = @(
		@($latest.Values | Where-Object { $_.Outcome -eq 'NotSupported' })
		@($latest.Values | Where-Object { $_.Outcome -eq 'Failed' })
	)
	foreach ($entry in $problems) {
		$code = if ($null -eq $entry.ExitCode) { '' } elseif ($entry.ExitCode -lt 0) { ' (0x{0:x8})' -f [int]$entry.ExitCode } else { " (exit code $($entry.ExitCode))" }
		$reason = if ($entry.Reason) { $entry.Reason } else { 'no reason given' }

		$command = switch ($entry.Manager) {
			'WinGet' {
				# Uninstalling can take an app's data with it, so it is named but never spelled out.
				if ($entry.Outcome -eq 'NotSupported') { "use the app's own updater, or uninstall it and run winget install --id $($entry.App) - check first that its data survives" }
				elseif ($entry.Action -eq 'Install') { "winget install $($entry.App)" }
				else { "winget upgrade --id $($entry.App)" }
			}
			'Scoop' { 'scoop update *' }
			'Chocolatey' { if ($entry.Action -eq 'Install') { "choco install $($entry.App) -y" } else { 'choco upgrade all -y' } }
		}
		# An entry for a whole manager, whose command line never got to run, has no app to name.
		if ($entry.App -eq 'all apps') { $command = "Upgrade-All -PackageManager $($entry.Manager)" }

		if ($entry.Outcome -eq 'NotSupported') {
			Write-LogWarning "$($entry.Manager) cannot update [$($entry.App)] => $reason$code"
		}
		else {
			Write-LogError "$($entry.Manager) failed for [$($entry.App)] => $reason$code"
		}
		Write-LogStep "   By hand => $command"
	}

	if ($problems.Count -eq 0) { Write-LogSuccess "Every app is installed and up to date, or pinned" }
}
