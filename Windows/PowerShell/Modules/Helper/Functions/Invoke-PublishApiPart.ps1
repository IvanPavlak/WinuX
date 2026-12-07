function Invoke-PublishApiPart {
	<#
	.SYNOPSIS
		Publishes, prunes and checks the API part of one Publish-Project profile in a staging folder.

	.DESCRIPTION
		Helper of Publish-Project. A profile whose .pubxml sets a WebPublishMethod other than
		FileSystem (Get-PubxmlPublishMethod) is refused before anything runs, so that building a
		package never sends anything to a server. Otherwise runs Invoke-DotnetPublishCommand
		into -StagingPath (under %TEMP%; the profile's PublishUrl is ignored) in the
		configuration the profile names (Get-PubxmlBuildConfiguration, else Release), then, by
		step:
		- PruneAppSettings : Remove-PrunedAppSettings with ApiKeep / ApiPrune
		- VerifyMarkers    : Test-PublishOutput with ApiMarker
		ApiKeep and ApiMarker expand {Profile} with the real profile name (never
		NameTransform) and {Environment} with the EnvironmentName the profile's .pubxml sets
		(Get-PubxmlEnvironmentName; the profile name when it sets none), so
		"appsettings.{Environment}.json" names the file the published app reads.

		Nothing is written to the package folder here. Returns a [PSCustomObject]: Success, Path
		(the checked staging folder) and Message (why it failed).

	.PARAMETER ApiProject
		The project record from Select-PublishApiProject (Name, ProjectFile).

	.PARAMETER Profile
		The publish profile.

	.PARAMETER Settings
		The merged settings from Get-PublishProjectSettings.

	.PARAMETER Steps
		The step map from Resolve-PublishProjectSteps.

	.PARAMETER StagingPath
		The empty staging folder to publish into.

	.PARAMETER Project
		The project name for {Project}.

	.PARAMETER Date
		The run's formatted date for {Date}.

	.PARAMETER Environment
		The value of {Environment}, when the caller already resolved it. Empty reads the
		profile's .pubxml here.

	.EXAMPLE
		$api = Invoke-PublishApiPart -ApiProject $apiProject -Profile "my-client-test" -Settings $settings -Steps $steps -StagingPath $staging
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[pscustomobject]$ApiProject,

		[Parameter(Mandatory = $true)]
		[string]$Profile,

		[Parameter(Mandatory = $true)]
		[hashtable]$Settings,

		[Parameter(Mandatory = $true)]
		[System.Collections.IDictionary]$Steps,

		[Parameter(Mandatory = $true)]
		[string]$StagingPath,

		[Parameter()]
		[AllowEmptyString()]
		[string]$Project = "",

		[Parameter()]
		[AllowEmptyString()]
		[string]$Date = "",

		[Parameter()]
		[AllowEmptyString()]
		[string]$Environment = ""
	)

	if ([string]::IsNullOrWhiteSpace($Environment)) {
		$Environment = Get-PubxmlEnvironmentName -ProjectFile $ApiProject.ProjectFile -Profile $Profile
	}
	if ([string]::IsNullOrWhiteSpace($Environment)) {
		$Environment = $Profile
	}

	$values = @{ Profile = $Profile; Environment = $Environment; Project = $Project; Part = "api"; Date = $Date }

	try {
		$keep = @($Settings.ApiKeep | ForEach-Object { Expand-PublishName -Template ([string]$_) -Values $values })
		$marker = Expand-PublishName -Template ([string]$Settings.ApiMarker) -Values $values
	}
	catch {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = $_.Exception.Message }
	}

	# A package is built, never deployed: dotnet publish runs the profile's own publish method,
	# and an output folder does not stop a Web Deploy or an FTP upload.
	$method = Get-PubxmlPublishMethod -ProjectFile $ApiProject.ProjectFile -Profile $Profile
	if ($method -and $method -ne "FileSystem") {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = "publish profile [$Profile] uses the publish method [$method] - only FileSystem profiles are packaged, so that nothing is ever sent to a server" }
	}

	New-Item -ItemType Directory -Path $StagingPath -Force | Out-Null

	Write-LogStep "Publishing [$($ApiProject.Name)] with profile [$Profile]..."
	# The dotnet CLI does not read the profile's build configuration; without -c a project that
	# targets a framework older than net8.0 is published as a Debug build.
	$configuration = Get-PubxmlBuildConfiguration -ProjectFile $ApiProject.ProjectFile -Profile $Profile
	if ([string]::IsNullOrWhiteSpace($configuration)) {
		$configuration = "Release"
	}

	$exitCode = Invoke-DotnetPublishCommand -ProjectFile $ApiProject.ProjectFile -Profile $Profile -OutputPath $StagingPath -Configuration $configuration
	if ($exitCode -ne 0) {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = "dotnet publish exited with code $exitCode" }
	}

	if ($Steps.PruneAppSettings) {
		$removed = @(Remove-PrunedAppSettings -Path $StagingPath -Keep $keep -Prune $Settings.ApiPrune)
		if ($removed.Count -gt 0) {
			Write-LogStep "Pruned $($removed.Count) settings file(s) =>" -BlankLineAfter
			Write-LogList $removed
		}
	}

	if ($Steps.VerifyMarkers) {
		$check = Test-PublishOutput -Path $StagingPath -Marker $marker
		if (-not $check.Passed) {
			return [pscustomobject]@{ Success = $false; Path = $null; Message = "API check failed: $($check.Reason)" }
		}
	}

	return [pscustomobject]@{ Success = $true; Path = $StagingPath; Message = "" }
}
