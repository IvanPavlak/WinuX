function ConvertTo-PowerShellDataLiteral {
	<#
	.SYNOPSIS
		Writes a value as PowerShell data-file text that Import-PowerShellDataFile reads back to an
		equal value - or throws when it cannot promise that.

	.DESCRIPTION
		The writing half of a cache kept as a .psd1 file: parsing a data file is the fastest way
		PowerShell has to rebuild nested hashtables (a 150 KB configuration parses in under 10 ms),
		so a value that is expensive to compute can be stored as text and read back with
		Import-PowerShellDataFile.

		Supported: $null, booleans, strings, integers (Int32 and Int64), doubles, hashtables
		(written as @{}), and lists (written as @()). Strings are single-quoted with embedded quotes
		doubled (the typographic single quotes too, which PowerShell also reads as quotes); numbers
		use the invariant culture.

		Anything a data file cannot hold, or cannot hold without changing it, throws instead of
		being written approximately, so a caller can fall back to computing the value:
		- other types (scriptblocks, dates, custom objects, ...);
		- an ordered dictionary, which would come back as an unordered hashtable;
		- a list whose only item is itself a list, which a data file flattens (`,` is not allowed
		  there, and @(@(1, 2)) reads back as @(1, 2)).

	.PARAMETER InputObject
		The value to write.

	.OUTPUTS
		[string] - one line of data-file text.

	.EXAMPLE
		"@{ Cache = $(ConvertTo-PowerShellDataLiteral -InputObject $value) }" | Set-Content cache.psd1
		(Import-PowerShellDataFile cache.psd1).Cache equals $value.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowNull()]
		[AllowEmptyString()]
		[AllowEmptyCollection()]
		[object]$InputObject
	)

	$builder = [System.Text.StringBuilder]::new()
	$invariant = [System.Globalization.CultureInfo]::InvariantCulture

	# One recursive writer instead of recursive calls of the function itself: a function call per
	# value is what would make writing a large cache slow.
	$write = {
		param($Value)
		if ($null -eq $Value) { [void]$builder.Append('$null'); return }
		if ($Value -is [bool]) { [void]$builder.Append($(if ($Value) { '$true' } else { '$false' })); return }
		# PowerShell reads the typographic single quotes as quotes too, so they are doubled as well.
		if ($Value -is [string]) { [void]$builder.Append("'").Append(($Value -replace "['‘’‚‛]", '$0$0')).Append("'"); return }
		if ($Value -is [int] -or $Value -is [long]) { [void]$builder.Append($Value.ToString($invariant)); return }
		if ($Value -is [double]) {
			$text = $Value.ToString("R", $invariant)
			# A whole double written as 2 would read back as an integer.
			if ($text -notmatch '[.eE]') { $text += ".0" }
			[void]$builder.Append($text)
			return
		}
		if ($Value -is [System.Collections.Specialized.OrderedDictionary]) {
			throw "an ordered dictionary cannot be written to a data file without losing its order"
		}
		if ($Value -is [System.Collections.IDictionary]) {
			[void]$builder.Append('@{')
			$first = $true
			foreach ($key in $Value.Keys) {
				if (-not $first) { [void]$builder.Append(';') }
				$first = $false
				if (-not ($key -is [string])) { throw "a hashtable key of type [$($key.GetType().FullName)] cannot be written to a data file" }
				& $write $key
				[void]$builder.Append('=')
				& $write $Value[$key]
			}
			[void]$builder.Append('}')
			return
		}
		if ($Value -is [System.Collections.IList]) {
			if ($Value.Count -eq 1 -and $Value[0] -is [System.Collections.IList] -and -not ($Value[0] -is [string])) {
				throw "a list whose only item is a list cannot be written to a data file - it reads back flattened"
			}
			[void]$builder.Append('@(')
			for ($index = 0; $index -lt $Value.Count; $index++) {
				if ($index -gt 0) { [void]$builder.Append(',') }
				& $write $Value[$index]
			}
			[void]$builder.Append(')')
			return
		}
		throw "a value of type [$($Value.GetType().FullName)] cannot be written to a data file"
	}

	& $write $InputObject
	return $builder.ToString()
}
