function Get-MenuRow {
	<#
	.SYNOPSIS
		Returns the positions of the menu options that are not inside a closed group.

	.DESCRIPTION
		An option followed by deeper ones is a group. What is below a group shows only while the
		group and every group around it are open.

	.PARAMETER Depth
		The indent of every option, in order.

	.PARAMETER Open
		0-based positions of the open groups. $null shows every option.

	.OUTPUTS
		[int[]] - 0-based positions, in order.

	.EXAMPLE
		Get-MenuRow -Depth 0, 1, 1, 0 -Open @()
		Returns 0 and 3: the group at position 0 is closed.
	#>
	[CmdletBinding()]
	[OutputType([int[]])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[int[]]$Depth,

		[Parameter(Mandatory = $false)]
		[AllowNull()]
		[AllowEmptyCollection()]
		[int[]]$Open
	)

	$isAllShown = $null -eq $Open
	$opened = [System.Collections.Generic.HashSet[int]]::new()
	foreach ($position in $Open) { [void]$opened.Add($position) }

	$rows = [System.Collections.Generic.List[int]]::new()
	$closedDepth = [int]::MaxValue
	for ($i = 0; $i -lt $Depth.Count; $i++) {
		if ($Depth[$i] -gt $closedDepth) { continue }
		$rows.Add($i)
		$closedDepth = if ($isAllShown -or $opened.Contains($i)) { [int]::MaxValue } else { $Depth[$i] }
	}
	return $rows.ToArray()
}
