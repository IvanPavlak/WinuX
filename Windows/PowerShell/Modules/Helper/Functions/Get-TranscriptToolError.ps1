function Get-TranscriptToolError {
	<#
	.SYNOPSIS
		Picks the caption tool's own error out of its output.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript. The caption tool (yt-dlp) reports a failure as a
		line that starts with "ERROR:" among its progress and warning lines. Returns the last
		such line of -Output, or -Default when there is none (the tool failed without saying
		why, or wrote nothing at all).

		-Output is the captured output of one call, standard error included (2>&1): strings
		and error records are both read as text.

	.PARAMETER Output
		The captured output of the caption tool. $null and empty give -Default.

	.PARAMETER Default
		What to return when the output holds no "ERROR:" line.

	.EXAMPLE
		$toolOutput = & yt-dlp --skip-download --write-info-json -o $base $Url 2>&1
		Get-TranscriptToolError -Output $toolOutput -Default "yt-dlp exited $LASTEXITCODE"
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$Output,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$Default
	)

	$reason = @($Output | ForEach-Object { [string]$_ } | Where-Object { $_ -match '^ERROR:' }) | Select-Object -Last 1
	if ($reason) { return $reason }

	return $Default
}
