function Resolve-ExternalToolPackage {
	<#
	.SYNOPSIS
		Finds the package that installs an external tool on this machine, and its install hint.

	.DESCRIPTION
		Looks the tool up in the catalog (`ExternalTools.Tools`, through
		Get-ExternalToolSettings) and returns one object:

		- Name: the tool.
		- PackageManager, Id: the package manager to install it with and the package id
		  there. The managers are tried in the order of `PackageManagers`; the first one that
		  has an id in the tool's entry and is itself installed wins. Both are $null when no
		  manager qualifies.
		- CanInstall: $true when PackageManager and Id are set.
		- Hint: what to tell the user when the tool is missing. The entry's own `Hint` when
		  it has one; otherwise the install command of the resolved manager; otherwise the
		  install command of the first manager with an id (in `PackageManagers` order, then
		  WinGet, Scoop, Chocolatey), even though that manager is not installed; otherwise
		  empty.

		A tool that is not in the catalog returns CanInstall $false and an empty Hint.

	.PARAMETER Name
		The executable name of the tool, as the catalog lists it (for example "yt-dlp").

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		Resolve-ExternalToolPackage -Name yt-dlp
		Name yt-dlp, PackageManager WinGet, Id yt-dlp.yt-dlp, CanInstall True,
		Hint "winget install yt-dlp.yt-dlp".
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateNotNullOrEmpty()]
		[string]$Name,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$executables = [ordered]@{ WinGet = 'winget'; Scoop = 'scoop'; Chocolatey = 'choco' }

	$result = [pscustomobject]@{
		Name           = $Name
		PackageManager = $null
		Id             = $null
		Hint           = ""
		CanInstall     = $false
	}

	$tools = (Get-ExternalToolSettings -Configuration $Configuration).Tools
	$toolKey = @($tools.Keys) | Where-Object { $_ -ieq $Name } | Select-Object -First 1
	if (-not $toolKey) { return $result }

	$entry = $tools[$toolKey]

	# The configured managers first, in their order; then the rest, so a hint can still name
	# a manager this machine does not use.
	$configured = @(Get-ConfigSetting -Path 'PackageManagers' -Default @() -Configuration $Configuration) |
		ForEach-Object { "$_".Trim() } |
		ForEach-Object { $wanted = $_; @($executables.Keys) | Where-Object { $_ -ieq $wanted } }
	$order = @($configured) + @(@($executables.Keys) | Where-Object { $_ -notin $configured })

	$firstWithId = $null

	foreach ($manager in $order) {
		$entryKey = @($entry.Keys) | Where-Object { $_ -ieq $manager } | Select-Object -First 1
		if (-not $entryKey -or [string]::IsNullOrWhiteSpace([string]$entry[$entryKey])) { continue }

		$id = ([string]$entry[$entryKey]).Trim()
		if ($null -eq $firstWithId) { $firstWithId = @{ Manager = $manager; Id = $id } }

		if ($manager -in $configured -and (Test-ExternalTool -Name $executables[$manager])) {
			$result.PackageManager = $manager
			$result.Id = $id
			$result.CanInstall = $true
			break
		}
	}

	$hintKey = @($entry.Keys) | Where-Object { $_ -ieq 'Hint' } | Select-Object -First 1

	if ($hintKey -and -not [string]::IsNullOrWhiteSpace([string]$entry[$hintKey])) {
		$result.Hint = ([string]$entry[$hintKey]).Trim()
	}
	elseif ($result.CanInstall) {
		$result.Hint = "$($executables[$result.PackageManager]) install $($result.Id)"
	}
	elseif ($null -ne $firstWithId) {
		$result.Hint = "$($executables[$firstWithId.Manager]) install $($firstWithId.Id)"
	}

	return $result
}
