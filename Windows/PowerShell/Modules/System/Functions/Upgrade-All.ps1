function Upgrade-All {
	<#
	.SYNOPSIS
		Upgrades all packages across the package managers WinuX actually uses.

	.DESCRIPTION
		Upgrades packages in the package managers that are in play on this machine, resolved by
		`Resolve-PackageManagers`: listed in `PackageManagers` in Configuration.psd1 AND holding at
		least one app for this machine type. A manager WinuX has no apps for is not upgraded, the
		same way it is not installed - running its CLI anyway would only produce a failure for a
		manager the machine deliberately does not have.

		Version-pinned apps are never upgraded. Every manager is handled identically: `Sync-AppPins`
		reconciles that manager's own pin mechanism with the app list first - `winget pin`, `scoop hold`
		or `choco pin`, pinning version-locked apps and clearing pins for apps back to tracking the
		latest - and the manager then skips what it has pinned. Pins honour the machine-local
		`<name>.local.csv` overlay, since the lists are read through `Import-AppCsv`.

		WinGet is upgraded app by app, not with `winget upgrade --all`: every app winget lists an update
		for (`Get-WinGetInstalledApps`) goes through `Invoke-WinGetPackage`, which also updates the
		per-user apps winget refuses to touch from an Administrator shell. That covers every installed
		app winget knows, in the WinuX lists or not, including the ones `--all` leaves out because they
		want to be named. An app with a winget pin, from the lists or added by hand, is left alone. Scoop runs `scoop update *`, and once more with `--global` when an app is
		installed for the whole computer. Chocolatey runs `choco upgrade all`.

		The run ends with a summary (`Show-PackageSummary`) that names every app that could not be
		upgraded, with the reason.

		With `-PackageManager`, upgrades exactly the named manager(s) and skips resolution from
		configuration - an explicit request is honoured as given.

		Requires administrator privileges.

	.PARAMETER PackageManager
		Package manager(s) to upgrade: "WinGet", "Scoop", or "Chocolatey". Omit to upgrade every
		manager in play for this machine.

	.PARAMETER PassThru
		Return the result objects instead of showing the summary, for a caller that shows one summary
		for several steps.

	.EXAMPLE
		Upgrade-All
		Upgrades every package manager in play on this machine.

	.EXAMPLE
		Upgrade-All -PackageManager "WinGet"
		Upgrades only WinGet packages.

	.EXAMPLE
		Upgrade-All -PackageManager "WinGet", "Scoop"
		Upgrades WinGet and Scoop, leaving Chocolatey alone.
	#>
	param (
		[Parameter(Mandatory = $false, Position = 0)]
		[ValidateSet("WinGet", "Scoop", "Chocolatey")]
		[string[]]$PackageManager,

		[Parameter()]
		[switch]$PassThru
	)

	Test-AdminPrivileges

	# Splatted rather than passed straight through: -PackageManager carries a ValidateSet, which
	# rejects the null this parameter holds when the caller omitted it.
	$resolveParams = @{}
	if ($PackageManager) { $resolveParams.PackageManager = $PackageManager }

	$managers = @(Resolve-PackageManagers @resolveParams)

	if ($managers.Count -eq 0) {
		Write-LogWarning "No package managers to upgrade"
		return
	}

	# The CLI each manager is driven through, used to confirm it is actually present before its
	# branch runs.
	$commands = @{ WinGet = "winget"; Scoop = "scoop"; Chocolatey = "choco" }

	$results = foreach ($manager in $managers) {
		if (-not (Get-Command $commands[$manager] -ErrorAction SilentlyContinue)) {
			Write-LogWarning "[$manager] is not installed on this machine - skipping its upgrade"
			continue
		}

		# Scoop and Chocolatey print right below the title; WinGet's next line brings its own blank one.
		Write-LogTitle "Upgrading all $manager Software" -BlankLineAfter:($manager -ne "WinGet")

		# Reset per manager so a branch whose CLI never sets one cannot inherit the previous manager's
		# exit code and report a failure that never happened.
		$exitCode = 0

		try {
			# Every manager follows the same two steps: reconcile its own pins with the app list, then
			# upgrade. The manager itself skips what it has pinned, so the pin holds for a hand-run
			# upgrade too - not just for this function. Everything a manager prints goes to the console,
			# never into the results this loop collects.
			Sync-AppPins -PackageManager $manager

			switch ($manager) {
				"WinGet" {
					# Read after Sync-AppPins: a pinned app is not in winget's update list.
					$installedApps = @(Get-WinGetInstalledApps)
					# Asked of winget rather than of the app list, so a pin somebody added by hand holds too:
					# naming an app in an upgrade would override it.
					$pinnedApps = @(Get-WinGetPinnedIds -AppId @($installedApps | ForEach-Object { $_.Id }))

					foreach ($app in $installedApps) {
						if ($app.Id -in $pinnedApps) {
							[pscustomobject]@{ Manager = 'WinGet'; App = $app.Id; Action = 'Upgrade'; Outcome = 'Pinned'; ExitCode = $null; Reason = ''; Unelevated = $false }
							continue
						}
						if (-not $app.UpdateAvailable) { continue }

						Write-LogTitle $app.Id
						$result = Invoke-WinGetPackage -AppId $app.Id -Action Upgrade -Source $app.Source
						if ($result.Outcome -eq 'Failed' -and $exitCode -eq 0) {
							$exitCode = if ($result.ExitCode) { $result.ExitCode } else { 'none' }
						}
						$result
					}
				}
				"Scoop" {
					# Read before anything is updated, so a stall here still means the whole upgrade was skipped.
					$scoopExport = @(Invoke-PackageManagerCommand -PackageManager Scoop -Arguments 'export') -join "`n" | ConvertFrom-Json

					Invoke-LoggedCommand { scoop update * }
					$exitCode = $LASTEXITCODE

					# `scoop update *` covers the current user's apps only.
					if ($scoopExport.apps | Where-Object { "$($_.Info)" -like '*Global install*' }) {
						Invoke-LoggedCommand { scoop update * --global }
						if ($exitCode -eq 0) { $exitCode = $LASTEXITCODE }
					}
				}
				"Chocolatey" {
					Invoke-LoggedCommand { choco upgrade all -y 2>&1 }
					$exitCode = $LASTEXITCODE
				}
			}

			if ($exitCode -eq 0) {
				Write-LogSuccess "Upgrading all $manager Software completed"
			}
			else {
				Write-LogError "Upgrading all $manager Software failed with exit code [$exitCode]"
				# WinGet reported each app on its own above.
				if ($manager -ne "WinGet") {
					[pscustomobject]@{ Manager = $manager; App = 'all apps'; Action = 'Upgrade'; Outcome = 'Failed'; ExitCode = $exitCode; Reason = 'at least one app was not upgraded, see its output above'; Unelevated = $false }
				}
			}
		}
		catch {
			# Reaching here skips the rest of this manager's branch, its bulk upgrade included - e.g. a
			# stalled `choco pin list` or `scoop export` that Invoke-PackageManagerCommand stopped - and moves
			# on to the next manager.
			Write-LogError "Upgrading all $manager Software skipped => $_"
			[pscustomobject]@{ Manager = $manager; App = 'all apps'; Action = 'Upgrade'; Outcome = 'Failed'; ExitCode = $null; Reason = "$_"; Unelevated = $false }
		}
	}

	if ($PassThru) { return $results }

	Show-PackageSummary -Result $results
}
