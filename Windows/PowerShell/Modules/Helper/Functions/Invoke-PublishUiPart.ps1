function Invoke-PublishUiPart {
	<#
	.SYNOPSIS
		Builds and checks the UI part of one Publish-Project profile.

	.DESCRIPTION
		Helper of Publish-Project. Expands the UiBuild template ({Profile} is the real profile
		name and {Environment} is -Environment, each quoted when it holds a space; never
		NameTransform), runs it with Invoke-NpmBuildCommand in the UI folder, and checks the
		UiOutput folder:
		- it must exist and hold files written by this build (an old build output left in place
		  by a build that wrote elsewhere is refused as stale),
		- VerifyMarkers: Test-PublishOutput with UiMarker.

		Nothing is written to the package folder here. Returns a [PSCustomObject]: Success, Path
		(the checked output folder) and Message (why it failed).

	.PARAMETER UiPath
		The UI folder.

	.PARAMETER Profile
		The profile being built.

	.PARAMETER Command
		The UiBuild template for this profile (from Select-PublishUiBuildCommand).

	.PARAMETER Settings
		The merged settings from Get-PublishProjectSettings.

	.PARAMETER Steps
		The step map from Resolve-PublishProjectSteps.

	.PARAMETER Project
		The project name for {Project}.

	.PARAMETER Date
		The run's formatted date for {Date}.

	.PARAMETER Environment
		The value of {Environment}: the EnvironmentName the profile's .pubxml sets when the run
		has an API project. Defaults to the profile name.

	.EXAMPLE
		$ui = Invoke-PublishUiPart -UiPath $uiFolder -Profile "my-client-test" -Command "npm run build -- --mode {Profile}" -Settings $settings -Steps $steps
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$UiPath,

		[Parameter(Mandatory = $true)]
		[string]$Profile,

		[Parameter(Mandatory = $true)]
		[string]$Command,

		[Parameter(Mandatory = $true)]
		[hashtable]$Settings,

		[Parameter(Mandatory = $true)]
		[System.Collections.IDictionary]$Steps,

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

	if ([string]::IsNullOrWhiteSpace($Environment)) { $Environment = $Profile }

	$values = @{ Profile = $Profile; Environment = $Environment; Project = $Project; Part = "ui"; Date = $Date }
	$commandValues = $values.Clone()
	if ($Profile -match '\s') { $commandValues.Profile = "`"$Profile`"" }
	if ($Environment -match '\s') { $commandValues.Environment = "`"$Environment`"" }

	try {
		$commandLine = Expand-PublishName -Template $Command -Values $commandValues
		$marker = Expand-PublishName -Template ([string]$Settings.UiMarker) -Values $values
	}
	catch {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = $_.Exception.Message }
	}

	$outputPath = [string]$Settings.UiOutput
	if (-not [System.IO.Path]::IsPathRooted($outputPath)) {
		$outputPath = Join-Path -Path $UiPath -ChildPath $outputPath
	}

	# A little slack for filesystems that round write times.
	$startedAt = (Get-Date).ToUniversalTime().AddSeconds(-2)

	Write-LogStep "Building the UI for profile [$Profile] => $commandLine"
	$exitCode = Invoke-NpmBuildCommand -Command $commandLine -WorkingDirectory $UiPath
	if ($exitCode -ne 0) {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = "UI build exited with code $exitCode" }
	}

	if (-not (Test-Path -LiteralPath $outputPath -PathType Container)) {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = "UI output folder [$outputPath] does not exist" }
	}

	$fresh = Get-ChildItem -LiteralPath $outputPath -Recurse -File -Force -ErrorAction SilentlyContinue |
		Where-Object { $_.LastWriteTimeUtc -ge $startedAt } |
		Select-Object -First 1
	if (-not $fresh) {
		return [pscustomobject]@{ Success = $false; Path = $null; Message = "UI output folder [$outputPath] holds no file from this build (stale output)" }
	}

	if ($Steps.VerifyMarkers) {
		$check = Test-PublishOutput -Path $outputPath -Marker $marker
		if (-not $check.Passed) {
			return [pscustomobject]@{ Success = $false; Path = $null; Message = "UI check failed: $($check.Reason)" }
		}
	}

	return [pscustomobject]@{ Success = $true; Path = $outputPath; Message = "" }
}
