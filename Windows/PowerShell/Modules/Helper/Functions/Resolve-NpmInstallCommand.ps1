function Resolve-NpmInstallCommand {
	<#
	.SYNOPSIS
		Returns the dependency install command to run in a UI folder.

	.DESCRIPTION
		Pure helper of Publish-Project. Returns -Command (UiInstall, default "npm ci") unchanged,
		except that "npm ci" becomes "npm install" when the folder has no package-lock.json and
		no npm-shrinkwrap.json - npm ci refuses to run without a lockfile.

	.PARAMETER Command
		The UiInstall command.

	.PARAMETER UiPath
		The UI folder.

	.EXAMPLE
		Resolve-NpmInstallCommand -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"
		Returns "npm ci" when the folder has a package-lock.json, otherwise "npm install".
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyString()]
		[string]$Command,

		[Parameter(Mandatory = $true, Position = 1)]
		[string]$UiPath
	)

	if ($Command -notmatch '^\s*npm(?:\.cmd)?\s+ci(\s|$)') {
		return $Command
	}

	$hasLockfile = (Test-Path -LiteralPath (Join-Path -Path $UiPath -ChildPath "package-lock.json") -PathType Leaf) -or
	(Test-Path -LiteralPath (Join-Path -Path $UiPath -ChildPath "npm-shrinkwrap.json") -PathType Leaf)

	if ($hasLockfile) {
		return $Command
	}

	return [regex]::Replace($Command, '^(\s*npm(?:\.cmd)?\s+)ci(?=\s|$)', '${1}install')
}
