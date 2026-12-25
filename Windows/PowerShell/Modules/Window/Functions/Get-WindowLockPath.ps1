function Get-WindowLockPath {
	<#
	.SYNOPSIS
		Resolves the path of the file Lock-Windows keeps its locks in.

	.DESCRIPTION
		The one place that knows where Save-WindowLock writes and Get-WindowLock reads:
		Window\State\WindowLocks.json inside the repository this function was loaded from, found through
		Get-RepositoryPath. The State folder is git-ignored, like Workflow\State: which windows are
		locked right now means nothing on another machine. Deleting the file releases every lock.

	.PARAMETER StartPath
		Directory to anchor the repository search on. Defaults to this function's own location.

	.OUTPUTS
		[string] Full path of WindowLocks.json. The file itself may not exist yet.

	.EXAMPLE
		Get-Content (Get-WindowLockPath)
		Shows the stored locks, ended ones included.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter()]
		[string]$StartPath = $PSScriptRoot
	)

	return Join-Path -Path (Get-RepositoryPath -StartPath $StartPath).Modules -ChildPath "Window\State\WindowLocks.json"
}
