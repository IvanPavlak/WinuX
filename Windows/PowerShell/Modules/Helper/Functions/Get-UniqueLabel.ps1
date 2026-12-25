function Get-UniqueLabel {
	<#
	.SYNOPSIS
		Numbers repeated menu labels, so that each one can be picked on its own.

	.DESCRIPTION
		Resolve-Selection returns the text of what was picked, so two rows with the same text are one
		row to it. This keeps the first and adds " #2", " #3" and so on to the ones after it.

	.PARAMETER Label
		The labels, in menu order. Case is ignored when they are compared.

	.OUTPUTS
		[string[]] As many labels as were given, in the same order, all different.

	.EXAMPLE
		Get-UniqueLabel -Label "Inbox (chrome)", "Notes (Code)", "Inbox (chrome)"
		Returns "Inbox (chrome)", "Notes (Code)" and "Inbox (chrome) #2".
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$Label
	)

	$used = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($text in $Label) {
		$unique = $text
		$number = 2
		while (-not $used.Add($unique)) {
			$unique = "$text #$number"
			$number++
		}
		$unique
	}
}
