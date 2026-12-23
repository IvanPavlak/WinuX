function Resolve-MenuAnswer {
	<#
	.SYNOPSIS
		Finds the menu options a typed answer names.

	.DESCRIPTION
		An answer is a number or a name, or several separated by spaces or commas. An answer that
		holds a separator is first tried whole, so an option with a space in its name can be
		typed. Names match in any case. Each option is returned once, in the order it was named.

	.PARAMETER Text
		The typed answer.

	.PARAMETER OptionList
		The options of a flat menu. The matching strings are returned.

	.PARAMETER LookupMap
		The lookup of a hierarchical menu, built by ProcessGroupRecursive: index paths and names
		to lookup entries. The matching entries are returned, and OptionList is ignored.

	.OUTPUTS
		[PSCustomObject] - Picked (the options) and Invalid (the parts that name none).

	.EXAMPLE
		(Resolve-MenuAnswer -Text "1, gamma" -OptionList @("Alpha", "Beta", "Gamma")).Picked
		Returns Alpha and Gamma.
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyString()]
		[string]$Text,

		[Parameter(Mandatory = $false)]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$OptionList = @(),

		[Parameter(Mandatory = $false)]
		[hashtable]$LookupMap
	)

	$picked = [System.Collections.Generic.List[object]]::new()
	$invalid = [System.Collections.Generic.List[string]]::new()
	$seen = [System.Collections.Generic.HashSet[string]]::new()

	$whole = $Text.Trim()
	$parts = @($whole -split '[\s,]+' | Where-Object { $_ })
	if ($parts.Count -gt 1) {
		$isName = if ($LookupMap) { $LookupMap.ContainsKey($whole) } else { $OptionList -contains $whole }
		if ($isName) { $parts = @($whole) }
	}

	foreach ($part in $parts) {
		if ($LookupMap) {
			if (-not $LookupMap.ContainsKey($part)) { $invalid.Add($part) }
			elseif ($seen.Add($LookupMap[$part].Path)) { $picked.Add($LookupMap[$part]) }
			continue
		}

		$index = -1
		if ($part -match '^\d{1,9}$' -and [int]$part -ge 1 -and [int]$part -le $OptionList.Count) {
			$index = [int]$part - 1
		}
		else {
			$index = [array]::IndexOf($OptionList, $part)
			for ($i = 0; $index -lt 0 -and $i -lt $OptionList.Count; $i++) {
				if ($OptionList[$i] -eq $part) { $index = $i }
			}
		}

		if ($index -lt 0) { $invalid.Add($part) }
		elseif ($seen.Add("$index")) { $picked.Add($OptionList[$index]) }
	}

	return [PSCustomObject]@{
		Picked  = $picked.ToArray()
		Invalid = $invalid.ToArray()
	}
}
