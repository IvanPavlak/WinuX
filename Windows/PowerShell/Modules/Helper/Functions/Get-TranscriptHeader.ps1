function Get-TranscriptHeader {
	<#
	.SYNOPSIS
		Builds the header lines of a transcript from the video metadata.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript. Returns the lines a transcript starts with: the
		title as a "# " heading, an empty line, a list that says where the text came from, and
		a closing empty line. The list holds, in this order and each only when the metadata
		has it:

		- Channel  : `channel`.
		- URL      : `webpage_url`, else -Url. Always present.
		- Video ID : `id`.
		- Uploaded : `upload_date` (yyyyMMdd in the metadata) written as yyyy-MM-dd. A date in
		             any other shape is left out.

	.PARAMETER Info
		The parsed video metadata (ConvertFrom-Json -AsHashtable).

	.PARAMETER Url
		The link the command was called with, used when the metadata names none.

	.EXAMPLE
		Get-TranscriptHeader -Info $info -Url $Url
		# "# My Video", "", "- Channel: My Channel", "- URL: https://...", "- Video ID: VIDEO_ID", "- Uploaded: 2026-01-02", ""
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[System.Collections.IDictionary]$Info,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyString()]
		[string]$Url
	)

	$lines = [System.Collections.Generic.List[string]]::new()

	$lines.Add("# $($Info['title'])")
	$lines.Add('')
	if ($Info['channel']) { $lines.Add("- Channel: $($Info['channel'])") }
	$lines.Add("- URL: $(if ($Info['webpage_url']) { $Info['webpage_url'] } else { $Url })")
	if ($Info['id']) { $lines.Add("- Video ID: $($Info['id'])") }

	$uploaded = [string]$Info['upload_date']
	if ($uploaded -match '^(\d{4})(\d{2})(\d{2})$') { $lines.Add("- Uploaded: $($Matches[1])-$($Matches[2])-$($Matches[3])") }

	$lines.Add('')

	return $lines.ToArray()
}
