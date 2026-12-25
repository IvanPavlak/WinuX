function Get-ProcessLineage {
	<#
	.SYNOPSIS
		Returns the ID of a process and of every process above it, nearest first.

	.DESCRIPTION
		Apps such as VS Code run as one process with a window and many without one. Whoever spares the
		window has to spare the rest too, and the parents are what connects them: a process belongs to an
		app when the app's process is in its lineage. The walk ends at the first parent that is no longer
		running.

	.PARAMETER Process
		The process, as Get-Process returns it.

	.OUTPUTS
		[int[]] Process IDs, the process itself first.

	.EXAMPLE
		Get-Process Code | Where-Object { $window.ProcessId -in (Get-ProcessLineage -Process $_) }
		Every process of the VS Code instance that owns $window.
	#>
	[CmdletBinding()]
	[OutputType([int[]])]
	param(
		[Parameter(Mandatory = $true)]
		[object]$Process
	)

	# Windows reuses process IDs, so a chain of parents could lead back into itself.
	$visited = [System.Collections.Generic.HashSet[int]]::new()
	$current = $Process
	while ($current -and $visited.Add([int]$current.Id)) {
		[int]$current.Id
		$current = $current.Parent
	}
}
