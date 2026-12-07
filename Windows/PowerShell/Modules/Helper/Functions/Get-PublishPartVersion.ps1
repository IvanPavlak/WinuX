function Get-PublishPartVersion {
	<#
	.SYNOPSIS
		Reads the version of a .NET project file or an npm package.json.

	.DESCRIPTION
		Pure helper of Publish-Project, the source of the {Version} token:
		- a project file (.csproj and the like): the first non-empty <Version> of a PropertyGroup,
		- a package.json: its "version" property.

		Returns the trimmed version string, or $null when the file does not exist, cannot be
		read, or names no version (a version set elsewhere, such as Directory.Build.props, is
		not followed). Never throws.

	.PARAMETER Path
		The project file or the package.json.

	.EXAMPLE
		Get-PublishPartVersion -Path "C:\Repos\MyProject\api\src\Api\Api.csproj"
		Returns "1.4.0" for a project that sets <Version>1.4.0</Version>.

	.EXAMPLE
		Get-PublishPartVersion -Path "C:\Repos\MyProject\ui\package.json"
		Returns the "version" of the package.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$Path
	)

	if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
		return $null
	}

	try {
		$raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop

		if ([System.IO.Path]::GetFileName($Path) -eq "package.json") {
			$version = [string]($raw | ConvertFrom-Json -ErrorAction Stop).version
		}
		else {
			$version = $null
			foreach ($node in ([xml]$raw).SelectNodes("//*[local-name()='PropertyGroup']/*[local-name()='Version']")) {
				if (-not [string]::IsNullOrWhiteSpace($node.InnerText)) {
					$version = $node.InnerText
					break
				}
			}
		}
	}
	catch {
		return $null
	}

	if ([string]::IsNullOrWhiteSpace($version)) {
		return $null
	}

	return $version.Trim()
}
