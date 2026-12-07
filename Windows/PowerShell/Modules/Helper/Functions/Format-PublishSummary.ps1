function Format-PublishSummary {
	<#
	.SYNOPSIS
		Formats Publish-Project's per-profile results as aligned table rows.

	.DESCRIPTION
		Pure helper of Publish-Project. Takes the result records of a run (Profile, Api, Ui,
		Status, Package) and returns one [PSCustomObject] per line - a header line first - with
		Text (the padded row) and Style (Title for the header, Success for an OK profile, Warning
		for a partial one, Error for a failed one), ready for Write-LogSegments.

	.PARAMETER Results
		The per-profile result records.

	.EXAMPLE
		Format-PublishSummary -Results $results | ForEach-Object { Write-LogSegments @(@{ Text = $_.Text; Style = $_.Style }) -NoLeadingNewline }
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyCollection()]
		[object[]]$Results
	)

	$columns = @("Profile", "Api", "Ui", "Status", "Package")
	$indent = "  "
	$widths = @{}
	foreach ($column in $columns) {
		$widths[$column] = "[$column]".Length
		foreach ($result in $Results) {
			$length = ([string]$result.$column).Length
			if ($length -gt $widths[$column]) { $widths[$column] = $length }
		}
	}

	$header = ($columns | ForEach-Object { "[$_]".PadRight($widths[$_]) }) -join "  "
	[pscustomobject]@{ Text = ($indent + $header).TrimEnd(); Style = "Title" }

	foreach ($result in $Results) {
		$text = $indent + (($columns | ForEach-Object { ([string]$result.$_).PadRight($widths[$_]) }) -join "  ")
		$style = switch ([string]$result.Status) {
			"OK" { "Success" }
			"Partial" { "Warning" }
			default { "Error" }
		}
		[pscustomobject]@{ Text = $text.TrimEnd(); Style = $style }
	}
}
