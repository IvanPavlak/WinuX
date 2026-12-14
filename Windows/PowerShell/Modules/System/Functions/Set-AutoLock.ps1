# Controls what locks the machine or asks for sign-in on its own.
# Must be run as Administrator (power schemes and the machine inactivity policy are machine-wide).
#
# powercfg setting aliases:
#   SUB_NONE    => "No subgroup" settings group
#   CONSOLELOCK => Require a password on wakeup (1 = yes, 0 = no)
# Registry values:
#   HKCU\Control Panel\Desktop DelayLockInterval            => "If you've been away" on modern standby
#                                                              machines (0 = every time, 0xFFFFFFFF = never)
#   HKCU\Control Panel\Desktop ScreenSaveActive             => screen saver on ("1") / off ("0")
#   HKCU\Control Panel\Desktop ScreenSaverIsSecure          => "On resume, display logon screen"
#   HKLM\...\Policies\System InactivityTimeoutSecs          => machine inactivity limit (0 = off)
#   HKCU\...\Windows NT\CurrentVersion\Winlogon EnableGoodbye => Dynamic Lock
function Set-AutoLock {
	<#
	.SYNOPSIS
		Controls whether Windows locks the machine or asks for sign-in on its own.

	.DESCRIPTION
		Manages the settings that lock a machine without anyone asking for it:
		- RequireSignInPluggedIn / RequireSignInOnBattery: ask for sign-in after waking from sleep
		  (powercfg CONSOLELOCK, written into every power scheme so a plan switch keeps it). When both
		  are $false, "If you've been away" (DelayLockInterval, used by modern standby machines) is
		  set to Never as well; when either is $true and it was Never, it goes back to Every time.
		- ScreenSaver: the screen saver on or off.
		- ScreenSaverLock: show the sign-in screen on resume from the screen saver.
		- InactivityLockSeconds: the machine inactivity limit policy (InactivityTimeoutSecs), in
		  seconds, 0 = off.
		- DynamicLock: lock when a paired phone goes out of range.

		With `-Auto`, reads the settings for the current machine type from `AutoLock` in
		Configuration.psd1; explicit parameters override them. A setting left out is not managed.
		With no entry for the machine type and no explicit parameter, -Auto changes nothing.
		Without `-Auto`, applies only the parameters passed.
		Requires administrator privileges.

	.PARAMETER Auto
		Reads the settings for the current machine type from configuration.

	.PARAMETER RequireSignInPluggedIn
		Ask for sign-in after waking from sleep while plugged in.

	.PARAMETER RequireSignInOnBattery
		Ask for sign-in after waking from sleep on battery.

	.PARAMETER ScreenSaver
		Turn the screen saver on or off.

	.PARAMETER ScreenSaverLock
		Show the sign-in screen on resume from the screen saver.

	.PARAMETER InactivityLockSeconds
		Machine inactivity limit in seconds (0 = off, at most 599940).

	.PARAMETER DynamicLock
		Lock the machine when a paired phone goes out of range.

	.EXAMPLE
		Set-AutoLock -Auto
		Applies the AutoLock settings configured for this machine type.

	.EXAMPLE
		Set-AutoLock -RequireSignInPluggedIn $false -RequireSignInOnBattery $false
		Never asks for sign-in after sleep; every other setting is left as it is.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[switch]$Auto,

		[Parameter(Mandatory = $false)]
		[nullable[bool]]$RequireSignInPluggedIn,

		[Parameter(Mandatory = $false)]
		[nullable[bool]]$RequireSignInOnBattery,

		[Parameter(Mandatory = $false)]
		[nullable[bool]]$ScreenSaver,

		[Parameter(Mandatory = $false)]
		[nullable[bool]]$ScreenSaverLock,

		[Parameter(Mandatory = $false)]
		[ValidateRange(0, 599940)]
		[nullable[int]]$InactivityLockSeconds,

		[Parameter(Mandatory = $false)]
		[nullable[bool]]$DynamicLock
	)

	Test-AdminPrivileges

	Write-LogTitle "Configuring Automatic Lock"

	$knownKeys = @('RequireSignInPluggedIn', 'RequireSignInOnBattery', 'ScreenSaver', 'ScreenSaverLock', 'InactivityLockSeconds', 'DynamicLock')

	# --- Resolve settings: configuration as base (-Auto), explicit parameters win ---
	$requested = @{}
	$source = "Parameter"
	if ($Auto) {
		$MachineType = DetermineMachineType
		Write-LogStep " Machine type => [$MachineType]" -NoLeadingNewline
		$source = "AutoLock.$MachineType"

		$autoLock = Get-ConfigSetting -Path 'AutoLock'
		$machineConfig = if ((Test-ConfigValue $autoLock) -and $autoLock -is [hashtable]) { $autoLock[$MachineType] } else { $null }
		if ($machineConfig -is [hashtable]) {
			foreach ($key in $machineConfig.Keys) {
				if ($knownKeys -notcontains [string]$key) {
					Write-LogWarning "AutoLock.$MachineType.$key is not a known setting ($($knownKeys -join ', ')) - skipped!"
					continue
				}
				$requested[[string]$key] = $machineConfig[$key]
			}
		}
	}
	foreach ($key in $knownKeys) {
		if ($null -ne $PSBoundParameters[$key]) {
			$requested[$key] = $PSBoundParameters[$key]
		}
	}

	# --- Validate value types; a bad value is warned about and left unmanaged ---
	$settings = @{}
	foreach ($key in $knownKeys) {
		if (-not $requested.ContainsKey($key)) { continue }
		$value = $requested[$key]
		if ($key -eq 'InactivityLockSeconds') {
			$seconds = $value -as [int]
			if ($value -is [bool] -or $null -eq $seconds -or $seconds -lt 0 -or $seconds -gt 599940) {
				Write-LogWarning "$source.$key must be a number of seconds from 0 (off) to 599940 - skipped!"
				continue
			}
			$settings[$key] = $seconds
		}
		elseif ($value -is [bool]) {
			$settings[$key] = $value
		}
		else {
			Write-LogWarning "$source.$key must be `$true or `$false - skipped!"
		}
	}

	if ($settings.Count -eq 0) {
		if ($Auto) {
			Write-LogWarning "AutoLock not configured for [$MachineType] - leaving lock settings as-is!"
		}
		else {
			Write-LogWarning "No lock setting passed - nothing to change!"
		}
		return
	}

	$desktopPath = "HKCU:\Control Panel\Desktop"
	$systemPolicyPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
	$winlogonPath = "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon"
	$onOff = @{ $true = "on"; $false = "off" }

	try {
		# --- Sign-in after sleep: CONSOLELOCK in every power scheme ---
		$signInTypes = [ordered]@{ RequireSignInPluggedIn = "AC"; RequireSignInOnBattery = "DC" }
		$signInKeys = @($signInTypes.Keys | Where-Object { $settings.ContainsKey($_) })
		if ($signInKeys.Count -gt 0) {
			$schemeGuids = @(powercfg /list | ForEach-Object { if ($_ -match "([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})") { $matches[1] } })
			foreach ($key in $signInKeys) {
				$index = [int]$settings[$key]
				foreach ($guid in $schemeGuids) {
					if ($signInTypes[$key] -eq "AC") {
						$output = powercfg /SETACVALUEINDEX $guid SUB_NONE CONSOLELOCK $index 2>&1
					}
					else {
						$output = powercfg /SETDCVALUEINDEX $guid SUB_NONE CONSOLELOCK $index 2>&1
					}
					if ($LASTEXITCODE -ne 0) {
						throw "powercfg could not set $key in scheme $guid (exit code $LASTEXITCODE): $(($output | Out-String).Trim())"
					}
				}
				Write-LogStep " $key => $(if ($settings[$key]) { 'on wake' } else { 'never' })"
			}
			# Re-activate the current scheme so the new values apply now.
			powercfg /SETACTIVE SCHEME_CURRENT 2>&1 | Out-Null
		}

		# --- Registry-backed settings ---
		$writes = [System.Collections.Generic.List[hashtable]]::new()

		# Modern standby machines read "If you've been away" from DelayLockInterval instead of
		# CONSOLELOCK. -1 is written as DWORD 0xFFFFFFFF (Never); 0 is Every time.
		$neverDelay = -1
		$wantsNever = ($settings.ContainsKey('RequireSignInPluggedIn') -and -not $settings.RequireSignInPluggedIn) -and
			($settings.ContainsKey('RequireSignInOnBattery') -and -not $settings.RequireSignInOnBattery)
		$wantsSignIn = ($settings.RequireSignInPluggedIn -eq $true) -or ($settings.RequireSignInOnBattery -eq $true)
		if ($wantsNever) {
			$writes.Add(@{ Path = $desktopPath; Name = "DelayLockInterval"; Value = $neverDelay; Type = "DWord"; Label = "Sign-in when away (modern standby) => never" })
		}
		elseif ($wantsSignIn) {
			$currentDelay = (Get-ItemProperty -Path $desktopPath -Name DelayLockInterval -ErrorAction SilentlyContinue).DelayLockInterval
			if ($currentDelay -eq $neverDelay) {
				$writes.Add(@{ Path = $desktopPath; Name = "DelayLockInterval"; Value = 0; Type = "DWord"; Label = "Sign-in when away (modern standby) => every time" })
			}
		}

		if ($settings.ContainsKey('ScreenSaver')) {
			$writes.Add(@{ Path = $desktopPath; Name = "ScreenSaveActive"; Value = [string][int]$settings.ScreenSaver; Type = "String"; Label = "ScreenSaver => $($onOff[$settings.ScreenSaver])" })
		}
		if ($settings.ContainsKey('ScreenSaverLock')) {
			$writes.Add(@{ Path = $desktopPath; Name = "ScreenSaverIsSecure"; Value = [string][int]$settings.ScreenSaverLock; Type = "String"; Label = "ScreenSaverLock => $($onOff[$settings.ScreenSaverLock])" })
		}
		if ($settings.ContainsKey('InactivityLockSeconds')) {
			$seconds = $settings.InactivityLockSeconds
			$writes.Add(@{ Path = $systemPolicyPath; Name = "InactivityTimeoutSecs"; Value = $seconds; Type = "DWord"; Label = "InactivityLockSeconds => $(if ($seconds -eq 0) { 'off' } else { "$seconds s" })" })
		}
		if ($settings.ContainsKey('DynamicLock')) {
			$writes.Add(@{ Path = $winlogonPath; Name = "EnableGoodbye"; Value = [int]$settings.DynamicLock; Type = "DWord"; Label = "DynamicLock => $($onOff[$settings.DynamicLock])" })
		}

		foreach ($write in $writes) {
			if (-not (Test-Path $write.Path)) {
				New-Item -Path $write.Path -Force -ErrorAction Stop | Out-Null
			}
			Set-ItemProperty -Path $write.Path -Name $write.Name -Value $write.Value -Type $write.Type -Force -ErrorAction Stop
			Write-LogStep " $($write.Label)"
		}

		Write-LogSuccess "Automatic lock settings applied!"
	}
	catch {
		Write-LogError "[$($_.Exception.Message)]"
		return
	}
}
