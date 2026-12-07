function Invoke-NpmInstallCommand {
	<#
	.SYNOPSIS
		Runs the UI dependency install command in a UI folder.

	.DESCRIPTION
		The one place Publish-Project installs npm dependencies, so tests mock this function
		instead of running npm. Runs -Command (for example "npm ci" or "npm install") through
		cmd.exe with -WorkingDirectory as the current folder - npm is npm.cmd on Windows - with
		the output shown on the console, and returns the exit code.

	.PARAMETER Command
		The install command line.

	.PARAMETER WorkingDirectory
		The UI folder.

	.EXAMPLE
		$exitCode = Invoke-NpmInstallCommand -Command "npm ci" -WorkingDirectory "C:\Repos\MyProject-UI"
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$Command,

		[Parameter(Mandatory = $true)]
		[string]$WorkingDirectory
	)

	$process = Start-Process -FilePath "cmd.exe" -ArgumentList "/d /s /c `"$Command`"" -WorkingDirectory $WorkingDirectory -NoNewWindow -Wait -PassThru
	return [int]$process.ExitCode
}
