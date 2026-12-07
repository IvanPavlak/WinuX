function NpmRunBuild {
	<#
	.SYNOPSIS
		Build an npm UI into its deployment package (Publish-Project -Part Ui).

	.DESCRIPTION
		Thin wrapper over Publish-Project with -Part Ui; every other parameter is passed through.
		Finds the UI (the configured project's Ui folder, or the npm project under the current
		git root whose package.json holds the build script), lets you pick one or more profiles
		(the UI's env files, or its build:* scripts), installs the dependencies once, runs the
		UiBuild command (default "npm run build -- --mode {Profile}"), checks the output and
		writes {Profile}-ui.zip into the profile's package folder (default
		{Desktop}\{Profile}-package), keeping the API zip that is already there.

	.PARAMETER Project
		The configured project name. Omit to search the current git repository.

	.PARAMETER Profile
		The profile name(s). Omit for a menu (or the only profile).

	.PARAMETER Skip
		Steps to skip: InstallDependencies, PruneAppSettings, UiRequire, VerifyMarkers, OpenFolder.

	.PARAMETER Include
		Steps to run even if config disables them. Same names as -Skip.

	.PARAMETER PassThru
		Return the per-profile result records.

	.EXAMPLE
		NpmRunBuild
		Prompts for the profile(s), then writes <Profile>-ui.zip into <Profile>-package on the Desktop.

	.EXAMPLE
		nrb MyProject -Profile my-client-test -Skip InstallDependencies
		Builds the configured project's UI for one profile without reinstalling node_modules.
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

	Publish-Project @PSBoundParameters -Part Ui
}
