function Format-MenuView {
	<#
	.SYNOPSIS
		Builds the screen rows of a menu's option list.

	.DESCRIPTION
		At most PageSize options are shown, and a last row counts the hidden ones ("... 12 more").
		Without a highlight these are the first options as Resolve-Selection printed them, long
		ones wrapped. With one, every option takes a single row, the highlighted one is inverted
		behind a ">", a menu that takes several shows "[x]" or "[ ]" in front of each, and the
		list scrolls around the highlight.

		Options inside a closed group are left out. A closed group has a "+" and the number of
		options in it ("+ [4] Server (28)", with ticks inside "(28, 2 ticked)"), an open one a
		"-". Writes nothing itself.

	.PARAMETER Option
		The options in order, each with IndexPath (its number), Text and Depth (its indent).

	.PARAMETER State
		The menu state (see Step-MenuState). Its Highlight, Ticked, Multiple and Open are
		read. Without Open every option is shown and groups have no mark.

	.PARAMETER Width
		The width of the console in cells.

	.PARAMETER Height
		The most rows to return.

	.PARAMETER PageSize
		The most options to show. Defaults to 15.

	.OUTPUTS
		[string[]] - rows with color sequences, never more than Height.

	.EXAMPLE
		Format-MenuView -Option $options -State $state -Width 80 -Height 20
		The rows to paint for the current state.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[object[]]$Option,

		[Parameter(Mandatory = $true)]
		[PSCustomObject]$State,

		[Parameter(Mandatory = $true)]
		[int]$Width,

		[Parameter(Mandatory = $true)]
		[int]$Height,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$PageSize = 15
	)

	if ($Height -lt 1 -or $Option.Count -eq 0) {
		return @()
	}

	$numberColor = $PSStyle.Foreground.FromConsoleColor([ConsoleColor]::Green)
	$lineColor = $PSStyle.Foreground.FromConsoleColor([ConsoleColor]::DarkCyan)
	$numberPattern = '^([ >](?:\[[x ]\] )?\s*(?:[+-] )?\[)([\d.]+)'
	$coloredNumber = "`${1}$numberColor`${2}$lineColor"
	$rows = [System.Collections.Generic.List[string]]::new()

	$depth = @($Option | ForEach-Object { [int]$_.Depth })
	$visible = @(Get-MenuRow -Depth $depth -Open $State.Open)
	$hasMarks = $null -ne $State.Open -and @($depth | Where-Object { $_ -gt 0 }).Count -gt 0

	# A list that is cut has one row less for options: the last one counts what is hidden
	$isWindowed = $State.Highlight -ge 0
	$shown = [Math]::Min($visible.Count, $PageSize)
	if ($isWindowed -and $Height -gt 1 -and $visible.Count -gt [Math]::Min($shown, $Height)) {
		$shown = [Math]::Min($shown, $Height - 1)
	}
	elseif ($isWindowed) {
		$shown = [Math]::Min($shown, $Height)
	}

	$first = 0
	if ($isWindowed) {
		$first = [Math]::Max(0, [Math]::Min([Array]::IndexOf($visible, $State.Highlight) - [int][Math]::Floor($shown / 2), $visible.Count - $shown))
	}
	$end = $first + $shown - 1

	for ($row = $first; $row -le $end; $row++) {
		$i = $visible[$row]
		$item = $Option[$i]
		$indent = '  ' * $item.Depth
		$suffix = ''

		if ($hasMarks) {
			$inside = 0
			while ($i + $inside + 1 -lt $depth.Count -and $depth[$i + $inside + 1] -gt $depth[$i]) { $inside++ }
			$isClosed = $inside -gt 0 -and $State.Open -notcontains $i
			$indent += if ($inside -eq 0) { '  ' } elseif ($isClosed) { '+ ' } else { '- ' }
			if ($isClosed) {
				$ticks = @($State.Ticked | Where-Object { $_ -gt $i -and $_ -le $i + $inside }).Count
				$suffix = if ($ticks -gt 0) { " ($inside, $ticks ticked)" } else { " ($inside)" }
			}
		}

		if (-not $isWindowed) {
			$isFirstRow = $true
			# No spaces at the end of a row: a terminal drops them when it rewraps, and the row count
			# would be off
			foreach ($line in @(Split-ConsoleText -Text " $indent[$($item.IndexPath)] $($item.Text)$suffix".TrimEnd() -Width $Width)) {
				if ($isFirstRow) { $line = $line -replace $numberPattern, $coloredNumber }
				$rows.Add("$lineColor$line$($PSStyle.Reset)")
				$isFirstRow = $false
			}
			continue
		}

		$isHighlighted = $i -eq $State.Highlight
		$pointer = if ($isHighlighted) { '>' } else { ' ' }
		$tick = if (-not $State.Multiple) { '' } elseif ($State.Ticked -contains $i) { '[x] ' } else { '[ ] ' }
		$text = "$($item.Text)" -replace '[\r\n\t]+', ' '
		$line = @(Split-ConsoleText -Text "$pointer$tick$indent[$($item.IndexPath)] $text$suffix" -Width ([Math]::Max(2, $Width - 1)))[0].TrimEnd()

		if ($isHighlighted) {
			$rows.Add("$lineColor$($PSStyle.Reverse)$line$($PSStyle.Reset)")
		}
		else {
			$rows.Add("$lineColor$($line -replace $numberPattern, $coloredNumber)$($PSStyle.Reset)")
		}
	}

	$above = $first
	$below = $visible.Count - 1 - $end
	if ($above + $below -gt 0) {
		$hidden = @(if ($above -gt 0) { "$above above" }; if ($below -gt 0) { "$below more" }) -join ', '
		$rows.Add("$lineColor ... $hidden$($PSStyle.Reset)")
	}

	$surplus = $rows.Count - $Height
	if ($surplus -gt 0) {
		# Only the end of a printed list is still on screen; a window keeps its options
		if ($isWindowed) { $rows.RemoveRange($Height, $surplus) } else { $rows.RemoveRange(0, $surplus) }
	}
	return $rows.ToArray()
}
