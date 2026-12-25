function Read-MenuSelection {
	<#
	.SYNOPSIS
		Prompts below a printed menu and lets the answer be typed or picked with the arrow keys.

	.DESCRIPTION
		Internal function used by Resolve-Selection, which has printed the option list right above.
		Reads keys until Enter, repainting the list, a hint line and the prompt in place;
		Step-MenuState holds the rules and Format-MenuView the rows. Afterwards the list looks as
		it was printed and the prompt line ends with the answer.

		Repaints go straight to the console, which the session transcript does not record; the
		finished prompt line goes through Write-Host, so the log holds the menu and its answer once.

		Only call it when Test-MenuKeyInput returns $true.

	.PARAMETER Option
		The options in order, each with IndexPath (its number), Text and Depth (its indent).

	.PARAMETER Prompt
		The prompt text.

	.PARAMETER ForegroundColor
		Console color of the prompt.

	.PARAMETER DefaultRow
		0-based position of the option highlighted at the start; -1 for none.

	.PARAMETER Open
		0-based positions of the groups that are open at the start, as printed.

	.PARAMETER Multiple
		Lets Space tick several options.

	.PARAMETER EnterOpensGroup
		Enter on a highlighted group opens or closes it instead of picking it, unless something is
		ticked. With -Multiple a group is picked by ticking it.

	.PARAMETER PageSize
		The most options shown at once, which is how many were printed. Defaults to 15.

	.PARAMETER Detached
		Something was printed below the list since, so it can no longer be repainted. The first
		arrow key then draws a copy above the prompt, which is removed again.

	.OUTPUTS
		[PSCustomObject] - Rows (0-based positions picked with the keys) and Text (what was typed;
		empty when Rows is not, or when Enter was pressed with nothing chosen).

	.EXAMPLE
		$answer = Read-MenuSelection -Option $displayItems -Prompt "Select one: " -Multiple
		Reads one answer to the menu above.
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[object[]]$Option,

		[Parameter(Mandatory = $true)]
		[string]$Prompt,

		[Parameter(Mandatory = $false)]
		[ConsoleColor]$ForegroundColor = [ConsoleColor]::White,

		[Parameter(Mandatory = $false)]
		[int]$DefaultRow = -1,

		[Parameter(Mandatory = $false)]
		[AllowEmptyCollection()]
		[int[]]$Open = @(),

		[Parameter(Mandatory = $false)]
		[switch]$Multiple,

		[Parameter(Mandatory = $false)]
		[switch]$EnterOpensGroup,

		[Parameter(Mandatory = $false)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$PageSize = 15,

		[Parameter(Mandatory = $false)]
		[switch]$Detached
	)

	$escape = [char]27
	$ansi = '\e\[[0-9;]*m'
	$promptColor = $PSStyle.Foreground.FromConsoleColor($ForegroundColor)
	$depth = @($Option | ForEach-Object { [int]$_.Depth })
	$hasGroups = @($depth | Where-Object { $_ -gt 0 }).Count -gt 0
	$hint = " Up/Down move, $(if ($hasGroups) { 'Right/Left open/close, Tab all, ' })$(if ($Multiple) { 'Space tick, ' })Enter select$(if ($hasGroups -and $EnterOpensGroup) { ' or open/close' })"

	$state = [PSCustomObject]@{
		Count           = $Option.Count
		Multiple        = [bool]$Multiple
		EnterOpensGroup = [bool]$EnterOpensGroup
		Default         = $DefaultRow
		Highlight       = $DefaultRow
		Ticked          = @()
		Text            = ''
		Done            = $false
		Depth           = $depth
		Open            = @($Open | Sort-Object)
		StartOpen       = @($Open | Sort-Object)
	}

	$isAttached = -not $Detached
	$plain = $state.PSObject.Copy()
	$plain.Highlight = -1
	$isListPainted = $false
	$keyWasPressed = $false

	# What stands on the screen, line by line: the list with whatever was painted over it, then the
	# hint and the prompt. A resized terminal rewraps these lines, so counting them again at the new
	# width finds the top of the menu. Printed marks lines that look as Resolve-Selection left them.
	$menuLines = @(if ($isAttached) {
			Format-MenuView -Option $Option -State $plain -Width ([int]::MaxValue) -Height ([int]::MaxValue) -PageSize $PageSize |
				ForEach-Object { [PSCustomObject]@{ Text = $_ -replace $ansi; Printed = $true } }
		})
	$promptLines = @()

	# Write-Host prints every character whatever the console's encoding is; the frames painted over
	# its lines have to do the same, or a character that turns into a ? takes up other cells.
	$encoding = [Console]::OutputEncoding
	$isRecoded = $encoding.CodePage -ne 65001

	try {
		if ($isRecoded) { [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false) }

		while ($true) {
			$width = [Console]::WindowWidth
			$height = [Console]::WindowHeight
			# Never more than fits: a window too low for the hint does without it, and one too low
			# for the prompt shows its end, where the answer is typed.
			$promptRows = @(Split-ConsoleText -Text "$Prompt$($state.Text)" -Width $width | Select-Object -Last $height)
			$promptText = $promptRows -join ''
			$hasHint = $height -ge $promptRows.Count + 3
			$room = [Math]::Max(0, $height - $promptRows.Count - 3)
			$showHighlight = -not $state.Done -and $state.Highlight -ge 0 -and ($isAttached -or $keyWasPressed)

			$isRegrouped = -not $state.Done -and "$($state.Open)" -ne "$($plain.Open)"

			$isListRepainted = $showHighlight -or $isListPainted -or $isRegrouped

			# Counted up from the cursor, which stands on the last row of the prompt, or below the
			# list when there is no prompt yet. Lines that scrolled out of reach stay as they are
			# until they are back in the window. Whole lines only: a wrapped one is rewrapped as
			# one, and a row written over its end would become part of it.
			$cursorRow = if ($promptLines.Count -gt 0) { 1 } else { 0 }
			if ($cursorRow -eq 1 -and [Console]::CursorLeft -eq 0) {
				# A prompt rewrapped to exactly the width of the window leaves the cursor below it
				$lastRow = @(Split-ConsoleText -Text $promptLines[-1].Text -Width $width)[-1]
				if ($lastRow.Length -gt 1) { $cursorRow = 0 }
			}
			$rowsInReach = [Math]::Min($height - 1, [Console]::CursorTop) + $cursorRow
			$lines = @(if ($isListRepainted) { $menuLines }) + $promptLines
			$lineRows = @(foreach ($line in $lines) { @(Split-ConsoleText -Text $line.Text -Width $width).Count })
			$reach = 0
			$keptLines = $lines.Count
			while ($keptLines -gt 0 -and $reach + $lineRows[$keptLines - 1] -le $rowsInReach) {
				$keptLines--
				$reach += $lineRows[$keptLines]
			}
			$kept = @($lines | Select-Object -First $keptLines)
			$rowsUp = [Math]::Max(0, $reach - $cursorRow)
			$isBelowPrompt = $cursorRow -eq 1 -and $reach -eq 0

			$rows = @()
			if (-not $isListRepainted) {
				$menuLines += $kept
				# Part of the hint or prompt is out of reach: the list is painted again once it is back
				if ($kept.Count -gt 0) { $isListPainted = $true }
			}
			else {
				# Without a highlight an option is written as one line, however long, for the terminal to
				# wrap: rows cut here would stay apart, or be joined, when the width changes again.
				$whole = @{ Option = $Option; Width = [int]::MaxValue; Height = [int]::MaxValue; PageSize = $PageSize }
				$list = @(if ($isAttached) { Format-MenuView @whole -State $plain })
				$isKeptPrinted = @($kept | Where-Object { -not $_.Printed }).Count -eq 0
				if ($isKeptPrinted) {
					$list = @($list | Select-Object -Skip $kept.Count)
				}

				if ($showHighlight) {
					# As high as the printed list, so the prompt stands still, or higher for opened groups.
					$shown = @(Get-MenuRow -Depth $depth -Open $state.Open).Count
					$needed = if ($shown -gt $PageSize) { $PageSize + 1 } else { $shown }
					$listRows = 0
					foreach ($line in $list) { $listRows += @(Split-ConsoleText -Text $line -Width $width).Count }
					$area = if ($isAttached) { [Math]::Min([Math]::Max($listRows, $needed), $room) } else { $room }
					$rows = @(Format-MenuView -Option $Option -State $state -Width $width -Height $area -PageSize $PageSize)
					# Wrapped options take one row each while moving; the rest of the area is blank.
					while ($isAttached -and $rows.Count -lt $area) { $rows += '' }
				}
				else {
					$rows = @(if ($isRegrouped) { Format-MenuView @whole -State $state } else { $list })
					if (-not $state.Done) {
						# The end of a list that does not fit
						$free = $room
						$from = $rows.Count
						while ($from -gt 0) {
							$free -= @(Split-ConsoleText -Text $rows[$from - 1] -Width $width).Count
							if ($free -lt 0) { break }
							$from--
						}
						$rows = @($rows | Select-Object -Skip $from)
					}
				}

				$menuLines = $kept + @($rows | ForEach-Object { [PSCustomObject]@{ Text = $_ -replace $ansi; Printed = -not ($showHighlight -or $isRegrouped) } })
				$isListPainted = $showHighlight -or $isRegrouped -or -not $isKeptPrinted
			}

			# Not with an escape sequence: a resized console may have scrolled the menu's top out of its
			# window, and those stop at the window's edge.
			[Console]::Write("$escape[?25l")
			[Console]::SetCursorPosition(0, [Math]::Max(0, [Console]::CursorTop - $rowsUp))
			$frame = [System.Text.StringBuilder]::new()
			if ($isBelowPrompt) { [void]$frame.Append("`r`n") }
			if (-not $showHighlight) { [void]$frame.Append("$escape[J") }
			foreach ($row in $rows) { [void]$frame.Append("$escape[2K$row`r`n") }
			[void]$frame.Append("$escape[J")

			if ($state.Done) {
				[Console]::Write("$frame$escape[?25h")
				break
			}

			$promptLines = @()
			if ($hasHint) {
				$hintRow = @(Split-ConsoleText -Text $hint -Width ([Math]::Max(2, $width - 1)))[0].TrimEnd()
				[void]$frame.Append("`r`n$($PSStyle.Dim)$hintRow$($PSStyle.Reset)`r`n`r`n")
				$promptLines = @('', $hintRow, '')
			}
			[void]$frame.Append("$promptColor$promptText$($PSStyle.Reset)$escape[?25h")
			[Console]::Write($frame.ToString())
			$promptLines = @($promptLines + $promptText | ForEach-Object { [PSCustomObject]@{ Text = $_; Printed = $false } })

			# Polled, because Ctrl+C cannot stop a blocking ReadKey until another key arrives.
			while (-not [Console]::KeyAvailable -and [Console]::WindowWidth -eq $width -and [Console]::WindowHeight -eq $height) {
				Start-Sleep -Milliseconds 15
			}

			if ([Console]::WindowWidth -ne $width -or [Console]::WindowHeight -ne $height) {
				# Repaint once, when the window has stopped changing.
				do {
					$width = [Console]::WindowWidth
					$height = [Console]::WindowHeight
					Start-Sleep -Milliseconds 100
				} while ([Console]::WindowWidth -ne $width -or [Console]::WindowHeight -ne $height)
				continue
			}

			$jump = [Math]::Max(1, [Math]::Min($PageSize, $room - 1))
			do {
				$state = Step-MenuState -State $state -Key ([Console]::ReadKey($true)) -PageSize $jump
			} while (-not $state.Done -and [Console]::KeyAvailable)
			$keyWasPressed = $true
		}
	}
	finally {
		[Console]::Write("$escape[?25h")
		if ($isRecoded) { [Console]::OutputEncoding = $encoding }
	}

	$picked = @()
	if ($state.Text.Length -eq 0) {
		$picked = if ($state.Ticked.Count -gt 0) { @($state.Ticked | Sort-Object) }
		elseif ($state.Highlight -ge 0) { @($state.Highlight) }
		else { @() }
	}

	$answer = if ($picked.Count -gt 0) { @($Option[$picked].Text) -join ', ' } else { $state.Text }
	Write-Host -ForegroundColor $ForegroundColor "`n$Prompt$($PSStyle.Reset)$answer"

	return [PSCustomObject]@{
		Rows = @($picked)
		Text = $state.Text
	}
}
