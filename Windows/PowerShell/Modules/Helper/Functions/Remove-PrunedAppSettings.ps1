function Remove-PrunedAppSettings {
	<#
	.SYNOPSIS
		Deletes the settings files a published API must not ship.

	.DESCRIPTION
		Pure helper of Publish-Project, run on its staging folder only. Deletes every file at the
		top level of -Path that matches one of the -Prune globs (default "appsettings*.json") and
		none of the -Keep names (default "appsettings.json" and "appsettings.<Profile>.json",
		already expanded by the caller). Matching is case-insensitive. Subfolders are not
		touched.

		Returns the names of the deleted files.

	.PARAMETER Path
		The publish staging folder.

	.PARAMETER Keep
		File names (or globs) that stay.

	.PARAMETER Prune
		Globs of the files that go unless kept.

	.EXAMPLE
		Remove-PrunedAppSettings -Path $staging -Keep "appsettings.json", "appsettings.my-client-test.json" -Prune "appsettings*.json"
		Deletes appsettings.Development.json and every other profile's settings from the staging folder.
	#>
	[CmdletBinding(SupportsShouldProcess = $true)]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Path,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Keep = @(),

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Prune = @("appsettings*.json")
	)

	if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
		return @()
	}

	$removed = [System.Collections.Generic.List[string]]::new()
	foreach ($file in @(Get-ChildItem -LiteralPath $Path -File -Force -ErrorAction SilentlyContinue)) {
		$pruned = @($Prune | Where-Object { $file.Name -like $_ }).Count -gt 0
		if (-not $pruned) { continue }

		$kept = @($Keep | Where-Object { $file.Name -like $_ }).Count -gt 0
		if ($kept) { continue }

		if ($PSCmdlet.ShouldProcess($file.FullName, "Remove")) {
			Remove-Item -LiteralPath $file.FullName -Force
			$removed.Add($file.Name)
		}
	}

	return @($removed)
}
