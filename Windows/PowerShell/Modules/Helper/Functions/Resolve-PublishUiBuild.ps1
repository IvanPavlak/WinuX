function Resolve-PublishUiBuild {
	<#
	.SYNOPSIS
		Picks the UiBuild command template for one profile.

	.DESCRIPTION
		Pure helper of Publish-Project. UiBuild is either one template for every profile
		("npm run build -- --mode {Profile}") or a per-profile table whose Default covers the
		profiles it does not name:

			UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }

		Returns the template for -Profile (profile keys match case-insensitively), or $null when
		the table neither names the profile nor has a Default.

	.PARAMETER UiBuild
		The UiBuild setting: a string or a hashtable.

	.PARAMETER Profile
		The profile being built.

	.EXAMPLE
		Resolve-PublishUiBuild -UiBuild @{ Default = "npm run build"; "my-client-prod" = "npm run build:prod" } -Profile "my-client-prod"
		Returns "npm run build:prod".
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Position = 0)]
		[AllowNull()]
		[object]$UiBuild,

		[Parameter(Mandatory = $true, Position = 1)]
		[string]$Profile
	)

	if ($null -eq $UiBuild) {
		return $null
	}

	if ($UiBuild -is [System.Collections.IDictionary]) {
		foreach ($key in $UiBuild.Keys) {
			if ([string]$key -eq $Profile -and -not [string]::IsNullOrWhiteSpace([string]$UiBuild[$key])) {
				return [string]$UiBuild[$key]
			}
		}
		foreach ($key in $UiBuild.Keys) {
			if ([string]$key -eq "Default" -and -not [string]::IsNullOrWhiteSpace([string]$UiBuild[$key])) {
				return [string]$UiBuild[$key]
			}
		}
		return $null
	}

	$template = [string]$UiBuild
	if ([string]::IsNullOrWhiteSpace($template)) {
		return $null
	}

	return $template
}
