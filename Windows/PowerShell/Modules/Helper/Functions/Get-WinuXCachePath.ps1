function Get-WinuXCachePath {
	<#
	.SYNOPSIS
		Returns the path of a cache file for one checkout of the repository (or one folder in it),
		under %LOCALAPPDATA%\WinuX\Cache.

	.DESCRIPTION
		Caches that speed up a shell start (the expanded workspace templates, for one) are derived
		from the files of ONE checkout. A machine can hold several - the main clone, its worktrees,
		an upstream clone - and each must keep its own cache, or two checkouts would keep
		overwriting each other's. So every checkout gets a folder of its own, named after its full
		path with the characters a folder name cannot hold replaced by underscores:
		%LOCALAPPDATA%\WinuX\Cache\<checkout>\<Name>. A cache derived from one folder of a checkout
		(the module bundles, keyed on the Modules folder) names that folder instead.

		Only the path is computed; nothing is created. A writer creates the folder when it writes.

	.PARAMETER Name
		The cache file's name, for example WorkspaceTemplates.psd1.

	.PARAMETER Source
		The checkout, or the folder in it, the cache is derived from. Defaults to this repository, found with
		Get-RepositoryPath.

	.PARAMETER Root
		The folder all caches live under. Defaults to %LOCALAPPDATA%\WinuX\Cache; a parameter so
		tests can point it at a temporary folder.

	.OUTPUTS
		[string] - the full path of the cache file.

	.EXAMPLE
		Get-WinuXCachePath -Name WorkspaceTemplates.psd1 -Source C:\MyRepo
		C:\Users\You\AppData\Local\WinuX\Cache\C_MyRepo\WorkspaceTemplates.psd1
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateNotNullOrEmpty()]
		[string]$Name,

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string]$Source = (Get-RepositoryPath).Repo,

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string]$Root = [System.IO.Path]::Combine($env:LOCALAPPDATA, "WinuX", "Cache")
	)

	$checkout = ($Source.TrimEnd('\', '/') -replace '[:\\/\s]+', '_').Trim('_')
	return [System.IO.Path]::Combine($Root, $checkout, $Name)
}
