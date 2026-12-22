function Install-WinGetApps {
	<#
	.SYNOPSIS
		Installs the missing WinGet apps of the WinuX CSV and updates the installed ones, filtered by machine type.

	.DESCRIPTION
		Reads the app list through `Import-AppCsv`, which parses the committed CSV named by
		`BootstrapConfig.DataFiles.WinGetApps` in Configuration.psd1 and layers the machine-local
		`WinGetApps.local.csv` over it. Each row specifies an app ID, installation scope
		(machine/user/default), and the machine types it applies to. Apps for the current machine
		type and All-type apps are handled; others are skipped.

		What happens to an app depends on what is on the machine, read once with
		`Get-WinGetInstalledApps`:

		- missing: installed, at the version the row pins if it pins one. The Scope column decides
		  where: `m` for every user of the computer, `u` for the signed-in user, `d` leaves it to winget.
		- installed: updated when winget lists an update for it, in the scope it is installed in.
		- installed and version-pinned: left alone, also when the list names another version.

		If winget cannot say what is installed, only the apps a lookup of their own finds missing are
		installed, and the rest are reported: installing blindly could add a second copy of an app.

		Every install and update goes through `Invoke-WinGetPackage`, which also handles the apps winget
		refuses to update from an Administrator shell. A failed app never stops the others; the run ends
		with a summary (`Show-PackageSummary`) that names it with winget's reason.

		The short winget calls around the installs - priming the source agreements, reading and
		removing pins, the presence check after a failed install - go through
		`Invoke-PackageManagerCommand`, so a stalled winget is stopped after 60 seconds instead of
		holding up Bootstrap. The installs themselves run without a limit: a large install
		legitimately takes many minutes. Only one that runs without Administrator privileges is
		stopped, after 30 minutes (`Invoke-UnelevatedCommand`).

		Requires administrator privileges. Called automatically by Bootstrap.

	.PARAMETER PassThru
		Return one result object per app instead of showing the summary, for a caller that shows one
		summary for several package managers.

	.EXAMPLE
		Install-WinGetApps
		Installs or updates all WinGet apps applicable to the current machine type.
	#>
	[CmdletBinding()]
	param (
		[Parameter()]
		[switch]$PassThru
	)

	Test-AdminPrivileges

	Write-LogTitle "Installing software with WinGet"

	$MachineType = DetermineMachineType

	# Import-AppCsv layers the machine-local WinGetApps.local.csv over the committed list, so a fork's
	# own app choices apply without the tracked CSV ever being edited.
	$wingetApps = @(Import-AppCsv -DataFileKey WinGetApps | Where-Object {
			Test-MachineTypeScope -Scope "$($_.Machine)" -MachineType $MachineType -Context "WinGetApps.csv [$($_.App)]"
		})

	# Accept every WinGet source agreement up front, non-interactively, so no per-app call can block
	# on WinGet's first-run prompt. The `msstore` source shows a hard, one-time agreement (including a
	# geographic-region consent) the FIRST time that source is QUERIED - and only --accept-source-agreements
	# clears it (--disable-interactivity does NOT suppress this legal gate). A bare `winget list` does
	# not engage msstore on a fresh machine, so its agreement stays unaccepted and the first msstore
	# query hangs waiting for input. Querying each source directly forces the agreement to surface, and
	# --accept-source-agreements records the acceptance for every later install. The search token is a
	# no-op (matches nothing); acceptance happens before the query runs, so only the side effect matters.
	# Requires WinGet 1.6+ for --disable-interactivity, which ships with Windows 11.
	foreach ($wingetSource in @("winget", "msstore")) {
		try {
			Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'search', 'winux-source-agreement-prime', '--source', $wingetSource, '--accept-source-agreements', '--disable-interactivity' | Out-Null
		}
		catch {
			Write-LogWarning "Could not prime the [$wingetSource] source agreement => $_"
		}
	}

	# Every pin on an app back to "Latest" is read in one call, before the loop: a leftover pin from
	# an earlier version lock would block the install from moving the app. A listing that stalls
	# leaves the pins in place - the install then reports the blocked app - rather than stopping
	# every install.
	$latestApps = @($wingetApps | Where-Object { -not $_.Version -or $_.Version -eq "Latest" } | ForEach-Object { "$($_.App)".Trim() } | Where-Object { $_ })
	$pinnedLatestApps = @()
	try {
		$pinnedLatestApps = @(Get-WinGetPinnedIds -AppId $latestApps)
	}
	catch {
		Write-LogWarning "Could not read the WinGet pins - leaving them as they are => $_"
	}

	# Removed before the installed apps are read: winget leaves a pinned app out of its update list.
	foreach ($appName in $pinnedLatestApps) {
		Write-LogWarning "Removing existing pin for $appName..."
		try {
			Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'pin', 'remove', '--id', $appName, '--accept-source-agreements', '--disable-interactivity' | Out-Null
		}
		catch {
			Write-LogWarning "Could not remove the pin for [$appName] => $_"
		}
	}

	$installedApps = @{}
	$installedAppsRead = $true
	try {
		foreach ($installedApp in Get-WinGetInstalledApps) { $installedApps[$installedApp.Id] = $installedApp }
	}
	catch {
		$installedAppsRead = $false
		Write-LogWarning "Could not read the installed WinGet apps - installing only what is missing, updating nothing => $_"
	}

	$results = foreach ($app in $wingetApps) {
		$appName = "$($app.App)".Trim()
		$isPinned = $app.Version -and $app.Version -ne "Latest"
		$installedApp = $installedApps[$appName]

		Write-LogTitle "$appName$(if ($isPinned) { " ($($app.Version))" })"

		if ($installedApp -and ($isPinned -or -not $installedApp.UpdateAvailable)) {
			if ($isPinned -and $installedApp.Version -ne $app.Version) {
				Write-LogWarning "Pinned to [$($app.Version)] but [$($installedApp.Version)] is installed - left alone"
			}
			else {
				Write-LogStep "Already installed => $($installedApp.Version)"
			}
			[pscustomobject]@{ Manager = 'WinGet'; App = $appName; Action = 'Install'; Outcome = $(if ($isPinned) { 'Pinned' } else { 'Current' }); ExitCode = $null; Reason = ''; Unelevated = $false }
			continue
		}

		# Without the list each app is looked up on its own. One that is there, or that cannot be looked
		# up, is left as it is: an install aimed at another scope would put a second copy beside it.
		if (-not $installedAppsRead) {
			$isMissing = $false
			try {
				Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'list', '--id', $appName, '-e', '--accept-source-agreements', '--disable-interactivity' | Out-Null
				$isMissing = $LASTEXITCODE -ne 0
			}
			catch {
				Write-LogWarning "Could not check whether [$appName] is installed => $_"
			}
			if (-not $isMissing) {
				[pscustomobject]@{ Manager = 'WinGet'; App = $appName; Action = 'Upgrade'; Outcome = $(if ($isPinned) { 'Pinned' } else { 'Failed' }); ExitCode = $null; Reason = $(if ($isPinned) { '' } else { 'the installed apps could not be read, so it was not checked for an update' }); Unelevated = $false }
				continue
			}
		}

		$packageParams = @{ AppId = $appName; Interactive = $app.Interactive -eq "y" }
		$source = @{ s = "msstore"; w = "winget" }["$($app.Source)"]
		if ($source) { $packageParams.Source = $source }

		if ($installedApp) {
			$result = Invoke-WinGetPackage -Action Upgrade @packageParams
		}
		else {
			if ($isPinned) { $packageParams.Version = $app.Version }
			$scope = @{ m = "machine"; u = "user" }["$($app.Scope)"]
			if ($scope) { $packageParams.Scope = $scope }
			$result = Invoke-WinGetPackage -Action Install @packageParams

			# winget's nonzero exit codes are not uniformly failures, so check ground truth: an app
			# that was missing before and is registered now has been installed.
			if ($result.Outcome -eq 'Failed') {
				try {
					Invoke-PackageManagerCommand -PackageManager WinGet -Arguments 'list', '--id', $appName, '-e', '--accept-source-agreements', '--disable-interactivity' | Out-Null
					if ($LASTEXITCODE -eq 0) {
						Write-LogWarning "[$appName] returned exit code $($result.ExitCode) but is installed"
						$result.Outcome = 'Installed'
					}
				}
				catch {
					Write-LogWarning "Could not check whether [$appName] is installed => $_"
				}
			}
		}

		# Only an installed app answers an install this way, and its ID would have been in the list read above.
		if (-not $installedApp -and $result.Outcome -eq 'Current') {
			Write-LogWarning "[$appName] is installed under another winget ID - put that ID in the app list, so it is recognised"
		}
		if ($app.Scope -eq "m" -and $result.Unelevated) {
			Write-LogWarning "[$appName] is installed for this user only, the list asks for the whole computer - uninstall it once and rerun to move it"
		}
		if ($result.Outcome -eq 'NotSupported') {
			Write-LogWarning "WinGet cannot update [$appName] (winget exit code => $($result.ExitCode)) => $($result.Reason)"
		}
		elseif ($result.Outcome -eq 'Failed') {
			Write-LogError "$(if ($installedApp) { 'Update' } else { 'Install' }) FAILED for [$appName] (winget exit code => $($result.ExitCode)) => $($result.Reason)"
		}
		$result
	}

	if ($PassThru) { return $results }

	Show-PackageSummary -Result $results
}
