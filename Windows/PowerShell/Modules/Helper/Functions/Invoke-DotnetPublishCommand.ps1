function Invoke-DotnetPublishCommand {
	<#
	.SYNOPSIS
		Runs dotnet publish for one project and publish profile into an output folder.

	.DESCRIPTION
		The one place Publish-Project starts dotnet, so tests mock this function instead of
		running a real build. Runs

			dotnet publish <ProjectFile> -p:PublishProfile=<Profile> -o <OutputPath> -c <Configuration>

		with the build output shown on the console, and returns dotnet's exit code as soon as
		dotnet itself exits: the build servers it leaves running are not waited for. The output
		folder overrides the profile's PublishUrl. The configuration is always passed: the dotnet
		CLI does not read it from the profile, and its own default is Debug for a project that
		targets a framework older than net8.0.

	.PARAMETER ProjectFile
		The .csproj to publish.

	.PARAMETER Profile
		The publish profile name (the .pubxml base name), passed as-is.

	.PARAMETER OutputPath
		The folder dotnet publishes into (Publish-Project's staging folder).

	.PARAMETER Configuration
		The build configuration (default "Release").

	.EXAMPLE
		$exitCode = Invoke-DotnetPublishCommand -ProjectFile $csproj -Profile "my-client-test" -OutputPath $staging
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$ProjectFile,

		[Parameter(Mandatory = $true)]
		[string]$Profile,

		[Parameter(Mandatory = $true)]
		[string]$OutputPath,

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string]$Configuration = "Release"
	)

	# Started in this console, not piped: redirected output makes MSBuild drop its colors and its
	# live terminal view. A trailing backslash would escape the closing quote, so it is trimmed.
	$arguments = 'publish "{0}" "-p:PublishProfile={1}" -o "{2}" -c "{3}"' -f $ProjectFile, $Profile, $OutputPath.TrimEnd('\'), $Configuration

	# Not Start-Process -Wait: it waits for every process dotnet started as well, and a build
	# leaves its MSBuild nodes and compiler server running for reuse, minutes after dotnet has
	# exited. WaitForExit waits for dotnet alone. Reading the handle while dotnet runs is a guard
	# for PowerShell versions that otherwise return no exit code without -Wait.
	$process = Start-Process -FilePath "dotnet" -ArgumentList $arguments -NoNewWindow -PassThru
	$null = $process.Handle
	$process.WaitForExit()
	return [int]$process.ExitCode
}
