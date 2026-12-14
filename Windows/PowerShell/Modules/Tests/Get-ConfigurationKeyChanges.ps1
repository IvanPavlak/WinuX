function Get-ConfigurationKeyChanges {
	<#
	.SYNOPSIS
		The top-level keys whose value differs between two versions of a PowerShell data file.

	.DESCRIPTION
		Lets Run-Tests -Changed narrow a Configuration.psd1 change to the code that reads the keys
		that changed. Both versions are parsed, never run: the parser's syntax tree gives the root
		hashtable, and a key counts as changed when it was added, removed, or the text of its value
		differs. Whitespace and comments inside a value count as a change too - over-approximating
		costs a few test files, missing a key costs a regression - but line endings do not, so a
		base read from git (LF) compares cleanly with a working-tree file checked out with CRLF.

		A version that does not parse, or whose root is not a hashtable, is an error: the caller
		cannot know what changed and runs everything.

		A plain script beside Invoke-TestSuite, for the same reason as its other helpers.

	.PARAMETER BaseText
		The data file as it was (empty when the file is new).

	.PARAMETER HeadText
		The data file as it is now (empty when the file was deleted).

	.OUTPUTS
		[pscustomobject] Keys (string[], sorted), Error (string, $null when both versions parsed).

	.EXAMPLE
		Get-ConfigurationKeyChanges -BaseText (git show "${base}:Windows/PowerShell/Configuration.psd1" | Out-String) -HeadText (Get-Content $path -Raw)
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyString()]
		[string]$BaseText,

		[Parameter(Mandatory = $true)]
		[AllowEmptyString()]
		[string]$HeadText
	)

	$readKeys = {
		param([string]$Text, [string]$Label)
		$values = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::OrdinalIgnoreCase)
		if ([string]::IsNullOrWhiteSpace($Text)) { return [pscustomobject]@{ Values = $values; Error = $null } }

		$tokens = $null
		$errors = $null
		$ast = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
		if (@($errors).Count -gt 0) { return [pscustomobject]@{ Values = $values; Error = "the $Label version does not parse: $($errors[0].Message)" } }

		$root = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $false)
		if (-not $root) { return [pscustomobject]@{ Values = $values; Error = "the $Label version holds no hashtable" } }

		foreach ($pair in $root.KeyValuePairs) {
			$key = if ($pair.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $pair.Item1.Value } else { $pair.Item1.Extent.Text }
			$values[$key] = $pair.Item2.Extent.Text
		}
		[pscustomobject]@{ Values = $values; Error = $null }
	}

	# git hands back the committed text with LF line endings while the working tree may hold CRLF:
	# only the line endings differ, so they must not make every multi-line value look changed.
	$base = & $readKeys ($BaseText -replace "`r`n", "`n") 'base'
	$head = & $readKeys ($HeadText -replace "`r`n", "`n") 'new'
	foreach ($side in @($base, $head)) {
		if ($side.Error) { return [pscustomobject]@{ Keys = [string[]]@(); Error = $side.Error } }
	}

	$changed = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
	foreach ($key in $base.Values.Keys) {
		if (-not $head.Values.ContainsKey($key) -or $head.Values[$key] -cne $base.Values[$key]) { [void]$changed.Add($key) }
	}
	foreach ($key in $head.Values.Keys) {
		if (-not $base.Values.ContainsKey($key)) { [void]$changed.Add($key) }
	}

	[pscustomobject]@{ Keys = [string[]]@($changed); Error = $null }
}
