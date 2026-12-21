function Install-PublishUiDependencies {
	<#
	.SYNOPSIS
		Installs a UI folder's dependencies for Publish-Project and returns the exit code.

	.DESCRIPTION
		Helper of Publish-Project. Resolves -Command (UiInstall) with Resolve-NpmInstallCommand,
		then:
		- a bare npm install command (npm ci or npm install with options only, no package names)
		  is skipped, returning 0, when Test-NpmDependenciesCurrent finds node_modules installed
		  after the last change to package.json and the lockfile. A skip does not prove an exact
		  match: packages added to node_modules by hand since that install stay;
		- otherwise the command runs through Invoke-NpmInstallCommand;
		- an npm ci that fails with a system error (npm exits with the error's errno, -4048 for
		  EPERM) while node_modules exists is run once more as npm install --no-save, which keeps
		  the installed packages instead of deleting node_modules first (npm ci fails when a file
		  under it is held open, for example a native module loaded by an editor or a dev server)
		  and leaves package.json and the lockfile untouched. npm's own refusals exit with 1 and
		  are not retried, so a lockfile out of sync with package.json still stops the run.
		Returns 0 on success, otherwise the exit code of the last command run.

	.PARAMETER Command
		The UiInstall command.

	.PARAMETER UiPath
		The UI folder.

	.EXAMPLE
		$exitCode = Install-PublishUiDependencies -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$Command,

		[Parameter(Mandatory = $true)]
		[string]$UiPath
	)

	$resolved = Resolve-NpmInstallCommand -Command $Command -UiPath $UiPath

	if ($resolved -match '^\s*npm(?:\.cmd)?\s+(?:ci|install|i)(?:\s+-\S*)*\s*$' -and (Test-NpmDependenciesCurrent -UiPath $UiPath)) {
		Write-LogStep "UI dependencies are current (node_modules is newer than package.json and the lockfile) - install skipped"
		return 0
	}

	Write-LogStep "Installing UI dependencies => $resolved"
	$exitCode = [int](Invoke-NpmInstallCommand -Command $resolved -WorkingDirectory $UiPath)
	if ($exitCode -eq 0) {
		return 0
	}

	# Exit code 1 is npm refusing (a lockfile out of sync with package.json, a usage error):
	# npm install would resolve around it, so only a system error with packages installed retries.
	$ciPattern = '^(\s*npm(?:\.cmd)?\s+)ci(?=\s|$)'
	$hasPackages = Test-Path -LiteralPath (Join-Path -Path $UiPath -ChildPath "node_modules") -PathType Container
	if ($resolved -notmatch $ciPattern -or $exitCode -eq 1 -or -not $hasPackages) {
		return $exitCode
	}

	$fallback = [regex]::Replace($resolved, $ciPattern, '${1}install --no-save')
	Write-LogWarning "[$resolved] exited with code $exitCode - retrying with [$fallback], which keeps the installed packages"
	return [int](Invoke-NpmInstallCommand -Command $fallback -WorkingDirectory $UiPath)
}
