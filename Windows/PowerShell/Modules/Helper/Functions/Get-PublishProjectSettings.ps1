function Get-PublishProjectSettings {
	<#
	.SYNOPSIS
		Returns the merged Publish-Project settings for one project.

	.DESCRIPTION
		Pure helper of Publish-Project. Layers three sources, later wins, key by key:
		1. the built-in defaults (the same values Configuration.psd1 ships),
		2. PublishProject.Defaults,
		3. the project's entry in the ordered PublishProject.Projects list (looked up with
		   Get-OrderedEntry, so a plain hashtable is accepted too).

		The result is a hashtable holding every Defaults key plus:
		- UiBuildExplicit : $true when the project's own entry sets UiBuild. Publish-Project then
		                    runs that command as-is; otherwise it falls back to "--mode when the UI
		                    has an env file for the profile, else a menu of the build* scripts".
		- DefaultUiBuild  : the UiBuild of the defaults layers, before the project's entry; the
		                    fallback command when the project's own UiBuild has no template for a
		                    profile.
		- BasePath        : the optional dot path (for example "Projects.MyOrg.MyProject") of the
		                    project's node in the machine-specific paths, when its name there differs
		                    from its PublishProject name. $null when not set.
		- Configured      : $true when the project has an entry in PublishProject.Projects.

		Invalid enum values (ZipLayout, NameTransform) and a non-boolean Archive throw.

	.PARAMETER Project
		The project name, or $null / empty for the filesystem fallback (defaults only).

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		$settings = Get-PublishProjectSettings -Project "MyProject"
		$settings.PackageFolder   # "{Profile}-package" unless configured otherwise
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter(Position = 0)]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$Project,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$settings = @{
		OutputRoot    = "{Desktop}"
		PackageFolder = "{Profile}-package"
		Archive       = $true
		ApiName       = "{Profile}-api"
		UiName        = "{Profile}-ui"
		ZipLayout     = "Flat"
		ZipRoot       = "{Profile}-{Part}"
		NameTransform = "None"
		DateFormat    = "yyyy_MM_dd"
		UiInstall     = "npm ci"
		UiBuild       = "npm run build -- --mode {Profile}"
		UiOutput      = "dist"
		UiProfiles    = @("env\.env.*", ".env.*")
		UiExclude     = @("e2e", "docs")
		ApiKeep       = @("appsettings.json", "appsettings.{Environment}.json")
		ApiPrune      = @("appsettings*.json")
		ApiMarker     = "web.config"
		UiMarker      = "index.html"
		UiRequire     = @()
		BasePath      = $null
	}

	$section = Get-ConfigSetting -Path 'PublishProject' -Configuration $Configuration

	$defaults = $null
	$entry = $null
	if ($section -is [System.Collections.IDictionary]) {
		$defaults = $section['Defaults']
		if (-not [string]::IsNullOrWhiteSpace($Project)) {
			$entry = Get-OrderedEntry -Section $section['Projects'] -Name $Project
		}
	}

	if ($defaults -is [System.Collections.IDictionary]) {
		foreach ($key in $defaults.Keys) {
			$settings[[string]$key] = $defaults[$key]
		}
	}

	$settings.DefaultUiBuild = $settings.UiBuild
	$settings.UiBuildExplicit = $false
	$settings.Configured = $null -ne $entry

	if ($entry -is [System.Collections.IDictionary]) {
		foreach ($key in $entry.Keys) {
			$settings[[string]$key] = $entry[$key]
		}
		$settings.UiBuildExplicit = $entry.Contains('UiBuild') -and $null -ne $entry['UiBuild']
	}

	if (@("Flat", "Wrapped") -notcontains [string]$settings.ZipLayout) {
		throw "PublishProject: ZipLayout [$($settings.ZipLayout)] is not Flat or Wrapped."
	}

	if (@("None", "Kebab", "Lower") -notcontains [string]$settings.NameTransform) {
		throw "PublishProject: NameTransform [$($settings.NameTransform)] is not None, Kebab or Lower."
	}

	if ($settings.Archive -isnot [bool]) {
		throw "PublishProject: Archive must be `$true or `$false, not [$($settings.Archive)]."
	}

	# List keys may be written as a single string; normalize them to arrays.
	foreach ($listKey in "UiProfiles", "UiExclude", "ApiKeep", "ApiPrune", "UiRequire") {
		$settings[$listKey] = @($settings[$listKey] | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
	}

	return $settings
}
