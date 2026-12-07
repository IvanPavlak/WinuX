function Save-PublishPackage {
	<#
	.SYNOPSIS
		Writes the checked parts of one profile into its package folder, following the re-run rules.

	.DESCRIPTION
		Helper of Publish-Project, called once per profile after every part it built passed its
		checks. Re-run rules:
		- Part All : the package folder is emptied, then every built part is written.
		- Part Api / Ui : only that part's own output is replaced; the other part's zip or folder
		  stays and its last write time is printed, so a stale pair shows. A part that writes
		  straight into the package folder (an empty ApiName / UiName) first clears the folder
		  except the other part's output. When the other part's name is not known (Kind
		  "Unknown": it uses {Version} and that part's version could not be read), the folder
		  is not cleared and a warning says so.

		Nothing is deleted outside the package folder.

	.PARAMETER Layout
		The package layout from Resolve-PublishPackageLayout.

	.PARAMETER Part
		All, Api or Ui.

	.PARAMETER ApiSource
		The checked API staging folder, or $null when the API was not built.

	.PARAMETER UiSource
		The checked UI build output folder, or $null when the UI was not built.

	.PARAMETER ZipLayout
		Flat (default) or Wrapped.

	.EXAMPLE
		Save-PublishPackage -Layout $layout -Part All -ApiSource $staging -UiSource $dist
		Rebuilds the package folder with both zips.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $true)]
		[pscustomobject]$Layout,

		[Parameter(Mandatory = $true)]
		[ValidateSet("All", "Api", "Ui")]
		[string]$Part,

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$ApiSource,

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$UiSource,

		[Parameter()]
		[ValidateSet("Flat", "Wrapped")]
		[string]$ZipLayout = "Flat"
	)

	if (-not (Test-Path -LiteralPath $Layout.PackageFolder -PathType Container)) {
		New-Item -ItemType Directory -Path $Layout.PackageFolder -Force | Out-Null
	}

	if ($Part -eq "All") {
		$null = Clear-PublishPackageFolder -Path $Layout.PackageFolder
	}
	else {
		$own = if ($Part -eq "Api") { $Layout.Api } else { $Layout.Ui }
		$other = if ($Part -eq "Api") { $Layout.Ui } else { $Layout.Api }
		if ($own.Kind -eq "Root" -and $other.Kind -eq "Unknown") {
			# The other part's name needs a version nobody could read, so its file cannot be
			# told apart from stale ones: nothing is removed.
			Write-LogWarning "The package folder was not emptied - the other part's name uses {Version} and its version is not known!"
		}
		elseif ($own.Kind -eq "Root") {
			$keep = if ($other.Kind -ne "Root" -and $other.Leaf) { @($other.Leaf) } else { @() }
			$null = Clear-PublishPackageFolder -Path $Layout.PackageFolder -Keep $keep
		}
	}

	if (-not [string]::IsNullOrWhiteSpace($ApiSource)) {
		$written = Write-PublishPartOutput -SourcePath $ApiSource -Target $Layout.Api -ZipLayout $ZipLayout
		Write-LogSuccess "API written to [$written]"
	}

	if (-not [string]::IsNullOrWhiteSpace($UiSource)) {
		$written = Write-PublishPartOutput -SourcePath $UiSource -Target $Layout.Ui -ZipLayout $ZipLayout
		Write-LogSuccess "UI written to [$written]"
	}

	if ($Part -ne "All") {
		$other = if ($Part -eq "Api") { $Layout.Ui } else { $Layout.Api }
		$otherName = if ($Part -eq "Api") { "UI" } else { "API" }
		if ($other.Kind -in @("Zip", "Folder") -and (Test-Path -LiteralPath $other.Path)) {
			$builtAt = (Get-Item -LiteralPath $other.Path).LastWriteTime
			Write-LogStep "Kept the existing $otherName output [$($other.Leaf)], built $($builtAt.ToString('yyyy-MM-dd HH:mm'))"
		}
	}
}
