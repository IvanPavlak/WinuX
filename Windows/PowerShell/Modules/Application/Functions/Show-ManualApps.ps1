function Show-ManualApps {
	<#
	.SYNOPSIS
		Names the apps no package manager carries that are not installed on this machine yet.

	.DESCRIPTION
		Some software is in no package manager and has to be installed by hand. `ManualApps` in the
		configuration lists it, and this function names each listed app that is missing on this
		machine, with the link to get it from. It is a reminder: it downloads, installs and changes
		nothing, and prints nothing when no app is missing. Bootstrap calls it at the end of a run.

		An app counts as installed when an installed program of that name is registered in Windows,
		for the machine (64-bit or 32-bit) or for the current user. InstalledName is a wildcard
		pattern for that name ("MyVpn*"); without it the registered name has to be exactly Name.
		An app that registers nothing takes DetectionPath instead: a file or folder that exists
		when it is installed. It takes the configuration tokens ({User}, {Dev}, {MachineType},
		{AppData}, {RepoRoot}) and environment variables (%ProgramFiles%).

		Machine is a machine scope ("PC/Laptop", validated by Test-MachineTypeScope); absent, the
		entry applies to every machine. An entry that is not a hashtable, lacks Name or Url, has an
		unknown key, both InstalledName and DetectionPath, an invalid pattern or a path that is not
		absolute is reported and skipped; the other entries are still checked.

	.PARAMETER All
		Also show the listed apps that are installed.

	.EXAMPLE
		Show-ManualApps
		Names each app of ManualApps that is missing on this machine, with its link.

	.EXAMPLE
		Show-ManualApps -All
		Shows the installed ones as well.
	#>
	[CmdletBinding()]
	param(
		[Parameter()]
		[switch]$All
	)

	$uninstallKeys = @(
		'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
		'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
		'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
	)
	$validKeys = @('Name', 'Url', 'InstalledName', 'DetectionPath', 'Machine')

	try {
		$configured = @(Get-ConfigSetting -Path 'ManualApps' -Default @())
		$basePaths = if ($global:MachineType) { Get-ConfigSetting -Path 'BasePaths', $global:MachineType -Default @{} } else { @{} }

		# Read key by key: Get-ItemProperty over all of them stops at the first value it cannot convert.
		$installedNames = @(if ($configured.Count -gt 0) {
				foreach ($key in @(Get-ChildItem -Path $uninstallKeys -ErrorAction SilentlyContinue)) {
					$displayName = [string]$key.GetValue('DisplayName')
					if ($displayName) { $displayName }
				}
			})

		$apps = @(foreach ($entry in $configured) {
				if ($entry -isnot [hashtable]) {
					Write-LogError "ManualApps entry is not a hashtable, skipped => $entry"
					continue
				}

				$name = ([string]$entry['Name']).Trim()
				$url = ([string]$entry['Url']).Trim()
				$pattern = ([string]$entry['InstalledName']).Trim()
				$path = ([string]$entry['DetectionPath']).Trim()
				$label = if ($name) { $name } elseif ($url) { $url } else { '(no Name)' }

				$errors = @(foreach ($key in @($entry.Keys)) {
						if ($key -notin $validKeys) { "unknown key [$key] - valid keys: $($validKeys -join ', ')" }
					})
				if (-not $name) { $errors += 'Name is required' }
				if (-not $url) { $errors += 'Url is required' }
				if ($pattern -and $path) { $errors += 'InstalledName and DetectionPath exclude each other' }

				if ($path) {
					# Backslashes first: Expand-Hashtable turns a "/" path into a WSL /mnt path.
					$path = $path -replace '/', '\'
					if ($path.Contains('{') -and $basePaths.Dev -and $basePaths.User) {
						$path = [string](Expand-Hashtable -Source $path -DevPath $basePaths.Dev -UserPath $basePaths.User -MachineTypeName $global:MachineType -RepoRoot (Get-ConfigSetting -Path 'Projects.Self.Root' -Configuration $global:MachineSpecificPaths))
					}
					$path = [Environment]::ExpandEnvironmentVariables($path)
					if (-not [System.IO.Path]::IsPathFullyQualified($path)) { $errors += "DetectionPath must be absolute after expansion => $path" }
				}
				elseif ($pattern) {
					try { $null = '' -like $pattern }
					catch { $errors += "InstalledName is not a valid pattern => $pattern" }
				}
				else {
					$pattern = [WildcardPattern]::Escape($name)
				}

				if ($errors.Count -gt 0) {
					foreach ($message in $errors) { Write-LogError "ManualApps [$label]: $message" }
					continue
				}

				if ($entry['Machine'] -and -not (Test-MachineTypeScope -Scope ([string]$entry['Machine']) -Context "ManualApps [$name]")) { continue }

				[pscustomobject]@{
					Name      = $name
					Url       = $url
					Installed = if ($path) { Test-Path -LiteralPath $path } else { @($installedNames -like $pattern).Count -gt 0 }
				}
			})

		$shown = @($apps | Where-Object { $All -or -not $_.Installed })
		if ($shown.Count -eq 0) {
			if ($All) { Write-LogStep "No manual apps are listed for this machine" }
			return
		}

		Write-LogTitle "Manual Apps"
		foreach ($app in $shown) {
			if ($app.Installed) { Write-LogSuccess "Installed => $($app.Name)" }
			else { Write-LogWarning "Not installed, install it by hand => $($app.Name): $($app.Url)" }
		}
	}
	catch {
		Write-LogError "Could not check the manual apps => $($_.Exception.Message)" -Exception $_
	}
}
