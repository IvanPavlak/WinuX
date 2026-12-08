function Get-TranscriptStats {
	<#
	.SYNOPSIS
		Sums a transcript up in a few words: its word count and the length of the video.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript, for the line that reports the saved file. Returns
		"<n> words" ("1 word" for one), followed by ", <length>" when -DurationSeconds is more
		than zero: m:ss below an hour, h:mm:ss from an hour on. Fractions of a second are
		dropped.

		The words are those of the text alone: empty lines and chapter headings (lines that
		start with "## ") are not counted, so the transcript body is what to pass, not the
		header.

	.PARAMETER Lines
		The body lines of the transcript (ConvertTo-TranscriptText). $null and empty count as
		no words.

	.PARAMETER DurationSeconds
		The length of the video in seconds, `duration` of the metadata. Zero, the default,
		leaves the length out.

	.EXAMPLE
		Get-TranscriptStats -Lines $body -DurationSeconds 785
		# 2394 words, 13:05
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$Lines,

		[Parameter()]
		[ValidateRange(0, [double]::MaxValue)]
		[double]$DurationSeconds = 0
	)

	$words = 0
	foreach ($line in $Lines) {
		if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith('## ')) { continue }
		$words += @($line -split '\s+' | Where-Object { $_ }).Count
	}

	$text = if ($words -eq 1) { "1 word" } else { "$words words" }

	$seconds = [long][math]::Floor($DurationSeconds)
	if ($seconds -gt 0) {
		$hours = [math]::Floor($seconds / 3600)
		$minutes = [math]::Floor(($seconds % 3600) / 60)
		$rest = $seconds % 60
		$length = if ($hours -gt 0) { "{0}:{1:00}:{2:00}" -f $hours, $minutes, $rest } else { "{0}:{1:00}" -f $minutes, $rest }
		$text = "$text, $length"
	}

	return $text
}
