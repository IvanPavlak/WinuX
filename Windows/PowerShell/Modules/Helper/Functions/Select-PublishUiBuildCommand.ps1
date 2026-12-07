function Select-PublishUiBuildCommand {
	<#
	.SYNOPSIS
		Decides the UI build command template for one profile.

	.DESCRIPTION
		Helper of Publish-Project, in this order:
		1. The project's own UiBuild (UiBuildExplicit) with a template for the profile: that one.
		2. A UI with env files (-EnvProfiles not empty): the defaults' UiBuild ("npm run build --
		   --mode {Profile}") when the profile has an env file and the npm script that command
		   runs for this profile exists in package.json (a command that runs no npm script is
		   taken as it is); a profile without an env file gets a yellow warning and $null - an
		   All run then packages the API only. A UI with env files but without that script
		   takes rule 3.
		3. A script-per-environment UI (no env files): "npm run build:{Profile}" when that script
		   exists; else the only build* script; else a menu of the build* scripts.
		Returns the template (tokens unexpanded), or $null when the UI is not built for the
		profile.

	.PARAMETER Settings
		The merged settings from Get-PublishProjectSettings.

	.PARAMETER Profile
		The profile being built.

	.PARAMETER UiPath
		The UI folder.

	.PARAMETER EnvProfiles
		The UI's env profiles from Get-PublishUiProfiles.

	.EXAMPLE
		$template = Select-PublishUiBuildCommand -Settings $settings -Profile "my-client-test" -UiPath $uiFolder -EnvProfiles $envProfiles
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true)]
		[hashtable]$Settings,

		[Parameter(Mandatory = $true)]
		[string]$Profile,

		[Parameter(Mandatory = $true)]
		[string]$UiPath,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$EnvProfiles = @()
	)

	if ($Settings.UiBuildExplicit) {
		$template = Resolve-PublishUiBuild -UiBuild $Settings.UiBuild -Profile $Profile
		if ($template) {
			return $template
		}
	}

	$EnvProfiles = @($EnvProfiles | Where-Object { $_ })
	if ($EnvProfiles.Count -gt 0) {
		if ($EnvProfiles -notcontains $Profile) {
			Write-LogWarning "The UI has no env file for profile [$Profile] - packaging the API only!"
			return $null
		}

		$template = Resolve-PublishUiBuild -UiBuild $Settings.DefaultUiBuild -Profile $Profile
		if (-not $template) {
			Write-LogWarning "No UiBuild command is configured for profile [$Profile] - the UI is not built for it!"
			return $null
		}

		# The default command is only right for a UI that has the script it runs. A UI with env
		# files and one script per environment (build:<Profile>) takes the script rules below.
		$scriptPattern = Get-NpmScriptPattern -Command $template
		if (-not $scriptPattern) {
			return $template
		}
		$scriptName = $scriptPattern.Replace('*', $Profile)
		if (@(Get-NpmBuildScripts -Path $UiPath -Pattern ([WildcardPattern]::Escape($scriptName))).Count -gt 0) {
			return $template
		}
	}

	$scripts = @(Get-NpmBuildScripts -Path $UiPath -Pattern "build*")
	if ($scripts -contains "build:$Profile") {
		return "npm run build:{Profile}"
	}

	if ($scripts.Count -eq 0) {
		Write-LogWarning "The UI has no build script for profile [$Profile] - the UI is not built for it!"
		return $null
	}

	if ($scripts.Count -eq 1) {
		return "npm run $($scripts[0])"
	}

	$selected = Resolve-Selection -OptionList $scripts -MenuTitle "[UI Build Scripts for $Profile]" -PromptMessage "Enter the number of the build script to run for [$Profile]"
	if (-not $selected) {
		Write-LogWarning "No build script selected for profile [$Profile] - the UI is not built for it!"
		return $null
	}

	return "npm run $(@($selected)[0])"
}
