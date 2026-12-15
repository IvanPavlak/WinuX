function Get-BrowserTabAssignment {
	<#
	.SYNOPSIS
		Gives as many of a group's URLs as possible a tab of their own.

	.DESCRIPTION
		The assignment half of Get-BrowserTabRepairPlan. Each URL lists the tabs it matches, in
		order of preference. URLs are placed in config order; a URL whose wanted tabs are all taken
		moves an earlier URL to another tab that URL also matches, when that frees one (an
		augmenting path, searched breadth first). The result gives a tab to as many URLs as any
		assignment can, and a URL keeps its preferred tab whenever no other URL needs it. No tab is
		given to two URLs.

	.PARAMETER Candidates
		Per URL, in config order, the indexes of the tabs it matches, preferred first.

	.PARAMETER TabCount
		The number of tabs in the window.

	.OUTPUTS
		Int[]. Per URL, the index of its tab, or -1.

	.EXAMPLE
		Get-BrowserTabAssignment -Candidates @(, @(0, 1)), @(, @(0)) -TabCount 2
		Returns 1, 0: the first URL moves to tab 1 so the second can have tab 0.
	#>
	[CmdletBinding()]
	[OutputType([int[]])]
	param(
		[Parameter(Mandatory)]
		[AllowEmptyCollection()]
		[object[]]$Candidates,

		[Parameter(Mandatory)]
		[int]$TabCount
	)

	$assignment = [int[]]::new($Candidates.Count)
	for ($i = 0; $i -lt $assignment.Count; $i++) { $assignment[$i] = -1 }
	$tabOwner = [int[]]::new([Math]::Max($TabCount, 0))
	for ($i = 0; $i -lt $tabOwner.Count; $i++) { $tabOwner[$i] = -1 }

	for ($start = 0; $start -lt $Candidates.Count; $start++) {
		# Breadth-first search for a free tab, through tabs other URLs hold.
		$reachedFrom = @{}
		$queue = [System.Collections.Generic.Queue[int]]::new()
		$queue.Enqueue($start)
		$freeTab = -1
		while ($queue.Count -gt 0 -and $freeTab -lt 0) {
			$specIndex = $queue.Dequeue()
			foreach ($tabIndex in @($Candidates[$specIndex])) {
				$tabIndex = [int]$tabIndex
				if ($tabIndex -lt 0 -or $tabIndex -ge $tabOwner.Count -or $reachedFrom.ContainsKey($tabIndex)) {
					continue
				}
				$reachedFrom[$tabIndex] = $specIndex
				if ($tabOwner[$tabIndex] -lt 0) {
					$freeTab = $tabIndex
					break
				}
				$queue.Enqueue($tabOwner[$tabIndex])
			}
		}

		# Shift every URL on the path one tab along, ending with the free tab.
		$tabIndex = $freeTab
		while ($tabIndex -ge 0) {
			$specIndex = $reachedFrom[$tabIndex]
			$previousTab = $assignment[$specIndex]
			$assignment[$specIndex] = $tabIndex
			$tabOwner[$tabIndex] = $specIndex
			$tabIndex = $previousTab
		}
	}

	return , $assignment
}
