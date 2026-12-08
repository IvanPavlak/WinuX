function Get-ExternalToolSettings {
	<#
	.SYNOPSIS
		Returns the ExternalTools section of the configuration: the mode and the tool catalog.

	.DESCRIPTION
		Reads `ExternalTools` and returns a hashtable with exactly two keys:

		- Mode: "Ask" (a missing tool is offered for install) or "Never" (a missing tool is
		  only reported). Compared case-insensitively and returned in that spelling. "Ask"
		  when the key or the whole section is absent.
		- Tools: the catalog, a hashtable of tool name to its entry (a package id per package
		  manager and an optional Hint). Empty when the key or the section is absent. An
		  entry that is not a hashtable is left out.

		Any other Mode throws and names the key.

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		(Get-ExternalToolSettings).Mode
		"Ask" unless configured otherwise.
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$settings = @{
		Mode  = "Ask"
		Tools = @{}
	}

	$section = Get-ConfigSetting -Path 'ExternalTools' -Configuration $Configuration

	if ($section -is [System.Collections.IDictionary]) {
		if ($null -ne $section['Mode']) {
			$mode = @("Ask", "Never") | Where-Object { $_ -ieq ([string]$section['Mode']).Trim() } | Select-Object -First 1

			if (-not $mode) {
				throw "ExternalTools: Mode must be `"Ask`" or `"Never`", not [$($section['Mode'])]."
			}

			$settings.Mode = $mode
		}

		if ($section['Tools'] -is [System.Collections.IDictionary]) {
			foreach ($name in @($section['Tools'].Keys)) {
				if ($section['Tools'][$name] -is [System.Collections.IDictionary]) {
					$settings.Tools[[string]$name] = $section['Tools'][$name]
				}
			}
		}
	}

	return $settings
}
