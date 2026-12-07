function Test-PublishOutput {
	<#
	.SYNOPSIS
		Checks a built part for its marker file.

	.DESCRIPTION
		Pure helper of Publish-Project. A part is valid when -Path exists and -Marker
		(web.config for the API, index.html for the UI) exists at the top of it.

		Returns a [PSCustomObject]: Passed, MarkerFound and Reason (a one-line explanation when
		Passed is $false).

	.PARAMETER Path
		The staging or build output folder.

	.PARAMETER Marker
		The file that must exist at the top of -Path. Empty skips the marker check.

	.EXAMPLE
		Test-PublishOutput -Path $staging -Marker "web.config"
		Fails when web.config is missing from the published output.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Path,

		[Parameter()]
		[AllowEmptyString()]
		[string]$Marker = ""
	)

	if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
		return [pscustomobject]@{ Passed = $false; MarkerFound = $false; Reason = "Output folder [$Path] does not exist." }
	}

	$markerFound = $true
	if (-not [string]::IsNullOrWhiteSpace($Marker)) {
		$markerFound = Test-Path -LiteralPath (Join-Path -Path $Path -ChildPath $Marker) -PathType Leaf
	}

	return [pscustomobject]@{
		Passed      = $markerFound
		MarkerFound = $markerFound
		Reason      = if ($markerFound) { "" } else { "marker [$Marker] is missing" }
	}
}
