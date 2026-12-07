function Invoke-NpmBuildCommand {
	<#
	.SYNOPSIS
		Runs the UI build command in a UI folder.

	.DESCRIPTION
		The one place Publish-Project builds a UI, so tests mock this function instead of running
		npm. Runs the expanded UiBuild command (for example "npm run build -- --mode
		my-client-test") through cmd.exe with -WorkingDirectory as the current folder - npm is
		npm.cmd on Windows, and the command is never evaluated as PowerShell - with the output shown on the
		console, and returns the exit code.

	.PARAMETER Command
		The build command line, tokens already expanded.

	.PARAMETER WorkingDirectory
		The UI folder.

	.EXAMPLE
		$exitCode = Invoke-NpmBuildCommand -Command "npm run build -- --mode my-client-test" -WorkingDirectory "C:\Repos\MyProject-UI"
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
