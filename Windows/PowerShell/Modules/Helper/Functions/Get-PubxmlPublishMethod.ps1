function Get-PubxmlPublishMethod {
	<#
	.SYNOPSIS
		Returns the WebPublishMethod a .NET publish profile sets, or $null when it sets none.

	.DESCRIPTION
		Pure helper of Publish-Project. Reads <ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml
		and returns the text of its first <WebPublishMethod> element: "FileSystem" for a profile
		that publishes into a folder, "MSDeploy", "FTP", "ZipDeploy" and the like for one that
		sends the output to a server. Publish-Project packages FileSystem profiles only, so that
		building a package never deploys anything: dotnet publish runs a profile's own method, and
		an output folder does not stop a Web Deploy. Returns $null when the file is missing, cannot
		be parsed or sets no WebPublishMethod (dotnet publish then writes to a folder).

	.PARAMETER ProjectFile
		The .csproj whose publish profile to read.

	.PARAMETER Profile
		The publish profile name (the .pubxml file name without extension).

	.EXAMPLE
		Get-PubxmlPublishMethod -ProjectFile "C:\Dev\MyProject\src\Api\Api.csproj" -Profile "my-client-test"
		Returns "FileSystem" for a folder profile.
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

	$node = $document.SelectSingleNode("//*[local-name()='WebPublishMethod']")
	if ($null -eq $node -or [string]::IsNullOrWhiteSpace($node.InnerText)) {
		return $null
	}

	return $node.InnerText.Trim()
}
