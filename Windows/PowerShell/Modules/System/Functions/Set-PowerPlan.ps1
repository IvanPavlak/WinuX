# List all available plans with => powercfg /list
# Delete duplicates with => powercfg -delete <GUID>
function Set-PowerPlan {
	<#
	.SYNOPSIS
		Sets the Windows power plan to Balanced, HighPerformance, or UltimatePerformance.

	.DESCRIPTION
		With `-Auto`, reads the power plan for the current machine type from
		`PowerPlans[MachineType]` in Configuration.psd1 and applies it.
		With no entry for the machine type, -Auto leaves the active plan as-is.
		-Auto also applies `PowerTimeouts[MachineType]`: SleepPluggedIn, SleepOnBattery,
		HibernatePluggedIn, HibernateOnBattery, DisplayPluggedIn, DisplayOnBattery, in minutes
		(0 = never), written into every power scheme so a plan switch keeps them; a key left out
		is not managed (a machine that must never sleep on mains power but may turn its display
		off sets SleepPluggedIn = 0 and HibernatePluggedIn = 0 only).
		Without `-Auto`, accepts a `-Mode` parameter (Balanced, HighPerformance, UltimatePerformance);
		with neither, prompts for a mode (Enter = Balanced).
		Skips when the plan is already active; UltimatePerformance duplicates the hidden scheme
		first when it is missing.
		Requires administrator privileges.

	.PARAMETER Auto
		Reads the power plan for the current machine type from configuration.

	.PARAMETER Mode
		Power plan mode: "Balanced", "HighPerformance", or "UltimatePerformance".
		Combined with `-Auto`, an explicit -Mode wins and configuration is not read.

	.EXAMPLE
		Set-PowerPlan -Auto
		Applies the configured power plan for the machine type.

	.EXAMPLE
		Set-PowerPlan -Mode "HighPerformance"
		Sets the power plan to High Performance.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[switch]$Auto,

		[Parameter(Mandatory = $false, Position = 0)]
		[ValidateSet("Balanced", "HighPerformance", "UltimatePerformance")]
		[string]$Mode
	)

	Test-AdminPrivileges

	Write-LogTitle "Setting Performance Mode"

	# --- Resolve mode from configuration, parameter, or interactive selection ---
	if ($Auto) {
		$MachineType = DetermineMachineType
		Write-LogStep " Machine type => [$MachineType]"

		if (-not $PSBoundParameters.ContainsKey('Mode')) {
			$powerPlans = Get-ConfigSetting -Path 'PowerPlans'
			$configMode = if (Test-ConfigValue $powerPlans) { $powerPlans[$MachineType] } else { $null }

			# Empty-by-default contract: unconfigured means the user never opted
			# into power plan management, so -Auto changes nothing.
			if (Confirm-ConfigValue $configMode "No power plan configured for [$MachineType] (PowerPlans) - leaving power plan as-is!") {
				$Mode = $configMode
				Write-LogStep " Power plan from configuration => [$Mode]"
			}
		}

		# Sleep timeouts follow the plan, so they land in the scheme that is active then.
		$powerTimeouts = Get-ConfigSetting -Path 'PowerTimeouts'
		$timeouts = if ((Test-ConfigValue $powerTimeouts) -and $powerTimeouts -is [hashtable]) { $powerTimeouts[$MachineType] } else { $null }
	}
	elseif (-not $Mode) {
		$selection = Resolve-Selection `
			-OptionList @("Balanced", "HighPerformance", "UltimatePerformance") `
			-PromptMessage "Select power plan mode (or press Enter for default => Balanced)" `
			-HideMenuTitle `
			-AllowEmptyPromptResponse:$true

		if ($selection) {
			$Mode = $selection
		}
		else {
			$Mode = "Balanced"
		}
	}

	# --- Sleep, hibernate and display timeouts (-Auto, PowerTimeouts) ---
	# Minutes, 0 = never; written into every power scheme (as Set-PowerButtonActions does), so
	# switching plans keeps them. A key left out is not managed.
	if ($Auto -and $timeouts -is [hashtable] -and $timeouts.Count -gt 0) {
		$timeoutMap = [ordered]@{
			SleepPluggedIn     = @{ Group = "SUB_SLEEP"; Setting = "STANDBYIDLE"; Type = "AC" }
			SleepOnBattery     = @{ Group = "SUB_SLEEP"; Setting = "STANDBYIDLE"; Type = "DC" }
			HibernatePluggedIn = @{ Group = "SUB_SLEEP"; Setting = "HIBERNATEIDLE"; Type = "AC" }
			HibernateOnBattery = @{ Group = "SUB_SLEEP"; Setting = "HIBERNATEIDLE"; Type = "DC" }
			DisplayPluggedIn   = @{ Group = "SUB_VIDEO"; Setting = "VIDEOIDLE"; Type = "AC" }
			DisplayOnBattery   = @{ Group = "SUB_VIDEO"; Setting = "VIDEOIDLE"; Type = "DC" }
		}
		foreach ($key in $timeouts.Keys) {
			if (-not $timeoutMap.Contains([string]$key)) {
				Write-LogWarning "PowerTimeouts.$MachineType.$key is not a known timeout ($($timeoutMap.Keys -join ', ')) - skipped!"
			}
		}
		$schemeGuids = @(powercfg /list | ForEach-Object { if ($_ -match "([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})") { $matches[1] } })
		$changedTimeouts = $false
		foreach ($key in $timeoutMap.Keys) {
			if (-not $timeouts.ContainsKey($key)) { continue }
			$minutes = $timeouts[$key] -as [int]
			if ($null -eq $minutes -or $minutes -lt 0) {
				Write-LogWarning "PowerTimeouts.$MachineType.$key must be a number of minutes (0 = never) - skipped!"
				continue
			}
			$entry = $timeoutMap[$key]
			foreach ($guid in $schemeGuids) {
				if ($entry.Type -eq "AC") {
					powercfg /SETACVALUEINDEX $guid $entry.Group $entry.Setting ($minutes * 60) 2>&1 | Out-Null
				}
				else {
					powercfg /SETDCVALUEINDEX $guid $entry.Group $entry.Setting ($minutes * 60) 2>&1 | Out-Null
				}
			}
			$changedTimeouts = $true
			Write-LogStep " $key => $(if ($minutes -eq 0) { 'never' } else { "$minutes min" })"
		}
		if ($changedTimeouts) {
			# Re-activate the current scheme so the new values apply now.
			powercfg /SETACTIVE SCHEME_CURRENT 2>&1 | Out-Null
			Write-LogSuccess "Power timeouts set in $($schemeGuids.Count) power scheme(s)"
		}
	}

	if (-not $Mode) {
		return
	}

	# --- Map mode names to powercfg match patterns ---
	$modeMatchMap = @{
		"Balanced"            = "Balanced"
		"HighPerformance"     = "High performance"
		"UltimatePerformance" = "Ultimate performance"
	}

	try {
		$activeSchemeOutput = powercfg /getactivescheme
		$matchPattern = $modeMatchMap[$Mode]

		# --- Idempotency check ---
		if ($activeSchemeOutput -match $matchPattern) {
			Write-LogWarning "Power plan already activated => [$matchPattern]"
			return
		}

		Write-LogTitle "Configuring $matchPattern Mode"

		if ($Mode -eq "UltimatePerformance") {
			$allSchemes = powercfg /list
			$perfScheme = $allSchemes | Where-Object { $_ -match "(Ultimate performance|Ultimate Performance)" } | Select-Object -First 1

			if (-not $perfScheme) {
				Write-LogStep " Duplicating Ultimate Performance scheme..."
				Invoke-LoggedCommand { powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1 }

				if ($LASTEXITCODE -ne 0) {
					throw "Failed to duplicate Ultimate Performance scheme"
				}

				$allSchemes = powercfg /list
				$perfScheme = $allSchemes | Where-Object { $_ -match "Ultimate Performance" } | Select-Object -First 1
			}

			if ($perfScheme -match "([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})") {
				$perfSchemeGuid = $matches[1]
				Invoke-LoggedCommand { powercfg /s $perfSchemeGuid 2>&1 }

				if ($LASTEXITCODE -ne 0) {
					throw "Failed to activate Ultimate performance mode"
				}
			}
			else {
				throw "Could not find Ultimate Performance scheme GUID"
			}
		}
		elseif ($Mode -eq "HighPerformance") {
			Invoke-LoggedCommand { powercfg /s SCHEME_MIN 2>&1 }

			if ($LASTEXITCODE -ne 0) {
				throw "Failed to activate High performance mode!"
			}
		}
		elseif ($Mode -eq "Balanced") {
			Invoke-LoggedCommand { powercfg /s SCHEME_BALANCED 2>&1 }

			if ($LASTEXITCODE -ne 0) {
				throw "Failed to activate Balanced mode!"
			}
		}

		Write-LogSuccess "Performance mode set to [$matchPattern]"
		Write-Host -ForegroundColor Green "`nCurrent active power plan => $(powercfg /getactivescheme)"
	}
	catch {
		Write-LogError " Error => [$($_.Exception.Message)]"
		return
	}
}
