function Get-VideoTranscript {
	<#
	.SYNOPSIS
		Writes the transcript of a video to a Markdown file, or prints it.

	.DESCRIPTION
		Fetches the captions of the video at -Url with yt-dlp and turns them into readable
		Markdown: a header (title, channel, link, video id, upload date: Get-TranscriptHeader),
		a "## <chapter>" heading where the video has chapters, and the text joined into
		paragraphs (ConvertTo-TranscriptText).

		By default the transcript is written to "<title>_<yyyyMMdd>_<HHmmss>.md" in the folder
		Transcript.OutputRoot names (the Desktop when empty). An existing file is never
		overwritten (Get-TranscriptFileName). The run is reported on the console like every
		other command: a title, the video and caption track being fetched, and the path of the
		saved file with its word count and the length of the video (Get-TranscriptStats).
		Nothing is output unless -PassThru asks for the path of the file. -Copy also puts the
		transcript on the clipboard, and -Open opens the saved file in its default app.

		With -Print the transcript lines are the output instead, no file is written and nothing
		else is reported, so it can be piped: `Get-VideoTranscript <url> -Print | Set-Clipboard`.

		Captions: a manual track in the language is preferred; the automatic track is used only
		in the video's own language, never one of the site's machine translations
		(Resolve-TranscriptTrack). When the language has no track, nothing is written and the
		error names the video's own language and the languages that have manual captions.

		Settings come from the Transcript section of the configuration, where a block named
		after the site overrides the top-level values for that site (Get-TranscriptSettings).
		-Language and -NoHeader win over the configuration for one call.

		Any site yt-dlp supports works as long as it offers captions in the json3 format. One
		video per call: a link into a playlist gives that one video. Called without -Url, the
		command asks for the link (Custom-ReadHost). When the clipboard holds a link, that link
		is offered as the default and Enter takes it; otherwise an empty answer is an error. Needs yt-dlp on PATH and
		stops with the install command when it is missing. A failure writes an error and
		returns nothing.

	.PARAMETER Url
		The link of the video. Asked for when it is left out.

	.PARAMETER Language
		The caption language code (for example "en"). Defaults to Transcript.Language.

	.PARAMETER Print
		Output the transcript lines instead of writing a file.

	.PARAMETER NoHeader
		Leave the header (title, channel, link) out, whatever Transcript.IncludeHeader says.

	.PARAMETER PassThru
		Output the path of the saved file as well. Ignored with -Print, which writes no file.

	.PARAMETER Copy
		Put the transcript on the clipboard as well, with -Print too.

	.PARAMETER Open
		Open the saved file in its default app, started without this console
		(Start-ProcessDetached) so the app logs nothing into the terminal. Ignored with -Print,
		which writes no file.

	.EXAMPLE
		Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID
		# Writes "<title>_<stamp>.md" to the Desktop and reports where it was saved

	.EXAMPLE
		Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Print -NoHeader | Set-Clipboard
		# Puts the text alone on the clipboard, no file

	.EXAMPLE
		Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Language de
		# The German captions

	.EXAMPLE
		Get-VideoTranscript
		# Asks for the link (Enter takes a link on the clipboard), then writes the file

	.EXAMPLE
		Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Copy -Open
		# Writes the file, puts the text on the clipboard and opens the file

	.EXAMPLE
		$file = Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -PassThru
		# The path of the saved file, for a script
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Position = 0)]
		[string]$Url,

		[Parameter()]
		[string]$Language,

		[Parameter()]
		[switch]$Print,

		[Parameter()]
		[switch]$NoHeader,

		[Parameter()]
		[switch]$PassThru,

		[Parameter()]
		[switch]$Copy,

		[Parameter()]
		[switch]$Open
	)

	# -Print leaves the console to the transcript: no title, no progress.
	if (-not $Print) { Write-LogTitle "Video Transcript" }

	if (-not (Get-Command -Name yt-dlp -ErrorAction SilentlyContinue)) {
		Write-LogError "yt-dlp is not installed => winget install yt-dlp.yt-dlp"
		return
	}

	if ([string]::IsNullOrWhiteSpace($Url)) {
		# A link on the clipboard is the usual case: it is offered, and Enter takes it.
		$offered = ([string](Get-Clipboard -Raw -ErrorAction SilentlyContinue)).Trim()
		if ($offered -notmatch '^https?://\S+$') { $offered = '' }

		$prompt = if ($offered) { "Enter the video link (default: $offered): " } else { "Enter the video link: " }
		$Url = [string](Custom-ReadHost -PromptMessage $prompt)
		if ([string]::IsNullOrWhiteSpace($Url)) { $Url = $offered }
		if ([string]::IsNullOrWhiteSpace($Url)) {
			Write-LogError "No video link given"
			return
		}
	}
	$Url = $Url.Trim()

	$workFolder = Join-Path ([System.IO.Path]::GetTempPath()) ("transcript_" + [guid]::NewGuid().ToString('N'))
	$base = Join-Path $workFolder "video"

	try {
		New-Item -ItemType Directory -Path $workFolder -Force | Out-Null

		# Call 1: the metadata alone. It names the site, which decides the settings.
		$toolOutput = & yt-dlp --skip-download --no-playlist --write-info-json -o $base $Url 2>&1
		$infoFile = "$base.info.json"

		if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $infoFile)) {
			$reason = Get-TranscriptToolError -Output $toolOutput -Default "yt-dlp exited $LASTEXITCODE"
			Write-LogError "Could not read the video [$Url] => $reason"
			return
		}

		$info = Get-Content -LiteralPath $infoFile -Raw | ConvertFrom-Json -AsHashtable

		$settings = Get-TranscriptSettings -Site ([string]$info['extractor_key'])
		$wantedLanguage = if ($PSBoundParameters.ContainsKey('Language') -and -not [string]::IsNullOrWhiteSpace($Language)) { $Language.Trim() } else { $settings.Language }

		$track = Resolve-TranscriptTrack -Info $info -Language $wantedLanguage

		if ($null -eq $track) {
			$original = if ($info['language']) { [string]$info['language'] } else { "unknown" }
			$manual = if ($info['subtitles'] -is [System.Collections.IDictionary]) { @($info['subtitles'].Keys | Where-Object { $_ -ne 'live_chat' } | Sort-Object) } else { @() }
			$manualText = if ($manual.Count -gt 0) { $manual -join ', ' } else { "none" }
			Write-LogError "No [$wantedLanguage] captions for [$($info['title'])] => video language [$original], manual captions [$manualText]; pick one with -Language"
			return
		}

		if (-not $track.HasJson3) {
			Write-LogError "The caption format of [$($info['extractor_key'])] is not supported yet => only json3 captions can be read"
			return
		}

		if (-not $Print) {
			$trackKind = if ($track.Automatic) { "automatic" } else { "manual" }
			Write-LogStep "Fetching [$($info['title'])] ($($track.Key), $trackKind captions)"
		}

		# Call 2: the captions alone, from the metadata already on disk.
		$trackSwitch = if ($track.Automatic) { '--write-auto-subs' } else { '--write-subs' }
		$toolOutput = & yt-dlp --load-info-json $infoFile --skip-download $trackSwitch --sub-langs ([regex]::Escape($track.Key)) --sub-format json3 -o $base 2>&1
		$captionFile = "$base.$($track.Key).json3"

		# yt-dlp exits 0 when it found no captions, so the file is the proof.
		if (-not (Test-Path -LiteralPath $captionFile)) {
			$reason = Get-TranscriptToolError -Output $toolOutput -Default "yt-dlp wrote no caption file"
			Write-LogError "Could not fetch the [$($track.Key)] captions of [$($info['title'])] => $reason"
			return
		}

		$captions = Get-Content -LiteralPath $captionFile -Raw | ConvertFrom-Json -AsHashtable

		$textParams = @{
			Events              = @($captions['events'])
			Chapters            = @($info['chapters'])
			ParagraphGapSeconds = $settings.ParagraphGapSeconds
			ParagraphMaxWords   = $settings.ParagraphMaxWords
		}
		$body = @(ConvertTo-TranscriptText @textParams)

		if ($body.Count -eq 0) {
			Write-LogError "The [$($track.Key)] captions of [$($info['title'])] hold no text"
			return
		}

		$lines = [System.Collections.Generic.List[string]]::new()

		if ($settings.IncludeHeader -and -not $NoHeader) {
			$lines.AddRange([string[]]@(Get-TranscriptHeader -Info $info -Url $Url))
		}

		$lines.AddRange([string[]]$body)

		if ($Copy) { Set-Clipboard -Value $lines.ToArray() }

		if ($Print) { return $lines.ToArray() }

		# Same rule as RepositoryUpdate.ArchiveRoot: Combine returns the root alone when it is
		# absolute, and the Desktop alone when it is empty.
		$outputFolder = [System.IO.Path]::Combine([Environment]::GetFolderPath('Desktop'), $settings.OutputRoot)
		New-Item -ItemType Directory -Path $outputFolder -Force | Out-Null

		$outputFile = Join-Path $outputFolder (Get-TranscriptFileName -Title ([string]$info['title']) -Id ([string]$info['id']) -Folder $outputFolder)

		Set-Content -LiteralPath $outputFile -Value $lines -Encoding utf8

		$duration = 0.0
		if (-not [double]::TryParse([string]$info['duration'], [System.Globalization.NumberStyles]::Float, [cultureinfo]::InvariantCulture, [ref]$duration) -or $duration -lt 0) { $duration = 0.0 }

		Write-LogSuccess "Saved [$outputFile] ($(Get-TranscriptStats -Lines $body -DurationSeconds $duration))"
		if ($Copy) { Write-LogSuccess "Copied to the clipboard" }

		if ($Open) {
			# Through Explorer and detached: an app started from this shell (an editor, as the
			# default app of .md files) would write its own startup log into this console.
			$explorer = Join-Path $env:SystemRoot "explorer.exe"
			$null = Start-ProcessDetached -FilePath $explorer -ArgumentList "`"$outputFile`"" -Fallback @{ FilePath = $outputFile }
		}

		if ($PassThru) { return $outputFile }
	}
	catch {
		Write-LogError "Get-VideoTranscript failed: $($_.Exception.Message)" -Exception $_
	}
	finally {
		if (Test-Path -LiteralPath $workFolder) {
			Remove-Item -LiteralPath $workFolder -Recurse -Force -ErrorAction SilentlyContinue
		}
	}
}
