function Clear-PublishPackageFolder {
	<#
	.SYNOPSIS
		Empties a Publish-Project package folder, keeping the named items.

	.DESCRIPTION
		Helper of Publish-Project's re-run rules. Deletes every file and folder directly inside
		-Path except the ones named in -Keep. Nothing outside -Path is touched, and a missing
		folder is no error. Publish-Project calls it with an empty -Keep on an All run (the
		package is rebuilt whole), and on an Api or Ui run whose part writes straight into the
		package folder (an empty ApiName / UiName), keeping the other part's zip or folder.

		Returns the names of the deleted items.

	.PARAMETER Path
		The package folder.

	.PARAMETER Keep
		Names of the items inside -Path that stay.

	.EXAMPLE
		Clear-PublishPackageFolder -Path "C:\Users\You\Desktop\my-client-test-package"
		Empties the package folder before an All run writes both parts.

	.EXAMPLE
		Clear-PublishPackageFolder -Path $packageFolder -Keep "my-client-test-ui.zip"
		Clears the previous API files but keeps the UI zip.
	#>
	[CmdletBinding(SupportsShouldProcess = $true)]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Path,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Keep = @()
	)

	if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
		return @()
	}

	# Last line of defence: a folder holding a git repository is somebody's work, not a package.
	if (Test-Path -LiteralPath (Join-Path -Path $Path -ChildPath ".git")) {
		throw "Refusing to empty [$Path]: it holds a git repository, so it is not a package folder."
	}

	$removed = [System.Collections.Generic.List[string]]::new()
	foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) {
		if ($Keep -contains $item.Name) { continue }
		if ($PSCmdlet.ShouldProcess($item.FullName, "Remove")) {
			Remove-Item -LiteralPath $item.FullName -Recurse -Force
			$removed.Add($item.Name)
		}
	}

	return @($removed)
}
