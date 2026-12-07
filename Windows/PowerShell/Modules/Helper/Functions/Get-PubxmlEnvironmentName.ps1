function Get-PubxmlEnvironmentName {
	<#
	.SYNOPSIS
		Returns the EnvironmentName a .NET publish profile sets, or $null when it sets none.

	.DESCRIPTION
		Pure helper of Publish-Project. Reads <ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml
		and returns the text of its first <EnvironmentName> element. A publish profile's name and the
		environment it publishes for often differ (a profile "My Client Test" publishing for
		"my-client-test"), and the environment is what names the appsettings.<Environment>.json file
		the published app reads. Returns $null when the file is missing, cannot be parsed or sets no
		EnvironmentName.

	.PARAMETER ProjectFile
		The .csproj whose publish profile to read.

	.PARAMETER Profile
		The publish profile name (the .pubxml file name without extension).

	.EXAMPLE
		Get-PubxmlEnvironmentName -ProjectFile "C:\Dev\MyProject\src\Api\Api.csproj" -Profile "My Client Test"
		Returns "my-client-test" when that profile sets <EnvironmentName>my-client-test</EnvironmentName>.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$ProjectFile,

		[Parameter(Mandatory = $true)]
		[string]$Profile
	)

	$projectDir = Split-Path -Path $ProjectFile -Parent
	$pubxml = Join-Path -Path $projectDir -ChildPath "Properties\PublishProfiles\$Profile.pubxml"

	if (-not (Test-Path -LiteralPath $pubxml -PathType Leaf)) {
		return $null
	}

	try {
		[xml]$document = Get-Content -LiteralPath $pubxml -Raw -ErrorAction Stop
	}
	catch {
		return $null
	}

	$node = $document.SelectSingleNode("//*[local-name()='EnvironmentName']")
	if ($null -eq $node -or [string]::IsNullOrWhiteSpace($node.InnerText)) {
		return $null
	}

	return $node.InnerText.Trim()
}
