function Test-NpmDependenciesCurrent {
	<#
	.SYNOPSIS
		Tells whether a UI folder's node_modules was installed after its package.json and lockfile last changed.

	.DESCRIPTION
		Pure helper of Publish-Project. npm writes node_modules\.package-lock.json at the end of
		every install, so the dependencies match the manifest when that file exists and is no older
		than package.json, package-lock.json and npm-shrinkwrap.json (those that exist). Returns
		$false when node_modules\.package-lock.json is missing.

	.PARAMETER UiPath
		The UI folder.

	.EXAMPLE
		Test-NpmDependenciesCurrent -UiPath "C:\Repos\MyProject-UI"
		Returns $true when node_modules was installed after the last change to package.json or the lockfile.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$UiPath
	)

	$installed = Join-Path -Path $UiPath -ChildPath "node_modules\.package-lock.json"
	if (-not (Test-Path -LiteralPath $installed -PathType Leaf)) {
		return $false
	}
	$installedAt = (Get-Item -LiteralPath $installed).LastWriteTimeUtc

	foreach ($name in "package.json", "package-lock.json", "npm-shrinkwrap.json") {
		$manifest = Join-Path -Path $UiPath -ChildPath $name
		if ((Test-Path -LiteralPath $manifest -PathType Leaf) -and (Get-Item -LiteralPath $manifest).LastWriteTimeUtc -gt $installedAt) {
			return $false
		}
	}

	return $true
}
