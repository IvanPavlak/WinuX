function Resolve-PublishPackageLayout {
	<#
	.SYNOPSIS
		Expands the package folder and part output names of one Publish-Project profile.

	.DESCRIPTION
		Pure helper of Publish-Project. Expands OutputRoot, PackageFolder, ApiName, UiName and
		ZipRoot with Expand-PublishName (NameTransform applies to {Profile}) and returns where each
		part goes. Each part target is a [PSCustomObject] with:
		- Kind    : Zip    - Archive = $true and a name: <PackageFolder>\<Name>.zip
		            Folder - Archive = $false and a name: <PackageFolder>\<Name>
		            Root   - an empty name: the part's files go straight into the package folder
		- Path    : the zip file or folder (the package folder itself for Root)
		- Leaf    : the file or folder name inside the package folder ($null for Root)
		- ZipRoot : the top-level folder name used by ZipLayout = Wrapped

		{Version} is the version of the part being named (-ApiVersion in ApiName, -UiVersion in
		UiName, and the matching one in ZipRoot); in OutputRoot and PackageFolder it is
		-ApiVersion, or -UiVersion when there is no API version, and using it there with no
		version known throws. A part whose name uses {Version} while its own version is not
		known gets the Kind "Unknown" (Path and Leaf $null): it cannot be written, and a
		part-only run does not know which file in the package folder is that part's.

		Throws when PackageFolder is empty, rooted or climbs out of OutputRoot (Publish-Project
		empties the package folder on an All run, so it must never be OutputRoot itself), when an
		All run has both names empty, or when both parts would write the same output.

	.PARAMETER Settings
		The merged settings from Get-PublishProjectSettings.

	.PARAMETER Profile
		The profile name as published (before NameTransform).

	.PARAMETER Project
		The project name for {Project}.

	.PARAMETER Date
		The run's formatted date for {Date}.

	.PARAMETER Part
		All, Api or Ui.

	.PARAMETER PathTokens
		Path tokens from Get-PublishPathTokens.

	.PARAMETER ApiVersion
		The API project's version for {Version} (Get-PublishPartVersion), or empty.

	.PARAMETER UiVersion
		The UI package's version for {Version} (Get-PublishPartVersion), or empty.

	.PARAMETER Environment
		The value of {Environment} in the names: what the profile publishes for
		(Get-PubxmlEnvironmentName). Empty: the profile name.

	.EXAMPLE
		$layout = Resolve-PublishPackageLayout -Settings $settings -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens)
		$layout.Api.Path   # ...\Desktop\my-client-test-package\my-client-test-api.zip
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[hashtable]$Settings,

		[Parameter(Mandatory = $true)]
		[string]$Profile,

		[Parameter()]
		[AllowEmptyString()]
		[string]$Project = "",

		[Parameter()]
		[AllowEmptyString()]
		[string]$Date = "",

		[Parameter(Mandatory = $true)]
		[ValidateSet("All", "Api", "Ui")]
		[string]$Part,

		[Parameter()]
		[hashtable]$PathTokens = @{},

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$Environment = "",

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$ApiVersion = "",

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$UiVersion = ""
	)

	# A part is only ever named with its own version: borrowing the other part's would point
	# a part-only run at a file that is not the one the other part wrote.
	$versions = @{
		Api = if ([string]::IsNullOrWhiteSpace($ApiVersion)) { $null } else { $ApiVersion }
		Ui  = if ([string]::IsNullOrWhiteSpace($UiVersion)) { $null } else { $UiVersion }
	}
	$versionToken = '(?i)\{version\}'

	$transform = [string]$Settings.NameTransform
	$values = @{}
	foreach ($key in $PathTokens.Keys) { $values[$key] = $PathTokens[$key] }
	$values.Profile = $Profile
	# {Environment}: what the profile publishes for, which can differ from its name ("My Client
	# Test" for "my-client-test"); the profile name when the caller knows none.
	$values.Environment = if ([string]::IsNullOrWhiteSpace($Environment)) { $Profile } else { $Environment }
	$values.Project = $Project
	$values.Date = $Date
	$values.Version = if ($versions.Api) { $versions.Api } else { $versions.Ui }

	if ($null -eq $values.Version -and "$($Settings.OutputRoot)$($Settings.PackageFolder)" -match $versionToken) {
		throw "PublishProject: OutputRoot or PackageFolder uses {Version}, but no version is known - the API project file needs a <Version>, or the UI's package.json a version."
	}

	$outputRoot = Expand-PublishName -Template ([string]$Settings.OutputRoot) -Values $values -NameTransform $transform
	if ([string]::IsNullOrWhiteSpace($outputRoot)) {
		throw "PublishProject: OutputRoot is empty."
	}

	$packageName = Expand-PublishName -Template ([string]$Settings.PackageFolder) -Values $values -NameTransform $transform
	if ([string]::IsNullOrWhiteSpace($packageName)) {
		throw "PublishProject: PackageFolder is empty - it must name a folder inside OutputRoot."
	}
	if ([System.IO.Path]::IsPathRooted($packageName) -or ($packageName -split '[\\/]') -contains '..') {
		throw "PublishProject: PackageFolder [$packageName] must be a folder name inside OutputRoot."
	}

	# Trailing separators are trimmed so ".\" or "sub\.." can never resolve to OutputRoot itself
	# (an All run empties the package folder).
	$packageFolder = [System.IO.Path]::GetFullPath((Join-Path -Path $outputRoot -ChildPath $packageName)).TrimEnd('\', '/')
	$outputRootFull = [System.IO.Path]::GetFullPath($outputRoot).TrimEnd('\', '/')
	if ($packageFolder.Length -le $outputRootFull.Length -or -not $packageFolder.StartsWith($outputRootFull + [System.IO.Path]::DirectorySeparatorChar, [System.StringComparison]::OrdinalIgnoreCase)) {
		throw "PublishProject: PackageFolder [$packageName] does not resolve inside OutputRoot [$outputRoot]."
	}

	$targets = @{}
	foreach ($partName in "Api", "Ui") {
		$values.Part = $partName.ToLowerInvariant()
		$values.Version = $versions[$partName]

		$templates = [string]$Settings["${partName}Name"]
		if ([string]$Settings.ZipLayout -eq "Wrapped") { $templates += [string]$Settings.ZipRoot }
		if ($null -eq $values.Version -and $templates -match $versionToken) {
			$targets[$partName] = [pscustomobject]@{ Kind = "Unknown"; Path = $null; Leaf = $null; ZipRoot = $null }
			continue
		}

		if ($null -eq $values.Version) { $values.Version = "" }
		$name = Expand-PublishName -Template ([string]$Settings["${partName}Name"]) -Values $values -NameTransform $transform
		$zipRoot = Expand-PublishName -Template ([string]$Settings.ZipRoot) -Values $values -NameTransform $transform

		# One name, so a part is only ever written (and replaced) inside the package folder.
		if ($name -match '[\\/:]' -or $name.Trim() -in @(".", "..")) {
			throw "PublishProject: ${partName}Name [$name] must be one file or folder name inside the package folder, not a path."
		}

		if ([string]::IsNullOrWhiteSpace($name)) {
			$targets[$partName] = [pscustomobject]@{ Kind = "Root"; Path = $packageFolder; Leaf = $null; ZipRoot = $zipRoot }
		}
		elseif ($Settings.Archive) {
			$leaf = "$name.zip"
			$targets[$partName] = [pscustomobject]@{ Kind = "Zip"; Path = (Join-Path -Path $packageFolder -ChildPath $leaf); Leaf = $leaf; ZipRoot = $zipRoot }
		}
		else {
			$targets[$partName] = [pscustomobject]@{ Kind = "Folder"; Path = (Join-Path -Path $packageFolder -ChildPath $name); Leaf = $name; ZipRoot = $zipRoot }
		}
	}

	if ($Part -eq "All" -and $targets.Api.Kind -ne "Unknown" -and $targets.Ui.Kind -ne "Unknown") {
		if ($targets.Api.Kind -eq "Root" -and $targets.Ui.Kind -eq "Root") {
			throw "PublishProject: ApiName and UiName are both empty - an All run would write both parts into the same folder."
		}
		if ($targets.Api.Kind -ne "Root" -and $targets.Api.Path -eq $targets.Ui.Path) {
			throw "PublishProject: ApiName and UiName both resolve to [$($targets.Api.Leaf)] - an All run would overwrite one part with the other."
		}
	}

	return [pscustomobject]@{
		OutputRoot    = $outputRoot
		PackageFolder = $packageFolder
		Api           = $targets.Api
		Ui            = $targets.Ui
	}
}
