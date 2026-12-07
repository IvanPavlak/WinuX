function DotnetPublish {
	<#
	.SYNOPSIS
		Publish a .NET API into its deployment package (Publish-Project -Part Api).

	.DESCRIPTION
		Thin wrapper over Publish-Project with -Part Api; every other parameter is passed
		through. Finds the project with publish profiles (in the configured project's Api folder,
		or in the solution around the current folder), lets you pick one or more .pubxml
		profiles, runs dotnet publish into a staging folder, prunes and checks it, and writes
		{Profile}-api.zip into the profile's package folder (default
		{Desktop}\{Profile}-package), keeping the UI zip that is already there.

		The previous Desktop\<Project>_<Profile>_<date> folder layout stays reachable through the
		project's PublishProject entry:
		@{ MyProject = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }

	.PARAMETER Project
		The configured project name. Omit to use the solution around the current folder.

	.PARAMETER Profile
		The publish profile name(s). Omit for a menu (or the only profile).

	.PARAMETER Skip
		Steps to skip: InstallDependencies, PruneAppSettings, UiRequire, VerifyMarkers, OpenFolder.

	.PARAMETER Include
		Steps to run even if config disables them. Same names as -Skip.

	.PARAMETER PassThru
		Return the per-profile result records.

	.EXAMPLE
		DotnetPublish
		Prompts for the project and profile(s), then writes <Profile>-api.zip into <Profile>-package on the Desktop.

	.EXAMPLE
		dnp MyProject -Profile my-client-test
		Publishes the configured project's API with one profile, no menus.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0)]
		[string]$Project,

		[Parameter()]
		[string[]]$Profile,

		[Parameter()]
		[ValidateSet("InstallDependencies", "PruneAppSettings", "UiRequire", "VerifyMarkers", "OpenFolder")]
		[string[]]$Skip,

		[Parameter()]
		[ValidateSet("InstallDependencies", "PruneAppSettings", "UiRequire", "VerifyMarkers", "OpenFolder")]
		[string[]]$Include,

		[Parameter()]
		[switch]$PassThru
	)

	Publish-Project @PSBoundParameters -Part Api
}
