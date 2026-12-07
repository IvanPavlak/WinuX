function Get-NpmBuildScripts {
	<#
	.SYNOPSIS
		Lists the scripts of a package.json that match a wildcard pattern.

	.DESCRIPTION
		Pure helper of Publish-Project. Reads the "scripts" object of a package.json and returns
		the script names matching -Pattern (default "build*"), sorted. Returns nothing when the
		file is missing, unreadable or has no scripts.

	.PARAMETER Path
		The package.json file, or the folder holding it.

	.PARAMETER Pattern
		Wildcard pattern for the script names. Defaults to "build*".

	.EXAMPLE
		Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI"
		Returns, for example, "build", "build:dev", "build:prod".

	.EXAMPLE
		Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI" -Pattern "build:*"
		Returns only the script-per-environment build scripts.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Path,

		[Parameter(Position = 1)]
		[string]$Pattern = "build*"
	)

	$file = $Path
	if (Test-Path -LiteralPath $Path -PathType Container) {
		$file = Join-Path -Path $Path -ChildPath "package.json"
	}

	if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
		return @()
	}

	try {
		$package = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
	}
	catch {
		return @()
	}

	if ($null -eq $package -or $null -eq $package.PSObject.Properties['scripts'] -or $null -eq $package.scripts) {
		return @()
	}

	return @($package.scripts.PSObject.Properties.Name | Where-Object { $_ -like $Pattern } | Sort-Object)
}
