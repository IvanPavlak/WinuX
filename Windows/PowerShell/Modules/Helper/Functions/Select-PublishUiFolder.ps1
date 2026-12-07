function Select-PublishUiFolder {
	<#
	.SYNOPSIS
		Finds the UI folder Publish-Project builds, with a menu when there are several.

	.DESCRIPTION
		Searches -Root with Find-NpmBuildCandidates for a package.json holding the script the
		UiBuild command runs (any build* script when the project sets no UiBuild of its own),
		skipping node_modules and the UiExclude folders. One candidate is taken; several give a
		menu (paths shown relative to -Root). Returns the folder, or $null when there is none or
		nothing was selected - the caller decides whether that is an error (a Ui run) or a
		warning (an All run packages the API only).

	.PARAMETER Root
		The folder to search: Projects.<Name>.Ui in config mode, else the git root of the
		current folder.

	.PARAMETER Settings
		The merged settings from Get-PublishProjectSettings (UiBuild, UiBuildExplicit, UiExclude).

	.EXAMPLE
		$uiFolder = Select-PublishUiFolder -Root (Find-GitRoot) -Settings $settings
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Root,

		[Parameter(Mandatory = $true)]
		[hashtable]$Settings
	)

	$pattern = "build*"
	if ($Settings.UiBuildExplicit) {
		$templates = if ($Settings.UiBuild -is [System.Collections.IDictionary]) { @($Settings.UiBuild.Values) } else { @($Settings.UiBuild) }
		$patterns = @($templates | ForEach-Object { Get-NpmScriptPattern -Command ([string]$_) } | Where-Object { $_ } | Select-Object -Unique)
		# A single script name narrows the search; several, or a custom command, keep build*.
		if ($patterns.Count -eq 1) { $pattern = $patterns[0] }
	}

	$candidates = @(Find-NpmBuildCandidates -Root $Root -ScriptPattern $pattern -Exclude $Settings.UiExclude)

	if ($candidates.Count -eq 0) {
		return $null
	}

	if ($candidates.Count -eq 1) {
		Write-LogSuccess "Found UI project => [$($candidates[0])]"
		return $candidates[0]
	}

	$rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
	$options = @($candidates | ForEach-Object {
			$relative = $_.Substring([Math]::Min($_.Length, $rootFull.Length)).TrimStart('\', '/')
			if ([string]::IsNullOrEmpty($relative)) { "." } else { $relative }
		})

	$selected = Resolve-Selection -OptionList $options -MenuTitle "[Available UI Projects]" -PromptMessage "Enter the number of the UI project to build"
	if (-not $selected) {
		return $null
	}

	$index = [Array]::IndexOf($options, [string]@($selected)[0])
	if ($index -lt 0) {
		return $null
	}

	return $candidates[$index]
}
