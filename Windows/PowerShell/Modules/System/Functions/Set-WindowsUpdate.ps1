# Controls when Windows Update installs updates and restarts the machine on its own.
# Must be run as Administrator (the Windows Update policy is machine-wide).
#
# Policy values under HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU:
#   NoAutoUpdate         => 1 = no automatic updates at all, 0 = automatic updates as AUOptions says
#   AUOptions            => 2 = notify before download and install, 4 = download and install on a schedule
#   ScheduledInstallDay  => 0 = every day, 1 = Sunday ... 7 = Saturday (AUOptions 4 only)
#   ScheduledInstallTime => hour of the day, 0-23 (AUOptions 4 only)
# Policy values under HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate:
#   SetActiveHours, ActiveHoursStart, ActiveHoursEnd => the hours Windows never restarts in
function Set-WindowsUpdate {
	<#
	.SYNOPSIS
		Controls when Windows Update installs updates and restarts the machine on its own.

	.DESCRIPTION
		Writes the Windows Update policy for one of four modes:
		- Automatic: removes the values this function writes, so Windows decides again.
		- Notify: Windows checks and says updates are waiting; nothing downloads, installs or
		  restarts until you start it.
		- Scheduled: downloads on its own and installs on InstallDay at InstallHour.
		- Disabled: no automatic checking, download or install.
		ActiveHoursStart and ActiveHoursEnd (both or neither) set the hours Windows never restarts in,
		with any mode; Automatic without them removes the active hours policy too.

		With `-Auto`, reads the settings for the current machine type from `WindowsUpdate` in
		Configuration.psd1, falling back to its "Default" entry; explicit parameters override them.
		With no entry and no explicit parameter, -Auto changes nothing. Without `-Auto`, applies only
		the parameters passed. Requires administrator privileges.

	.PARAMETER Auto
		Reads the settings for the current machine type from configuration.

	.PARAMETER Mode
		Automatic, Notify, Scheduled or Disabled.

	.PARAMETER InstallDay
		Scheduled only: Everyday or a day of the week.

	.PARAMETER InstallHour
		Scheduled only: the hour of the day (0-23) updates install at.

	.PARAMETER ActiveHoursStart
		First hour (0-23) of the window Windows never restarts in.

	.PARAMETER ActiveHoursEnd
		Hour (0-23) the window ends at; at most 18 hours after ActiveHoursStart.

	.EXAMPLE
		Set-WindowsUpdate -Auto
		Applies the WindowsUpdate settings configured for this machine type.

	.EXAMPLE
		Set-WindowsUpdate -Mode Notify
		Nothing installs or restarts until you start it.

	.EXAMPLE
		Set-WindowsUpdate -Mode Scheduled -InstallDay Sunday -InstallHour 3 -ActiveHoursStart 7 -ActiveHoursEnd 23
		Installs on Sundays at 03:00 and never restarts between 07:00 and 23:00.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[switch]$Auto,

		[Parameter(Mandatory = $false)]
		[ValidateSet("Automatic", "Notify", "Scheduled", "Disabled")]
		[string]$Mode,

		[Parameter(Mandatory = $false)]
		[ValidateSet("Everyday", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")]
		[string]$InstallDay,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 23)]
		[nullable[int]]$InstallHour,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 23)]
		[nullable[int]]$ActiveHoursStart,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 23)]
		[nullable[int]]$ActiveHoursEnd
	)

	Test-AdminPrivileges

	Write-LogTitle "Configuring Windows Update"

	$knownKeys = @('Mode', 'InstallDay', 'InstallHour', 'ActiveHoursStart', 'ActiveHoursEnd')
	$modes = @('Automatic', 'Notify', 'Scheduled', 'Disabled')
	$days = @('Everyday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday')

	# --- Resolve settings: configuration as base (-Auto), explicit parameters win ---
	$requested = @{}
	$invalidEntry = $false
	$source = "Parameter"
	if ($Auto) {
		$MachineType = DetermineMachineType
		Write-LogStep " Machine type => [$MachineType]" -NoLeadingNewline

		$windowsUpdate = Get-ConfigSetting -Path 'WindowsUpdate'
		$machineConfig = $null
		if ((Test-ConfigValue $windowsUpdate) -and $windowsUpdate -is [hashtable]) {
			# A machine-type entry that is present wins over Default, even when it is not valid.
			$entryName = if ($windowsUpdate.ContainsKey($MachineType)) { $MachineType } elseif ($windowsUpdate.ContainsKey('Default')) { 'Default' } else { $null }
			if ($entryName) {
				$source = "WindowsUpdate.$entryName"
				if ($windowsUpdate[$entryName] -is [hashtable]) {
					$machineConfig = $windowsUpdate[$entryName]
				}
				else {
					Write-LogWarning "$source must be a hashtable of settings - skipped!"
					$invalidEntry = $true
				}
			}
		}
		if ($machineConfig) {
			foreach ($key in $machineConfig.Keys) {
				if ($knownKeys -notcontains [string]$key) {
					Write-LogWarning "$source.$key is not a known setting ($($knownKeys -join ', ')) - skipped!"
					continue
				}
				$requested[[string]$key] = $machineConfig[$key]
			}
		}
	}
	foreach ($key in $knownKeys) {
		if ($PSBoundParameters.ContainsKey($key) -and $null -ne $PSBoundParameters[$key]) {
			$requested[$key] = $PSBoundParameters[$key]
		}
	}
	# An explicit -Mode other than Scheduled overrides a configured schedule as a whole.
	if ($PSBoundParameters.ContainsKey('Mode') -and $Mode -ne 'Scheduled') {
		foreach ($key in @('InstallDay', 'InstallHour')) {
			if (-not $PSBoundParameters.ContainsKey($key)) { $requested.Remove($key) }
		}
	}

	# --- Validate; a bad value is warned about and left unmanaged ---
	$settings = @{}
	if ($requested.ContainsKey('Mode')) {
		$value = $requested.Mode
		if ($value -is [string] -and $modes -contains $value) {
			$settings.Mode = ($modes | Where-Object { $_ -eq $value })
		}
		else {
			Write-LogWarning "$source.Mode must be one of $($modes -join ', ') - skipped!"
		}
	}
	if ($requested.ContainsKey('InstallDay')) {
		$value = $requested.InstallDay
		if ($value -is [string] -and $days -contains $value) {
			$settings.InstallDay = ($days | Where-Object { $_ -eq $value })
		}
		else {
			Write-LogWarning "$source.InstallDay must be one of $($days -join ', ') - skipped!"
		}
	}
	foreach ($key in @('InstallHour', 'ActiveHoursStart', 'ActiveHoursEnd')) {
		if (-not $requested.ContainsKey($key)) { continue }
		$value = $requested[$key]
		$isWhole = ($value -is [int] -or $value -is [long] -or (($value -is [double] -or $value -is [decimal]) -and $value -eq [math]::Floor($value)))
		$hour = if ($isWhole) { [int]$value } else { $null }
		if ($null -eq $hour -or $hour -lt 0 -or $hour -gt 23) {
			Write-LogWarning "$source.$key must be an hour from 0 to 23 - skipped!"
			continue
		}
		$settings[$key] = $hour
	}

	# Scheduled needs its day and hour; they mean nothing to any other mode.
	if ($settings.Mode -eq 'Scheduled' -and -not ($settings.ContainsKey('InstallDay') -and $settings.ContainsKey('InstallHour'))) {
		Write-LogWarning "$source.Mode Scheduled needs both InstallDay and InstallHour - mode skipped!"
		$settings.Remove('Mode')
		$settings.Remove('InstallDay')
		$settings.Remove('InstallHour')
	}
	elseif ($settings.Mode -ne 'Scheduled') {
		foreach ($key in @('InstallDay', 'InstallHour')) {
			if ($settings.ContainsKey($key)) {
				Write-LogWarning "$source.$key applies to Mode Scheduled only - ignored!"
				$settings.Remove($key)
			}
		}
	}

	# Active hours: both or neither, a window of 1 to 18 hours (it may wrap past midnight).
	$hasStart = $settings.ContainsKey('ActiveHoursStart')
	$hasEnd = $settings.ContainsKey('ActiveHoursEnd')
	if ($hasStart -xor $hasEnd) {
		Write-LogWarning "$source needs both ActiveHoursStart and ActiveHoursEnd - active hours skipped!"
		$settings.Remove('ActiveHoursStart')
		$settings.Remove('ActiveHoursEnd')
	}
	elseif ($hasStart -and $hasEnd) {
		$span = ($settings.ActiveHoursEnd - $settings.ActiveHoursStart + 24) % 24
		if ($span -lt 1 -or $span -gt 18) {
			Write-LogWarning "$source active hours must span 1 to 18 hours (got $span) - active hours skipped!"
			$settings.Remove('ActiveHoursStart')
			$settings.Remove('ActiveHoursEnd')
		}
	}
	$hasActiveHours = $settings.ContainsKey('ActiveHoursStart')

	if (-not $settings.ContainsKey('Mode') -and -not $hasActiveHours) {
		if ($Auto -and $requested.Count -eq 0 -and -not $invalidEntry) {
			Write-LogWarning "WindowsUpdate not configured for [$MachineType] - leaving Windows Update as-is!"
		}
		elseif ($requested.Count -eq 0 -and -not $invalidEntry) {
			Write-LogWarning "No Windows Update setting passed - nothing to change!"
		}
		else {
			Write-LogWarning "No valid Windows Update setting left - nothing to change!"
		}
		return
	}

	$policyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"
	$auPath = "$policyPath\AU"
	$writes = [System.Collections.Generic.List[hashtable]]::new()
	$removals = [System.Collections.Generic.List[hashtable]]::new()
	$scheduleNames = @('ScheduledInstallDay', 'ScheduledInstallTime')

	switch ($settings.Mode) {
		'Automatic' {
			foreach ($name in @('NoAutoUpdate', 'AUOptions') + $scheduleNames) { $removals.Add(@{ Path = $auPath; Name = $name }) }
		}
		'Notify' {
			$writes.Add(@{ Path = $auPath; Name = 'NoAutoUpdate'; Value = 0 })
			$writes.Add(@{ Path = $auPath; Name = 'AUOptions'; Value = 2 })
			foreach ($name in $scheduleNames) { $removals.Add(@{ Path = $auPath; Name = $name }) }
		}
		'Scheduled' {
			$writes.Add(@{ Path = $auPath; Name = 'NoAutoUpdate'; Value = 0 })
			$writes.Add(@{ Path = $auPath; Name = 'AUOptions'; Value = 4 })
			$writes.Add(@{ Path = $auPath; Name = 'ScheduledInstallDay'; Value = [array]::IndexOf($days, $settings.InstallDay) })
			$writes.Add(@{ Path = $auPath; Name = 'ScheduledInstallTime'; Value = $settings.InstallHour })
		}
		'Disabled' {
			$writes.Add(@{ Path = $auPath; Name = 'NoAutoUpdate'; Value = 1 })
			foreach ($name in @('AUOptions') + $scheduleNames) { $removals.Add(@{ Path = $auPath; Name = $name }) }
		}
	}

	if ($hasActiveHours) {
		$writes.Add(@{ Path = $policyPath; Name = 'SetActiveHours'; Value = 1 })
		$writes.Add(@{ Path = $policyPath; Name = 'ActiveHoursStart'; Value = $settings.ActiveHoursStart })
		$writes.Add(@{ Path = $policyPath; Name = 'ActiveHoursEnd'; Value = $settings.ActiveHoursEnd })
	}
	elseif ($settings.Mode -eq 'Automatic') {
		foreach ($name in @('SetActiveHours', 'ActiveHoursStart', 'ActiveHoursEnd')) { $removals.Add(@{ Path = $policyPath; Name = $name }) }
	}

	try {
		foreach ($write in $writes) {
			if (-not (Test-Path $write.Path)) {
				New-Item -Path $write.Path -Force -ErrorAction Stop | Out-Null
			}
			Set-ItemProperty -Path $write.Path -Name $write.Name -Value $write.Value -Type DWord -Force -ErrorAction Stop
		}
		foreach ($removal in $removals) {
			if (Test-Path $removal.Path) {
				Remove-ItemProperty -Path $removal.Path -Name $removal.Name -ErrorAction SilentlyContinue
			}
		}

		if ($settings.ContainsKey('Mode')) {
			$detail = switch ($settings.Mode) {
				'Automatic' { "Windows decides" }
				'Notify' { "notify, install only when started" }
				'Scheduled' { "install $($settings.InstallDay) at $('{0:D2}' -f $settings.InstallHour):00" }
				'Disabled' { "no automatic updates" }
			}
			Write-LogStep " Mode => $($settings.Mode) ($detail)"
		}
		if ($hasActiveHours) {
			Write-LogStep " Active hours => $('{0:D2}' -f $settings.ActiveHoursStart):00-$('{0:D2}' -f $settings.ActiveHoursEnd):00"
		}
		elseif ($settings.Mode -eq 'Automatic') {
			Write-LogStep " Active hours => Windows decides"
		}

		Write-LogSuccess "Windows Update settings applied!"
	}
	catch {
		Write-LogError "[$($_.Exception.Message)]"
		return
	}
}
