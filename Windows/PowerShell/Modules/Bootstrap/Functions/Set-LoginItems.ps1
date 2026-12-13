function Set-LoginItems {
	<#
	.SYNOPSIS
		Makes the apps listed in LoginItems start when this user signs in.

	.DESCRIPTION
		The Windows counterpart of Foundation's Set-LoginItems. Each entry of `LoginItems` in the
		configuration names an app (Path, optional Arguments, Name and Machine scope). An entry
		whose Name already starts at sign-in is left alone, a missing one is added as a value of
		the current user's Run key (HKCU\Software\Microsoft\Windows\CurrentVersion\Run), and an
		app that is not installed is skipped with a warning. Items are only added, never removed
		or changed, so an entry the user turned off in Task Manager stays off.

		An app counts as starting at sign-in when a value of that Name is in the Run key of the
		current user or of the machine (64-bit or 32-bit), or a file of that base name is in the
		user's or the common Startup folder. Names compare case-insensitively.

		Windows has no generic way to start an app hidden: pass the app's own switch in
		Arguments (`--tray`, `--minimized`, `-silent`).

		Path takes the configuration tokens ({User}, {Dev}, {MachineType}) and environment
		variables (%LOCALAPPDATA%). Name defaults to the file name of Path without its extension.
		Machine is a machine scope ("PC/Laptop", validated by Test-MachineTypeScope); absent, the
		entry applies to every machine. An entry with an unknown key or without Path, an entry
		that is not a hashtable, and entries that share one Name are reported and skipped. Writing to HKCU needs no Administrator privileges. Bootstrap calls this as
		the step LoginItems; on the empty base list it adds nothing.

	.PARAMETER List
		Show the login items and change nothing: one object per entry of LoginItems with Name,
		State (Present, Missing, NotInstalled, OtherMachine or Invalid), Source and Command, then
		one per app that already starts at sign-in without being listed (State Unlisted).

	.PARAMETER DryRun
		Log what would be added and change nothing.

	.OUTPUTS
		None; with -List, one [pscustomobject] per login item.

	.EXAMPLE
		Set-LoginItems
		Adds the listed apps that do not start at sign-in yet.

	.EXAMPLE
		Set-LoginItems -List
		Shows each listed app and whether it starts at sign-in, then the unlisted ones.

	.EXAMPLE
		Set-LoginItems -DryRun
		Shows what a real run would add.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter()]
		[switch]$List,

		[Parameter()]
		[switch]$DryRun
	)

	$userRunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
	$runKeys = [ordered]@{
		'HKCU Run'        = $userRunKey
		'HKLM Run'        = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
		'HKLM Run 32-bit' = 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
	}
	$startupFolders = [ordered]@{
		'Startup folder'        = [Environment]::GetFolderPath('Startup')
		'Common Startup folder' = [Environment]::GetFolderPath('CommonStartup')
	}
	$validKeys = @('Name', 'Path', 'Arguments', 'Machine')
	# Get-ItemProperty adds these to the values of a registry key.
	$providerProperties = @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')

	# What starts at sign-in today: name => source and command.
	$present = [ordered]@{}
	foreach ($source in $runKeys.Keys) {
		$values = Get-ItemProperty -Path $runKeys[$source] -ErrorAction SilentlyContinue
		if (-not $values) { continue }
		foreach ($property in @($values.PSObject.Properties | Where-Object { $_.Name -notin $providerProperties })) {
			if (-not $present.Contains($property.Name)) {
				$present[$property.Name] = [pscustomobject]@{ Source = $source; Command = [string]$property.Value }
			}
		}
	}
	foreach ($source in $startupFolders.Keys) {
		$folder = $startupFolders[$source]
		if (-not $folder) { continue }
		foreach ($file in @(Get-ChildItem -LiteralPath $folder -File -ErrorAction SilentlyContinue)) {
			if ($file.Name -ieq 'desktop.ini') { continue }
			if (-not $present.Contains($file.BaseName)) {
				$present[$file.BaseName] = [pscustomobject]@{ Source = $source; Command = $file.FullName }
			}
		}
	}

	$basePaths = Get-ConfigSetting -Path 'BasePaths' -Default @{}
	$machinePaths = $basePaths[$global:MachineType]
	$devPath = if ($machinePaths) { $machinePaths.Dev } else { $null }
	$userPath = if ($machinePaths) { $machinePaths.User } else { $null }

	# The configured entries, resolved.
	$entries = @(foreach ($entry in @(Get-ConfigSetting -Path 'LoginItems' -Default @())) {
			if ($entry -isnot [hashtable]) {
				Write-LogError "LoginItems entry is not a hashtable, skipped => $entry"
				[pscustomobject]@{ Name = [string]$entry; Path = $null; Command = ''; State = 'Invalid' }
				continue
			}

			$rawPath = ([string]$entry['Path']).Trim()
			$label = if ($entry['Name']) { [string]$entry['Name'] } elseif ($rawPath) { $rawPath } else { '(no Path)' }
			$errors = @(foreach ($key in @($entry.Keys)) {
					if ($key -notin $validKeys) { "unknown key [$key] - valid keys: $($validKeys -join ', ')" }
				})
			if (-not $rawPath) { $errors += 'Path is required' }

			$path = $null
			if ($rawPath) {
				$path = $rawPath
				# Expand-Hashtable needs every base path; without them the tokens stay as written,
				# and the path is then reported as not installed.
				if ($path.Contains('{') -and $devPath -and $userPath -and $global:MachineType) {
					$path = [string](Expand-Hashtable -Source $path -DevPath $devPath -UserPath $userPath -MachineTypeName $global:MachineType)
				}
				$path = [Environment]::ExpandEnvironmentVariables($path)
			}
			$name = ([string]$entry['Name']).Trim()
			if (-not $name -and $path) { $name = [System.IO.Path]::GetFileNameWithoutExtension($path) }
			$arguments = ([string]$entry['Arguments']).Trim()
			$command = if ($path) { "`"$path`"" } else { '' }
			if ($arguments) { $command = "$command $arguments" }

			$state = 'Missing'
			if ($errors.Count -gt 0) {
				foreach ($message in $errors) { Write-LogError "LoginItems [$label]: $message" }
				$state = 'Invalid'
			}
			elseif ($entry['Machine'] -and -not (Test-MachineTypeScope -Scope ([string]$entry['Machine']) -Context "LoginItems [$name]")) {
				$state = 'OtherMachine'
			}
			elseif ($present.Contains($name)) {
				$state = 'Present'
			}
			elseif (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
				$state = 'NotInstalled'
			}

			[pscustomobject]@{
				Name    = $name
				Path    = $path
				Command = $command
				State   = $state
			}
		})

	# Two entries with one Name would write the same Run value, the last one silently winning:
	# report the clash and add neither.
	$duplicateNames = @($entries | Where-Object { $_.State -ne 'Invalid' -and $_.Name } | Group-Object Name | Where-Object Count -gt 1 | ForEach-Object Name)
	foreach ($entry in $entries) {
		if ($entry.Name -in $duplicateNames -and $entry.State -ne 'Invalid') {
			Write-LogError "LoginItems: more than one entry has the Name [$($entry.Name)] - give each a Name of its own => $($entry.Path)"
			$entry.State = 'Invalid'
		}
	}

	if ($List) {
		foreach ($entry in $entries) {
			$source = if ($entry.State -eq 'Present') { $present[$entry.Name].Source } else { $null }
			[pscustomobject]@{ Name = $entry.Name; State = $entry.State; Source = $source; Command = $entry.Command }
		}
		$listedNames = @($entries | ForEach-Object { $_.Name })
		foreach ($name in $present.Keys) {
			if ($listedNames -contains $name) { continue }
			[pscustomobject]@{ Name = $name; State = 'Unlisted'; Source = $present[$name].Source; Command = $present[$name].Command }
		}
		return
	}

	$toAdd = @($entries | Where-Object { $_.State -eq 'Missing' })
	foreach ($entry in @($entries | Where-Object { $_.State -eq 'NotInstalled' })) {
		Write-LogWarning "Not installed, not added to the login items => $($entry.Path)"
	}

	if ($toAdd.Count -eq 0) {
		Write-LogStep "No login items to add on this machine"
		return
	}

	Write-LogTitle "Login Items"

	$failed = 0
	# The first line under the title keeps its leading blank line; the rest follow it directly.
	$listed = $false
	foreach ($entry in $toAdd) {
		if ($DryRun) {
			Write-LogStep "Would add [$($entry.Name)] => $($entry.Command)" -NoLeadingNewline:$listed
			$listed = $true
			continue
		}

		try {
			New-ItemProperty -Path $userRunKey -Name $entry.Name -Value $entry.Command -PropertyType String -Force -ErrorAction Stop | Out-Null
			Write-LogSuccess "Added [$($entry.Name)] => $($entry.Command)" -NoLeadingNewline:$listed
		}
		catch {
			$failed++
			Write-LogError "Could not add [$($entry.Name)] => $($_.Exception.Message)" -Exception $_ -NoLeadingNewline:$listed
		}
		$listed = $true
	}

	if ($failed -gt 0) {
		Write-LogWarning "Login items: $failed item(s) could not be added"
	}
}
