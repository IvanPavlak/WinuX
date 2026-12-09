function Invoke-NpmBuildCommand {
	<#
	.SYNOPSIS
		Runs the UI build command in a UI folder.

	.DESCRIPTION
		The one place Publish-Project builds a UI, so tests mock this function instead of running
		npm. Runs the expanded UiBuild command (for example "npm run build -- --mode
		my-client-test") through cmd.exe with -WorkingDirectory as the current folder - npm is
		npm.cmd on Windows, and the command is never evaluated as PowerShell - with the output shown on the
		console, and returns the exit code as soon as the command itself exits: a process it
		leaves running is not waited for.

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

	# Not Start-Process -Wait: it waits for every process the command started as well, so a
	# script that leaves one running would hold the run. WaitForExit waits for cmd.exe alone.
	# Reading the handle while it runs is a guard for PowerShell versions that otherwise return
	# no exit code without -Wait.
	$process = Start-Process -FilePath "cmd.exe" -ArgumentList "/d /s /c `"$Command`"" -WorkingDirectory $WorkingDirectory -NoNewWindow -PassThru
	$null = $process.Handle
	$process.WaitForExit()
	return [int]$process.ExitCode
}
