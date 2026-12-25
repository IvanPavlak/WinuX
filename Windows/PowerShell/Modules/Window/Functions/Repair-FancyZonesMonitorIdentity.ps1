function Repair-FancyZonesMonitorIdentity {
	<#
	.SYNOPSIS
		Makes FancyZones tell monitors of the same model apart again by correcting their entries in applied-layouts.json.

	.DESCRIPTION
		FancyZones looks a monitor's layout up in applied-layouts.json by EDID code, virtual desktop,
		serial number, and then by PnP instance path OR display number. Between monitors of the same
		model that is ambiguous in two ways:

		- the display numbers (the digits of \\.\DISPLAY1) can change between two boots or when a
		  monitor is unplugged, so an entry saved for one monitor carries the number ANOTHER one has
		  now, and answers for both;
		- FancyZones gives every monitor of a model the serial number of the last one it enumerated,
		  so the serial saved in an entry says nothing about which monitor it belongs to.

		Monitors then share one entry: a layout applied to either shows on both, and windows meant for
		the other grid have no zone to land in. Restarting FancyZones reloads the same file and
		changes nothing.

		For every attached model whose entries can be confused, this function rewrites them so that
		each one can only match its own monitor:

		- an attached monitor's entry gets the display number the monitor has now, and an empty serial
		  number, which leaves the instance path to decide (FancyZones fills the serial in again the
		  next time it starts);
		- several entries of one monitor on one desktop become one, keeping the one that already had
		  the right number, else the first;
		- the entry of a detached monitor that holds the number of an attached one gets number 0,
		  which matches no display. Its layout is kept for when the monitor is back.

		A model can be confused when two or more of its monitors are attached, or when the file holds
		entries of another monitor of that model, or several of the same one, next to those of the
		attached one. Everything else is left exactly as it is: other models, a monitor FancyZones
		has no entry for yet (one moved to another port keeps using its old entry, which is how
		FancyZones carries its layout over), entries without an instance path, a model with a
		display whose instance path or number is unknown, a file that does not parse, and the file
		itself when nothing needs correcting.

		Apply-FancyZones calls it before it reads the applied state, and once more at the end when it
		corrected something, in case FancyZones saved its old copy over the correction.

	.PARAMETER DisplayToEdidMap
		Display name ("\\.\DISPLAY1") to EDID code, as Get-MonitorDeviceIdentityMap returns it.

	.PARAMETER DisplayToInstanceMap
		Display name to PnP instance path, as Get-MonitorDeviceIdentityMap returns it.

	.PARAMETER AppliedLayoutsPath
		Path of applied-layouts.json. Defaults to the FancyZones data directory under %LOCALAPPDATA%.

	.OUTPUTS
		PSCustomObject with Repaired (bool: the file was rewritten), CorrectedCount (entries whose
		number or serial changed), MergedCount (entries dropped as a second one of the same monitor
		and desktop) and Error (the message of a failed read or write, or $null).

	.EXAMPLE
		$identity = Get-MonitorDeviceIdentityMap
		$repair = Repair-FancyZonesMonitorIdentity -DisplayToEdidMap $identity.Edid -DisplayToInstanceMap $identity.Instance
		if ($repair.Repaired) { "FancyZones reloads the corrected entries" }
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter()]
		[AllowNull()]
		[System.Collections.IDictionary]$DisplayToEdidMap,

		[Parameter()]
		[AllowNull()]
		[System.Collections.IDictionary]$DisplayToInstanceMap,

		[Parameter()]
		[string]$AppliedLayoutsPath
	)

	$result = [PSCustomObject]@{ Repaired = $false; CorrectedCount = 0; MergedCount = 0; Error = $null }
	if (-not $DisplayToEdidMap -or -not $DisplayToInstanceMap) { return $result }

	# EDID code -> instance path -> the display number the monitor has now. Hashtable keys and -eq
	# compare without case on purpose: FancyZones writes the PnP instance in lower-case hex, the
	# identity map holds it upper-cased.
	$liveNumbers = @{}
	$unidentified = @{}
	foreach ($display in @($DisplayToEdidMap.Keys)) {
		$edid = [string]$DisplayToEdidMap[$display]
		if (-not $edid) { continue }
		if (-not $liveNumbers.ContainsKey($edid)) { $liveNumbers[$edid] = @{} }

		$instance = [string]$DisplayToInstanceMap[$display]
		if (-not $instance -or $liveNumbers[$edid].ContainsKey($instance) -or [string]$display -notmatch '(\d+)$') {
			$unidentified[$edid] = $true
			continue
		}
		$liveNumbers[$edid][$instance] = [int]$Matches[1]
	}
	foreach ($edid in @($unidentified.Keys)) { $liveNumbers.Remove($edid) }
	if ($liveNumbers.Count -eq 0) { return $result }

	if ([string]::IsNullOrWhiteSpace($AppliedLayoutsPath)) {
		$AppliedLayoutsPath = Join-Path $env:LOCALAPPDATA "Microsoft\PowerToys\FancyZones\applied-layouts.json"
	}
	if (-not (Test-Path -LiteralPath $AppliedLayoutsPath)) { return $result }

	try {
		$document = Get-Content -LiteralPath $AppliedLayoutsPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
	}
	catch {
		Write-LogDebug "  applied-layouts.json could not be parsed - leaving it untouched: $($_.Exception.Message)" -Style Warning
		$result.Error = "applied-layouts.json is not valid JSON: $($_.Exception.Message)"
		return $result
	}
	if (-not $document -or -not $document.'applied-layouts') { return $result }

	# First pass: which attached monitors have an entry of their own, and which models can be confused.
	$known = @{}
	$confusable = @{}
	$seen = @{}
	foreach ($edid in $liveNumbers.Keys) {
		if ($liveNumbers[$edid].Count -gt 1) { $confusable[$edid] = $true }
	}
	foreach ($entry in @($document.'applied-layouts')) {
		$edid = [string]$entry.device.monitor
		$instance = [string]$entry.device.'monitor-instance'
		if (-not $edid -or -not $instance -or -not $liveNumbers.ContainsKey($edid)) { continue }

		if (-not $liveNumbers[$edid].ContainsKey($instance)) {
			$confusable[$edid] = $true
			continue
		}
		$known["$edid|$($liveNumbers[$edid][$instance])"] = $true
		$monitorDesktop = "$edid|$instance|$(([string]$entry.device.'virtual-desktop').Trim('{', '}', ' '))"
		if ($seen.ContainsKey($monitorDesktop)) { $confusable[$edid] = $true }
		$seen[$monitorDesktop] = $true
	}

	# Second pass: correct in place, so every field but the two stays as FancyZones wrote it.
	$kept = [System.Collections.Generic.List[object]]::new()
	$keptIndexByMonitorDesktop = @{}
	$hadLiveNumber = @{}
	foreach ($entry in @($document.'applied-layouts')) {
		$device = $entry.device
		$edid = [string]$device.monitor
		$instance = [string]$device.'monitor-instance'
		if (-not $edid -or -not $instance -or -not $confusable.ContainsKey($edid)) {
			$kept.Add($entry)
			continue
		}

		$savedNumber = if ($null -ne $device.'monitor-number') { [int]$device.'monitor-number' } else { 0 }
		$savedSerial = [string]$device.'serial-number'

		if (-not $liveNumbers[$edid].ContainsKey($instance)) {
			# Detached. In the way only of an attached monitor that has entries of its own.
			if ($savedNumber -ne 0 -and $known.ContainsKey("$edid|$savedNumber")) {
				$device.'monitor-number' = 0
				$result.CorrectedCount++
			}
			$kept.Add($entry)
			continue
		}

		$number = $liveNumbers[$edid][$instance]
		if ($savedNumber -ne $number -or $savedSerial) {
			$device | Add-Member -NotePropertyName 'monitor-number' -NotePropertyValue $number -Force
			$device | Add-Member -NotePropertyName 'serial-number' -NotePropertyValue '' -Force
			$result.CorrectedCount++
		}

		$monitorDesktop = "$edid|$instance|$(([string]$device.'virtual-desktop').Trim('{', '}', ' '))"
		if (-not $keptIndexByMonitorDesktop.ContainsKey($monitorDesktop)) {
			$keptIndexByMonitorDesktop[$monitorDesktop] = $kept.Count
			$hadLiveNumber[$monitorDesktop] = ($savedNumber -eq $number)
			$kept.Add($entry)
			continue
		}

		$result.MergedCount++
		if ($savedNumber -eq $number -and -not $hadLiveNumber[$monitorDesktop]) {
			$kept[$keptIndexByMonitorDesktop[$monitorDesktop]] = $entry
			$hadLiveNumber[$monitorDesktop] = $true
		}
	}

	if ($result.CorrectedCount -eq 0 -and $result.MergedCount -eq 0) { return $result }

	$saved = Save-AppliedFancyZonesLayouts -Entries $kept.ToArray() -AppliedLayoutsPath $AppliedLayoutsPath
	$result.Repaired = [bool]$saved.Written
	$result.Error = $saved.Error
	return $result
}
