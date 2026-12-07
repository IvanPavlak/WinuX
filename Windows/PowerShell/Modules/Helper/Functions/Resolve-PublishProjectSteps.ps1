function Resolve-PublishProjectSteps {
	<#
	.SYNOPSIS
		Resolves which optional Publish-Project steps run.

	.DESCRIPTION
		The boolean steps resolve through Resolve-Steps exactly like RunProject.Steps: per step,
		-Skip beats -Include beats config (PublishProject.Steps.<Name> - a plain boolean, or a
		per-machine-type hashtable with a Default fallback) beats the built-in default.

		- InstallDependencies (on)  : run UiInstall once per run before the first UI build
		                              ("npm ci" becomes "npm install" when the UI has no lockfile)
		- PruneAppSettings    (on)  : delete the ApiPrune files that ApiKeep does not name
		- UiRequire           (on)  : fail a profile whose UiRequire files are missing, before
		                              anything builds
		- VerifyMarkers       (on)  : require ApiMarker / UiMarker
		- OpenFolder          (Ask) : "Ask" shows a Yes/No prompt after the run, $true opens the
		                              package folder, $false never does

		OpenFolder is tri-state, so it is resolved here rather than by Resolve-Steps: -Skip makes
		it $false, -Include makes it $true, otherwise the config value ("Ask", $true or $false,
		or a per-machine-type hashtable of those with a Default) and finally "Ask".

		Returns an ordered hashtable of step name -> value ($true/$false, or "Ask" for OpenFolder).

	.PARAMETER Skip
		Step names forced off for this invocation. Wins over -Include.

	.PARAMETER Include
		Step names forced on for this invocation, overriding config.

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		Resolve-PublishProjectSteps -Skip InstallDependencies
		Returns the step map with the npm install skipped.
	#>
	[CmdletBinding()]
	[OutputType([System.Collections.Specialized.OrderedDictionary])]
	param(
		[Parameter()]
		[string[]]$Skip,

		[Parameter()]
		[string[]]$Include,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$defaults = [ordered]@{
		InstallDependencies = $true
		PruneAppSettings    = $true
		UiRequire           = $true
		VerifyMarkers       = $true
	}

	$configSteps = Get-ConfigSetting -Path 'PublishProject.Steps' -Configuration $Configuration
	if ($configSteps -isnot [System.Collections.IDictionary]) { $configSteps = $null }

	$states = Resolve-Steps -Defaults $defaults -ConfigSteps $configSteps -Skip $Skip -Include $Include

	$openFolder = "Ask"
	if ($Skip -contains "OpenFolder") {
		if ($Include -contains "OpenFolder") {
			Write-LogWarning "Step [OpenFolder] is in both -Skip and -Include - skipping it!"
		}
		$openFolder = $false
	}
	elseif ($Include -contains "OpenFolder") {
		$openFolder = $true
	}
	elseif ($null -ne $configSteps -and $configSteps.ContainsKey("OpenFolder")) {
		$value = $configSteps["OpenFolder"]
		if ($value -is [System.Collections.IDictionary]) {
			if ($global:MachineType -and $null -ne $value[$global:MachineType]) {
				$value = $value[$global:MachineType]
			}
			else {
				$value = $value["Default"]
			}
		}

		if ($value -is [bool]) {
			$openFolder = $value
		}
		elseif ([string]$value -eq "Ask") {
			$openFolder = "Ask"
		}
	}

	$states["OpenFolder"] = $openFolder
	return $states
}
