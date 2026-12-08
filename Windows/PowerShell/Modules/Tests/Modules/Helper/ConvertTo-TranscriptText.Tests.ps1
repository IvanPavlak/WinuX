#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\ConvertTo-TranscriptText.ps1"

	# One manual-caption event: a whole line, no word offsets.
	function New-TestCaptionLine {
		param([double]$StartMs, [double]$DurationMs, [string]$Text)
		@{ tStartMs = $StartMs; dDurationMs = $DurationMs; segs = @(@{ utf8 = $Text }) }
	}

	# One automatic-caption event: one word per segment, each with its offset from the start.
	function New-TestCaptionWords {
		param([double]$StartMs, [string[]]$Words, [double]$StepMs = 200)
		$segments = for ($index = 0; $index -lt $Words.Count; $index++) {
			if ($index -eq 0) { @{ utf8 = $Words[$index] } } else { @{ utf8 = " $($Words[$index])"; tOffsetMs = $index * $StepMs } }
		}
		@{ tStartMs = $StartMs; dDurationMs = 9000; segs = @($segments) }
	}
}

Describe "ConvertTo-TranscriptText" {
	Context "plain text" {
		It "returns nothing for no events" {
			@(ConvertTo-TranscriptText -Events @()).Count | Should -Be 0
			@(ConvertTo-TranscriptText -Events $null).Count | Should -Be 0
		}

		It "joins manual caption lines into one paragraph and turns inner line breaks into spaces" {
			$events = @(
				(New-TestCaptionLine 0 1000 "Hello there,`nfriend")
				(New-TestCaptionLine 1000 1000 "and welcome.")
			)

			$lines = @(ConvertTo-TranscriptText -Events $events)

			$lines | Should -Be @("Hello there, friend and welcome.")
		}

		It "skips events without text: the window event and the lone line breaks of automatic captions" {
			$events = @(
				@{ tStartMs = 0; dDurationMs = 5000; id = 1 }
				(New-TestCaptionWords 0 @("one", "two"))
				@{ tStartMs = 400; dDurationMs = 100; aAppend = 1; segs = @(@{ utf8 = "`n" }) }
				(New-TestCaptionWords 500 @("three"))
			)

			@(ConvertTo-TranscriptText -Events $events) | Should -Be @("one two three")
		}
	}

	Context "pauses" {
		It "starts a paragraph after a pause between manual lines, measured from the end of the line" {
			$events = @(
				(New-TestCaptionLine 0 3000 "A long line.")
				(New-TestCaptionLine 3100 1000 "Right after it.")
				(New-TestCaptionLine 6200 1000 "After a pause.")
			)

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphGapSeconds 2)

			$lines | Should -Be @("A long line. Right after it.", "", "After a pause.")
		}

		It "measures the pause between words in automatic captions, whose events overlap" {
			$events = @(
				(New-TestCaptionWords 0 @("first", "words"))
				(New-TestCaptionWords 500 @("go", "on"))
				(New-TestCaptionWords 5000 @("later", "words"))
			)

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphGapSeconds 2)

			$lines | Should -Be @("first words go on", "", "later words")
		}

		It "never splits on a pause when the gap is 0" {
			$events = @(
				(New-TestCaptionLine 0 1000 "One.")
				(New-TestCaptionLine 60000 1000 "Two.")
			)

			@(ConvertTo-TranscriptText -Events $events -ParagraphGapSeconds 0) | Should -Be @("One. Two.")
		}
	}

	Context "the word cap" {
		It "ends the paragraph at the first sentence end after the cap" {
			$events = @(New-TestCaptionWords 0 @("a", "b.", "c", "d", "e.", "f", "g."))

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphMaxWords 3 -ParagraphGapSeconds 0)

			$lines | Should -Be @("a b. c d e.", "", "f g.")
		}

		It "cuts hard at one and a half times the cap when no sentence ends" {
			$events = @(New-TestCaptionWords 0 @("a", "b", "c", "d", "e", "f", "g", "h"))

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphMaxWords 4 -ParagraphGapSeconds 0)

			$lines | Should -Be @("a b c d e f", "", "g h")
		}

		# The cap is 4 and the hard cut comes at 6 words, so only the sentence-end rule can end the
		# paragraph at its fifth word.
		It "counts a sentence end followed by a closing quote" {
			$events = @(New-TestCaptionWords 0 @("then", "he", "just", "said", '"no."', "and", "left", "us"))

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphMaxWords 4 -ParagraphGapSeconds 0)

			$lines | Should -Be @('then he just said "no."', "", "and left us")
		}

		It "counts <Name> as a sentence end" -ForEach @(
			@{ Name = "a question mark"; Word = "e?" }
			@{ Name = "an exclamation mark"; Word = "e!" }
			@{ Name = "a mark inside a closing bracket"; Word = "e!)" }
		) {
			$events = @(New-TestCaptionWords 0 @("a", "b", "c", "d", $Word, "f", "g", "h"))

			$lines = @(ConvertTo-TranscriptText -Events $events -ParagraphMaxWords 4 -ParagraphGapSeconds 0)

			$lines | Should -Be @("a b c d $Word", "", "f g h")
		}
	}

	Context "speaker changes" {
		It "starts a paragraph at a speaker marker and removes the marker" {
			$events = @(
				(New-TestCaptionLine 0 1000 ">> How are you?")
				(New-TestCaptionLine 1000 1000 ">>Fine, thanks.")
			)

			$lines = @(ConvertTo-TranscriptText -Events $events)

			$lines | Should -Be @("How are you?", "", "Fine, thanks.")
		}
	}

	Context "chapters" {
		BeforeEach {
			$script:Chapters = @(
				@{ start_time = 0; end_time = 10; title = "Intro" }
				@{ start_time = 10; end_time = 20; title = "Quiet part" }
				@{ start_time = 20; end_time = 30; title = "Main part" }
			)
		}

		It "writes a heading where a chapter starts and skips a chapter without text" {
			$events = @(
				(New-TestCaptionLine 1000 1000 "Welcome.")
				(New-TestCaptionLine 2000 1000 "Still the intro.")
				(New-TestCaptionLine 21000 1000 "The main thing.")
			)

			$lines = @(ConvertTo-TranscriptText -Events $events -Chapters $script:Chapters -ParagraphGapSeconds 0)

			$lines | Should -Be @("## Intro", "", "Welcome. Still the intro.", "", "## Main part", "", "The main thing.")
		}

		It "sorts chapters by their start and works without any" {
			$events = @((New-TestCaptionLine 25000 1000 "Late words."))
			$reversed = @($script:Chapters[2], $script:Chapters[0])

			@(ConvertTo-TranscriptText -Events $events -Chapters $reversed)[0] | Should -Be "## Main part"
			@(ConvertTo-TranscriptText -Events $events -Chapters $null) | Should -Be @("Late words.")
		}
	}
}
