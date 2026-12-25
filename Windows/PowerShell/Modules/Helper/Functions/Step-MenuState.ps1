function Step-MenuState {
	<#
	.SYNOPSIS
		Applies one key press to the state of a menu and returns the new state.

	.DESCRIPTION
		The rules of a menu driven by keys, without any console access:

			- Up and Down move the highlight and wrap around; Home, End, PageUp and PageDown jump.
			  Without a highlight, Down starts at the first option and Up at the last. Moving
			  clears typed text.
			- Space ticks the highlighted option of a menu that takes several. Once something is
			  typed it is an ordinary space.
			- Right opens the highlighted group. Left closes it, or goes to the group around the
			  highlighted option. Tab opens every group, or closes them all when none is closed.
			  Ticks inside a closed group stay.
			- Any other character is typed text, and clears the highlight and the ticks.
			- Backspace takes back a character. Without text left, and after Escape, the menu is
			  back at its start: the highlight on the default option, if there is one. Escape
			  also opens and closes the groups as they were at the start.
			- Enter finishes. In a menu where Enter opens groups, Enter on a highlighted group
			  opens or closes it instead, unless something is ticked.

		At most one of text and highlight is ever set, so what Enter returns is what is shown.

	.PARAMETER State
		The current state: Count (number of options), Multiple (several may be ticked), Default
		and Highlight (0-based, -1 for none), Ticked (0-based positions), Text and Done; for a menu with
		groups also Depth (the indent of every option), Open and StartOpen (positions of
		the groups open now and at the start) and EnterOpensGroup (Enter does not pick a group).
		It is not modified.

	.PARAMETER Key
		The key pressed, as [Console]::ReadKey returns it.

	.PARAMETER PageSize
		How many options PageUp and PageDown move by.

	.OUTPUTS
		[PSCustomObject] - a state of the same shape.

	.EXAMPLE
		$state = Step-MenuState -State $state -Key ([Console]::ReadKey($true)) -PageSize 10
		Moves the menu on by one key.
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter(Mandatory = $true)]
		[PSCustomObject]$State,

		[Parameter(Mandatory = $true)]
		[System.ConsoleKeyInfo]$Key,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$PageSize = 10
	)

	$next = $State.PSObject.Copy()
	$depth = @(if ($State.Depth) { $State.Depth } else { , 0 * $State.Count })
	$rows = @(Get-MenuRow -Depth $depth -Open $State.Open)
	$last = $rows.Count - 1
	$current = [Array]::IndexOf($rows, $State.Highlight)
	$target = $null
	$groups = @(for ($i = 0; $i -lt $depth.Count - 1; $i++) { if ($depth[$i + 1] -gt $depth[$i]) { $i } })

	switch ($Key.Key) {
		'UpArrow' { $target = if ($current -le 0) { $last } else { $current - 1 } }
		'DownArrow' { $target = if ($current -ge $last) { 0 } else { $current + 1 } }
		'Home' { $target = 0 }
		'End' { $target = $last }
		'PageUp' { $target = if ($current -lt 0) { $last } else { [Math]::Max(0, $current - $PageSize) } }
		'PageDown' { $target = if ($current -lt 0) { 0 } else { [Math]::Min($last, $current + $PageSize) } }
	}

	if ($null -ne $target) {
		if ($rows.Count -gt 0) {
			$next.Highlight = $rows[$target]
			$next.Text = ''
		}
		return $next
	}

	if ($null -ne $State.Open -and $Key.Key -in 'RightArrow', 'LeftArrow', 'Tab') {
		$position = $State.Highlight

		if ($Key.Key -eq 'Tab') {
			$isAnyClosed = @($groups | Where-Object { $State.Open -notcontains $_ }).Count -gt 0
			$next.Open = @(if ($isAnyClosed) { $groups })
			while (-not $isAnyClosed -and $position -gt 0 -and $depth[$position] -gt 0) { $position-- }
			$next.Highlight = $position
		}
		elseif ($position -ge 0 -and $Key.Key -eq 'RightArrow') {
			if ($groups -contains $position) { $next.Open = @(@($State.Open) + $position | Sort-Object -Unique) }
		}
		elseif ($position -ge 0 -and $State.Open -contains $position) {
			$next.Open = @($State.Open | Where-Object { $_ -ne $position })
		}
		elseif ($position -ge 0 -and $depth[$position] -gt 0) {
			do { $position-- } while ($depth[$position] -ge $depth[$State.Highlight])
			$next.Highlight = $position
		}
		return $next
	}

	# Pasted text can arrive with only the character set, so Enter is known by either.
	if ($Key.Key -eq 'Enter' -or $Key.KeyChar -eq "`r" -or $Key.KeyChar -eq "`n") {
		if ($State.EnterOpensGroup -and $groups -contains $State.Highlight -and $State.Ticked.Count -eq 0) {
			$next.Open = @(if ($State.Open -contains $State.Highlight) {
					$State.Open | Where-Object { $_ -ne $State.Highlight }
				}
				else {
					@($State.Open) + $State.Highlight | Sort-Object -Unique
				})
			return $next
		}
		$next.Done = $true
		return $next
	}

	$restart = $Key.Key -eq 'Escape'

	if ($Key.Key -eq 'Backspace') {
		if ($State.Text.Length -eq 0) {
			$restart = $true
		}
		else {
			$length = $State.Text.Length - 1
			if ($length -gt 0 -and [char]::IsLowSurrogate($State.Text[$length])) { $length-- }
			$next.Text = $State.Text.Substring(0, $length)
			$restart = $length -eq 0
		}
	}

	if ($restart) {
		$next.Text = ''
		$next.Ticked = @()
		$next.Highlight = $State.Default
		if ($Key.Key -eq 'Escape') { $next.Open = $State.StartOpen }
		return $next
	}

	if ([char]::IsControl($Key.KeyChar)) {
		return $next
	}

	if ($Key.KeyChar -eq ' ' -and $State.Text.Length -eq 0) {
		if ($State.Multiple -and $current -ge 0) {
			$next.Ticked = @(if ($State.Ticked -contains $State.Highlight) {
					$State.Ticked | Where-Object { $_ -ne $State.Highlight }
				}
				else {
					$State.Ticked
					$State.Highlight
				})
		}
		return $next
	}

	$next.Text = $State.Text + $Key.KeyChar
	$next.Ticked = @()
	$next.Highlight = -1
	return $next
}
