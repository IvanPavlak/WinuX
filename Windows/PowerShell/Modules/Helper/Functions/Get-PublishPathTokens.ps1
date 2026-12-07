function Get-PublishPathTokens {
	<#
	.SYNOPSIS
		Returns the path tokens Publish-Project names may use.

	.DESCRIPTION
		Builds the hashtable of path tokens that Expand-PublishName accepts next to {Profile},
		{Project}, {Part} and {Date}:
		- {Desktop}     : the user's Desktop folder (Universal.Desktop, else the shell folder)
		- {Dev}, {User} : BasePaths of the current machine type
		- {MachineType} : the detected machine type
		- {RepoRoot}    : the WinuX repository root
		- {AppData}     : the roaming AppData folder
		A token whose value is unknown on this machine is left out, so a name that uses it fails
		with Expand-PublishName's unknown-token error instead of writing a literal "{Dev}" folder.

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		$tokens = Get-PublishPathTokens
		Expand-PublishName -Template "{Desktop}\{Profile}-package" -Values ($tokens + @{ Profile = "my-client-test" })
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$tokens = @{}

	$desktop = Get-ConfigSetting -Path 'Universal.Desktop' -Configuration $Configuration
	if ([string]::IsNullOrWhiteSpace($desktop)) {
		$desktop = [Environment]::GetFolderPath('Desktop')
	}
	if (-not [string]::IsNullOrWhiteSpace($desktop)) { $tokens.Desktop = $desktop }

	if ($global:MachineType) {
		$tokens.MachineType = $global:MachineType
		$basePaths = Get-ConfigSetting -Path 'BasePaths', $global:MachineType -Configuration $Configuration
		if ($basePaths -is [System.Collections.IDictionary]) {
			if ($basePaths['Dev']) { $tokens.Dev = [Environment]::ExpandEnvironmentVariables([string]$basePaths['Dev']) }
			if ($basePaths['User']) { $tokens.User = [Environment]::ExpandEnvironmentVariables([string]$basePaths['User']) }
		}
	}

	try {
		$tokens.RepoRoot = (Get-RepositoryPath).Repo
	}
	catch {
		Write-LogDebug "No repository root for {RepoRoot}: $($_.Exception.Message)"
	}

	if ($env:APPDATA) { $tokens.AppData = $env:APPDATA }

	return $tokens
}
