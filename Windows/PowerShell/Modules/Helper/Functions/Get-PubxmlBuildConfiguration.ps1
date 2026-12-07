function Get-PubxmlBuildConfiguration {
	<#
	.SYNOPSIS
		Returns the build configuration a .NET publish profile names, or $null when it names none.

	.DESCRIPTION
		Pure helper of Publish-Project. Reads <ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml
		and returns the text of its first <LastUsedBuildConfiguration> element ("Release", "Debug"
		or a configuration of the project's own). Visual Studio builds a profile in that
		configuration; the dotnet CLI does not read the element and picks its own default, which
		is Debug for a project that targets a framework older than net8.0. Publish-Project
		therefore passes the configuration to dotnet publish itself. Returns $null when the file is
		missing, cannot be parsed or names no configuration (Publish-Project then builds Release).

	.PARAMETER ProjectFile
		The .csproj whose publish profile to read.

	.PARAMETER Profile
		The publish profile name (the .pubxml file name without extension).

	.EXAMPLE
		Get-PubxmlBuildConfiguration -ProjectFile "C:\Dev\MyProject\src\Api\Api.csproj" -Profile "my-client-test"
		Returns "Release" for a profile Visual Studio saved with the Release configuration.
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

	$node = $document.SelectSingleNode("//*[local-name()='LastUsedBuildConfiguration']")
	if ($null -eq $node -or [string]::IsNullOrWhiteSpace($node.InnerText)) {
		return $null
	}

	return $node.InnerText.Trim()
}
