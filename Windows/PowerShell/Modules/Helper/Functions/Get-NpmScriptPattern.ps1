function Get-NpmScriptPattern {
	<#
	.SYNOPSIS
		Returns the package.json script a UiBuild command template runs, as a wildcard pattern.

	.DESCRIPTION
		Pure helper of Publish-Project's npm discovery. Reads the script name out of an
		"npm run <script>" (or "npm run-script <script>") template and turns its {Token}
		placeholders into "*", so "npm run build:{Profile}" gives "build:*" and
		"npm run build -- --mode {Profile}" gives "build". Returns $null when the template is not
		an npm run command (a custom command cannot name a script to look for).

	.PARAMETER Command
		The UiBuild command template.

	.EXAMPLE
		Get-NpmScriptPattern -Command "npm run build:{Profile}"
		Returns "build:*".
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyString()]
		[string]$Command
	)

	$match = [regex]::Match($Command, '^\s*npm(?:\.cmd)?\s+(?:run|run-script)\s+("?)([^\s"]+)\1')
	if (-not $match.Success) {
		return $null
	}

	return [regex]::Replace($match.Groups[2].Value, '\{[^{}]+\}', '*')
}
