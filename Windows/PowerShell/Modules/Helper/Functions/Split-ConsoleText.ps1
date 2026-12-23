function Split-ConsoleText {
	<#
	.SYNOPSIS
		Splits text into the rows it takes up on a console of a given width.

	.DESCRIPTION
		Wraps the way a terminal does: at the last cell, not at a word. Double-width characters
		count as two cells, a tab runs to the next multiple of eight, a line break starts a new
		row and color sequences are dropped. The number of rows returned is the height of the
		text on screen, and the first row is the text clipped to one line. Used to paint menus.

	.PARAMETER Text
		The text to split. An empty text is one empty row.

	.PARAMETER Width
		The number of cells in a row.

	.OUTPUTS
		[string[]]

	.EXAMPLE
		@(Split-ConsoleText -Text $prompt -Width ([Console]::WindowWidth)).Count
		The number of screen rows the prompt covers.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyString()]
		[string]$Text,

		[Parameter(Mandatory = $true)]
		[ValidateRange(2, [int]::MaxValue)]
		[int]$Width
	)

	$rows = [System.Collections.Generic.List[string]]::new()

	foreach ($line in ($Text -replace '\e\[[0-9;]*m' -split '\r?\n')) {
		if ($line.Length -le $Width -and $line -notmatch '[^\x20-\x7E]') {
			$rows.Add($line)
			continue
		}

		$row = [System.Text.StringBuilder]::new()
		$used = 0
		foreach ($character in $line.ToCharArray()) {
			$piece = [string]$character
			$cells = 1
			if ($character -eq "`t") {
				$cells = [Math]::Min(8 - $used % 8, $Width)
				$piece = ' ' * $cells
			}
			elseif ([int]$character -gt 0x7E) {
				try { $cells = $Host.UI.RawUI.LengthInBufferCells($piece) } catch { $cells = 1 }
			}

			if ($used + $cells -gt $Width) {
				$rows.Add($row.ToString())
				[void]$row.Clear()
				$used = 0
			}
			[void]$row.Append($piece)
			$used += $cells
		}
		$rows.Add($row.ToString())
	}

	return $rows.ToArray()
}
