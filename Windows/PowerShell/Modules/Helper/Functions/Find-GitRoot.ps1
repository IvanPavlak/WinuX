function Find-GitRoot {
	<#
	.SYNOPSIS
		Returns the root folder of the git working tree that holds a path.

	.DESCRIPTION
		Walks upward from -Path to the first folder holding a .git directory or file (a worktree
		or submodule has a .git file) and returns it. Returns $null outside a working tree. Reads
		the filesystem only - no git process is started.

	.PARAMETER Path
		The folder to start from. Defaults to the current location.

	.EXAMPLE
		Find-GitRoot
		Returns the root of the repository the current folder belongs to.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Position = 0)]
		[string]$Path = (Get-Location).Path
	)

	$current = [System.IO.Path]::GetFullPath($Path)
	while ($current) {
		if (Test-Path -LiteralPath (Join-Path -Path $current -ChildPath ".git")) {
			return $current
		}
		$parent = Split-Path -Path $current -Parent
		if ($parent -eq $current) { break }
		$current = $parent
	}

	return $null
}
