function ConvertTo-TranscriptText {
	<#
	.SYNOPSIS
		Turns json3 caption events into readable Markdown lines.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript. Takes the `events` of a json3 caption file (parsed
		with ConvertFrom-Json -AsHashtable) and returns the transcript body as lines: paragraphs
		separated by one empty line, with a "## <title>" heading where a chapter starts.

		A new paragraph starts:
		- where a chapter starts (the heading is written only for a chapter that has text),
		- after a pause in speech of -ParagraphGapSeconds or more (0 turns the pause rule off),
		- where the captions mark a change of speaker (a word that starts with ">>", which is
		  removed from the text),
		- once the paragraph holds -ParagraphMaxWords words: at the next sentence end (. ? !),
		  or after one and a half times that many words when no sentence end comes.

		Both caption shapes are read. Automatic captions carry one word per segment with its own
		offset, so the pause is measured between words. Manual captions carry a whole line per
		event, so the pause is measured from the end of one line to the start of the next. Line
		breaks inside a caption become spaces, and events without text are skipped.

	.PARAMETER Events
		The `events` array of the json3 file. $null or empty gives no lines.

	.PARAMETER Chapters
		The `chapters` array of the video metadata (`start_time` in seconds, `title`). Optional.

	.PARAMETER ParagraphGapSeconds
		The pause, in seconds, that ends a paragraph. 0 turns the rule off.

	.PARAMETER ParagraphMaxWords
		The number of words after which a paragraph ends at the next sentence end.

	.EXAMPLE
		$lines = ConvertTo-TranscriptText -Events $captions.events -Chapters $info.chapters
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$Events,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$Chapters,

		[Parameter()]
		[ValidateRange(0, 3600)]
		[double]$ParagraphGapSeconds = 2,

		[Parameter()]
		[ValidateRange(1, 100000)]
		[int]$ParagraphMaxWords = 120
	)

	$lines = [System.Collections.Generic.List[string]]::new()
	$paragraph = [System.Collections.Generic.List[string]]::new()

	$chapterList = @($Chapters | Where-Object { $_ -is [System.Collections.IDictionary] -and $null -ne $_['start_time'] } | Sort-Object { [double]$_['start_time'] })
	$chapterIndex = -1

	$gapMs = $ParagraphGapSeconds * 1000
	$hardCap = [int][Math]::Ceiling($ParagraphMaxWords * 1.5)
	$lastSpeechMs = $null
	$heading = $null

	foreach ($captionEvent in @($Events)) {
		if ($captionEvent -isnot [System.Collections.IDictionary]) { continue }

		$segments = @($captionEvent['segs'] | Where-Object { $_ -is [System.Collections.IDictionary] })
		if ($segments.Count -eq 0) { continue }

		$startMs = [double]$captionEvent['tStartMs']
		$wordTimed = @($segments | Where-Object { $null -ne $_['tOffsetMs'] }).Count -gt 0
		$lastWordMs = $null

		foreach ($segment in $segments) {
			$timeMs = $startMs + [double]$segment['tOffsetMs']

			foreach ($word in @(([string]$segment['utf8']) -split '\s+' | Where-Object { $_ })) {
				$breakBefore = $false

				if ($word.StartsWith('>>')) {
					$breakBefore = $true
					$word = $word.TrimStart('>')
				}

				if ($gapMs -gt 0 -and $null -ne $lastSpeechMs -and ($timeMs - $lastSpeechMs) -ge $gapMs) { $breakBefore = $true }

				while (($chapterIndex + 1) -lt $chapterList.Count -and ($timeMs / 1000) -ge [double]$chapterList[$chapterIndex + 1]['start_time']) {
					$chapterIndex++
					$heading = ([string]$chapterList[$chapterIndex]['title']).Trim()
					$breakBefore = $true
				}

				if ($breakBefore -and $paragraph.Count -gt 0) {
					if ($lines.Count -gt 0) { $lines.Add('') }
					$lines.Add($paragraph -join ' ')
					$paragraph.Clear()
				}

				$lastSpeechMs = $timeMs
				$lastWordMs = $timeMs

				if (-not $word) { continue }

				if ($heading) {
					if ($lines.Count -gt 0) { $lines.Add('') }
					$lines.Add("## $heading")
					$heading = $null
				}

				$paragraph.Add($word)

				$atSentenceEnd = $word -match '[.?!]["'')\]]*$'
				if (($paragraph.Count -ge $ParagraphMaxWords -and $atSentenceEnd) -or $paragraph.Count -ge $hardCap) {
					if ($lines.Count -gt 0) { $lines.Add('') }
					$lines.Add($paragraph -join ' ')
					$paragraph.Clear()
				}
			}
		}

		# A line of manual captions is spoken until the event ends; a word-timed event ends with
		# its last word (its duration overlaps the next event's).
		if (-not $wordTimed -and $null -ne $lastWordMs) {
			$lastSpeechMs = $startMs + [double]$captionEvent['dDurationMs']
		}
	}

	if ($paragraph.Count -gt 0) {
		if ($lines.Count -gt 0) { $lines.Add('') }
		$lines.Add($paragraph -join ' ')
	}

	return $lines.ToArray()
}
