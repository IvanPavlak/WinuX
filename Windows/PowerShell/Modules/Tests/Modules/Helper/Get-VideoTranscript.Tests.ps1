#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Get-TranscriptSettings.ps1"
	. "$FunctionsPath\Resolve-TranscriptTrack.ps1"
	. "$FunctionsPath\ConvertTo-TranscriptText.ps1"
	. "$FunctionsPath\Get-TranscriptFileName.ps1"
	. "$FunctionsPath\Get-TranscriptHeader.ps1"
	. "$FunctionsPath\Get-TranscriptStats.ps1"
	. "$FunctionsPath\Get-TranscriptToolError.ps1"
	. "$FunctionsPath\Get-VideoTranscript.ps1"

	# yt-dlp is an external binary absent on CI runners; stub it so Mock can attach
	# (no-op where yt-dlp is installed). No test ever reaches the real tool or the network.
	if (-not (Get-Command yt-dlp -ErrorAction SilentlyContinue)) {
		function yt-dlp { }
	}

	if (-not (Get-Command Write-LogError -ErrorAction SilentlyContinue)) {
		function Write-LogError { param([string]$Message, $Exception) }
	}

	# The tool check lives in the Application module and has its own tests; a stand-in here
	# lets Mock attach without loading it.
	if (-not (Get-Command Confirm-ExternalTool -ErrorAction SilentlyContinue)) {
		function Confirm-ExternalTool { param([string[]]$Name, [switch]$PassThru) }
	}
	if (-not (Get-Command Custom-ReadHost -ErrorAction SilentlyContinue)) {
		function Custom-ReadHost { param([string]$PromptMessage) }
	}
	if (-not (Get-Command Start-ProcessDetached -ErrorAction SilentlyContinue)) {
		function Start-ProcessDetached { param([string]$FilePath, [string[]]$ArgumentList, [hashtable]$Fallback) }
	}
	if (-not (Get-Command Write-LogTitle -ErrorAction SilentlyContinue)) {
		function Write-LogTitle { param([string]$Message) }
	}
	if (-not (Get-Command Write-LogStep -ErrorAction SilentlyContinue)) {
		function Write-LogStep { param([string]$Message) }
	}
	if (-not (Get-Command Write-LogSuccess -ErrorAction SilentlyContinue)) {
		function Write-LogSuccess { param([string]$Message) }
	}
}

Describe "Get-VideoTranscript" {
	BeforeEach {
		$script:Info = @{
			id                 = "VIDEO_ID"
			title              = "My Video: Part 1/2?"
			channel            = "My Channel"
			webpage_url        = "https://video.example/watch?v=VIDEO_ID"
			extractor_key      = "Youtube"
			language           = "en"
			chapters           = @(@{ start_time = 0; end_time = 60; title = "Intro" })
			subtitles          = @{}
			automatic_captions = @{ en = @(@{ ext = "json3" }); de = @(@{ ext = "json3" }) }
		}
		$script:Captions = @{
			events = @(
				@{ tStartMs = 1000; dDurationMs = 1000; segs = @(@{ utf8 = "Hello there." }) }
				@{ tStartMs = 2000; dDurationMs = 1000; segs = @(@{ utf8 = "Good to see you." }) }
			)
		}
		$script:InfoExitCode = 0
		$script:InfoOutput = @()
		$script:InfoWrittenOnFailure = $false
		$script:WriteCaptions = $true
		$script:Calls = [System.Collections.Generic.List[object]]::new()

		# The stand-in does what the real tool does: it writes the files next to the -o base. It
		# writes them without Set-Content, so a test can mock that command for the transcript alone.
		Mock yt-dlp {
			$script:Calls.Add(@($args))
			$base = $args[[array]::IndexOf($args, '-o') + 1]

			if ($args -contains '--write-info-json') {
				$global:LASTEXITCODE = $script:InfoExitCode
				if ($script:InfoExitCode -eq 0 -or $script:InfoWrittenOnFailure) { [System.IO.File]::WriteAllText("$base.info.json", ($script:Info | ConvertTo-Json -Depth 10)) }
				return $script:InfoOutput
			}

			$global:LASTEXITCODE = 0
			if ($script:WriteCaptions) {
				# --sub-langs is a regular expression to the real tool, which names the file after
				# the track it matched: the stand-in reads the escaped key back the same way.
				$key = [regex]::Unescape($args[[array]::IndexOf($args, '--sub-langs') + 1])
				[System.IO.File]::WriteAllText("$base.$key.json3", ($script:Captions | ConvertTo-Json -Depth 10))
			}
		}
		Mock Write-LogError { }
		Mock Confirm-ExternalTool { }
		Mock Write-LogTitle { }
		Mock Custom-ReadHost { throw "the link was given: nothing may be asked" }

		# The real clipboard and the default app of .md files are never touched.
		$script:Clipboard = $null
		Mock Get-Clipboard { $script:Clipboard }
		Mock Set-Clipboard { }
		Mock Start-ProcessDetached { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Get-Date { "20260102_030405" } -ParameterFilter { $Format }

		# A folder of its own per test: TestDrive keeps the files of earlier tests of the block,
		# and a leftover would shift the numbered names and hide a file that should not exist.
		$script:Output = Join-Path $TestDrive ("out_" + [guid]::NewGuid().ToString('N'))
		$script:SavedConfiguration = $global:Configuration
		$global:Configuration = @{ Transcript = @{ OutputRoot = $script:Output } }

		$script:Url = "https://video.example/watch?v=VIDEO_ID"
		$script:WorkFoldersBefore = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter "transcript_*").Count
	}

	AfterEach {
		$global:Configuration = $script:SavedConfiguration

		# Every outcome, failures included, leaves no working folder behind.
		@(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Directory -Filter "transcript_*").Count | Should -Be $script:WorkFoldersBefore
	}

	Context "writing the file" {
		It "writes the transcript to the output folder and outputs nothing" {
			Get-VideoTranscript $script:Url | Should -BeNullOrEmpty

			@(Get-ChildItem -LiteralPath $script:Output -File).Name | Should -Be @("My Video Part 12_20260102_030405.md")
		}

		It "reports the run: a title, the video with its track, and where the file was saved" {
			Get-VideoTranscript $script:Url

			$expected = Join-Path $script:Output "My Video Part 12_20260102_030405.md"
			Should -Invoke Write-LogTitle -Times 1 -Exactly -ParameterFilter { $Message -eq "Video Transcript" }
			Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -eq "Fetching [My Video: Part 1/2?] (en, automatic captions)" }
			Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -eq "Saved [$expected] (6 words)" }
		}

		It "adds the length of the video to the saved line when the metadata has it" {
			$script:Info.duration = 785.4

			Get-VideoTranscript $script:Url

			Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -like "Saved ``[*``] (6 words, 13:05)" }
		}

		It "puts the transcript on the clipboard with -Copy and says so" {
			Get-VideoTranscript $script:Url -Copy

			Should -Invoke Set-Clipboard -Times 1 -Exactly -ParameterFilter { $Value[0] -eq "# My Video: Part 1/2?" -and $Value[-1] -eq "Hello there. Good to see you." }
			Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -eq "Copied to the clipboard" }
		}

		It "opens the saved file with -Open, and only then: through Explorer, without this console" {
			Get-VideoTranscript $script:Url
			Should -Invoke Start-ProcessDetached -Times 0 -Exactly
			Should -Invoke Set-Clipboard -Times 0 -Exactly

			$file = Get-VideoTranscript $script:Url -Open -PassThru
			Should -Invoke Start-ProcessDetached -Times 1 -Exactly -ParameterFilter {
				$FilePath -eq (Join-Path $env:SystemRoot "explorer.exe") -and $ArgumentList.Count -eq 1 -and $ArgumentList[0] -eq "`"$file`"" -and $Fallback.FilePath -eq $file
			}
		}

		It "names a manual track as manual" {
			$script:Info.subtitles = @{ 'en-US' = @(@{ ext = "json3" }) }

			Get-VideoTranscript $script:Url

			Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -like "*(en-US, manual captions)" }
		}

		It "outputs the path, and only the path, with -PassThru" {
			$result = Get-VideoTranscript $script:Url -PassThru

			$expected = Join-Path $script:Output "My Video Part 12_20260102_030405.md"
			$result | Should -Be $expected
			Get-Content -LiteralPath $expected | Should -Be @(
				"# My Video: Part 1/2?", "",
				"- Channel: My Channel",
				"- URL: https://video.example/watch?v=VIDEO_ID",
				"- Video ID: VIDEO_ID", "",
				"## Intro", "",
				"Hello there. Good to see you."
			)
		}

		It "writes to the Desktop when OutputRoot is empty, and below it when OutputRoot is relative" {
			# Nothing is created on the real Desktop: the folder and the file are only asserted.
			# The working folder is still made (a mocked command never reaches the real one); the
			# output folder and the transcript are not.
			Mock New-Item { if ($Path -like "*transcript_*") { [System.IO.Directory]::CreateDirectory([string]$Path) | Out-Null } }
			Mock Set-Content { }
			$desktop = [Environment]::GetFolderPath('Desktop')

			$global:Configuration.Transcript.OutputRoot = ""
			Get-VideoTranscript $script:Url -PassThru | Should -Be (Join-Path $desktop "My Video Part 12_20260102_030405.md")
			Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -eq $desktop }

			$global:Configuration.Transcript.OutputRoot = "Transcripts"
			$expected = [System.IO.Path]::Combine($desktop, "Transcripts", "My Video Part 12_20260102_030405.md")
			Get-VideoTranscript $script:Url -PassThru | Should -Be $expected
			Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -eq (Join-Path $desktop "Transcripts") }
			Should -Invoke Set-Content -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $expected }
		}

		It "never overwrites: a second run in the same second gets a numbered name" {
			$first = Get-VideoTranscript $script:Url -PassThru
			$second = Get-VideoTranscript $script:Url -PassThru
			$third = Get-VideoTranscript $script:Url -PassThru

			$second | Should -Not -Be $first
			(Split-Path $second -Leaf) | Should -Be "My Video Part 12_20260102_030405_2.md"
			(Split-Path $third -Leaf) | Should -Be "My Video Part 12_20260102_030405_3.md"
		}

		It "names the file after the video id when the title has no usable character" {
			$script:Info.title = '???'

			(Split-Path (Get-VideoTranscript $script:Url -PassThru) -Leaf) | Should -Be "VIDEO_ID_20260102_030405.md"
		}
	}

	Context "no link given" {
		It "asks for the link and carries on with the answer, trimmed" {
			Mock Custom-ReadHost { "  $($script:Url)  " }

			@(Get-VideoTranscript -Print)[-1] | Should -Be "Hello there. Good to see you."

			Should -Invoke Custom-ReadHost -Times 1 -Exactly -ParameterFilter { $PromptMessage -eq "Enter the video link: " }
			$script:Calls[0][-1] | Should -Be $script:Url
		}

		It "offers a link on the clipboard as the default, and Enter takes it" {
			$script:Clipboard = "  $($script:Url)`r`n"
			Mock Custom-ReadHost { "" }

			@(Get-VideoTranscript -Print)[-1] | Should -Be "Hello there. Good to see you."

			Should -Invoke Custom-ReadHost -Times 1 -Exactly -ParameterFilter { $PromptMessage -eq "Enter the video link (default: $($script:Url)): " }
			$script:Calls[0][-1] | Should -Be $script:Url
		}

		It "takes a typed link over the one on the clipboard" {
			$script:Clipboard = "https://video.example/watch?v=OTHER"
			Mock Custom-ReadHost { $script:Url }

			Get-VideoTranscript -Print | Out-Null

			$script:Calls[0][-1] | Should -Be $script:Url
		}

		It "offers nothing when the clipboard holds something else than one link" {
			foreach ($content in "some text", "see https://video.example/watch?v=VIDEO_ID", "https://a.example/1`nhttps://a.example/2") {
				$script:Clipboard = $content
				Mock Custom-ReadHost { "" }

				Get-VideoTranscript -PassThru | Should -BeNullOrEmpty
			}

			Should -Invoke Custom-ReadHost -Times 3 -Exactly -ParameterFilter { $PromptMessage -eq "Enter the video link: " }
			Should -Invoke yt-dlp -Times 0 -Exactly
		}

		It "stops on an empty answer without calling the tool" {
			Mock Custom-ReadHost { "  " }

			Get-VideoTranscript -PassThru | Should -BeNullOrEmpty

			Should -Invoke yt-dlp -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -eq "No video link given" }
		}

		It "does not ask for the link when the tool check fails" {
			# The real check stops the pipeline, which no test can observe: a plain error stands in.
			Mock Confirm-ExternalTool { throw "tool check stopped the command" }

			{ Get-VideoTranscript } | Should -Throw "tool check stopped the command"

			Should -Invoke Custom-ReadHost -Times 0 -Exactly
		}
	}

	Context "-Print" {
		It "outputs the lines and writes no file" {
			$lines = @(Get-VideoTranscript $script:Url -Print)

			$lines[0] | Should -Be "# My Video: Part 1/2?"
			$lines[-1] | Should -Be "Hello there. Good to see you."
			Test-Path -LiteralPath $script:Output | Should -BeFalse
		}

		It "copies as well with -Copy, and opens nothing with -Open" {
			@(Get-VideoTranscript $script:Url -Print -Copy -Open)[-1] | Should -Be "Hello there. Good to see you."

			Should -Invoke Set-Clipboard -Times 1 -Exactly -ParameterFilter { $Value[-1] -eq "Hello there. Good to see you." }
			Should -Invoke Start-ProcessDetached -Times 0 -Exactly
			Should -Invoke Write-LogSuccess -Times 0 -Exactly
		}

		It "reports nothing beside the transcript, with or without -PassThru" {
			@(Get-VideoTranscript $script:Url -Print -PassThru)[-1] | Should -Be "Hello there. Good to see you."

			Should -Invoke Write-LogTitle -Times 0 -Exactly
			Should -Invoke Write-LogStep -Times 0 -Exactly
			Should -Invoke Write-LogSuccess -Times 0 -Exactly
			Test-Path -LiteralPath $script:Output | Should -BeFalse
		}

		It "leaves the header out with -NoHeader" {
			@(Get-VideoTranscript $script:Url -Print -NoHeader) | Should -Be @("## Intro", "", "Hello there. Good to see you.")
		}

		It "leaves the header out when IncludeHeader is false" {
			$global:Configuration.Transcript.IncludeHeader = $false

			@(Get-VideoTranscript $script:Url -Print)[0] | Should -Be "## Intro"
		}
	}

	Context "the caption track" {
		It "asks for the automatic track of the video's own language" {
			Get-VideoTranscript $script:Url -Print | Out-Null

			$script:Calls.Count | Should -Be 2
			$script:Calls[0] | Should -Contain '--no-playlist'
			$script:Calls[1] | Should -Contain '--write-auto-subs'
			$script:Calls[1] | Should -Contain '--load-info-json'
			$script:Calls[1][[array]::IndexOf($script:Calls[1], '--sub-langs') + 1] | Should -Be "en"
		}

		It "asks for the manual track when there is one" {
			$script:Info.subtitles = @{ 'en-US' = @(@{ ext = "json3" }) }

			Get-VideoTranscript $script:Url -Print | Out-Null

			$script:Calls[1] | Should -Contain '--write-subs'
			$script:Calls[1][[array]::IndexOf($script:Calls[1], '--sub-langs') + 1] | Should -Be "en-US"
		}

		It "asks for a track whose code holds a regex character as a literal" {
			$script:Info.subtitles = @{ 'en-x.y' = @(@{ ext = "json3" }) }

			@(Get-VideoTranscript $script:Url -Print -NoHeader)[-1] | Should -Be "Hello there. Good to see you."

			$script:Calls[1][[array]::IndexOf($script:Calls[1], '--sub-langs') + 1] | Should -Be 'en-x\.y'
		}

		It "refuses a machine translation and fetches nothing" {
			Get-VideoTranscript $script:Url -Print -Language de | Should -BeNullOrEmpty

			$script:Calls.Count | Should -Be 1
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*No ``[de``] captions*" -and $Message -like "*``[en``]*" }
		}

		It "takes the language of the site block over the top-level one, and -Language over both" {
			$script:Info.subtitles = @{ de = @(@{ ext = "json3" }); fr = @(@{ ext = "json3" }) }
			$global:Configuration.Transcript.Language = "en"
			$global:Configuration.Transcript.YouTube = @{ Language = "de" }

			Get-VideoTranscript $script:Url -Print | Out-Null
			Get-VideoTranscript $script:Url -Print -Language fr | Out-Null

			$script:Calls[1][[array]::IndexOf($script:Calls[1], '--sub-langs') + 1] | Should -Be "de"
			$script:Calls[3][[array]::IndexOf($script:Calls[3], '--sub-langs') + 1] | Should -Be "fr"
		}

		It "reports a site whose captions are not json3" {
			$script:Info.automatic_captions = @{ en = @(@{ ext = "vtt" }) }

			Get-VideoTranscript $script:Url -PassThru | Should -BeNullOrEmpty

			$script:Calls.Count | Should -Be 1
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*not supported yet*" }
		}
	}

	Context "failures" {
		It "asks for yt-dlp and stops without running it when the tool check fails" {
			# The real check stops the pipeline, which no test can observe: a plain error stands in.
			Mock Confirm-ExternalTool { throw "tool check stopped the command" }

			{ Get-VideoTranscript $script:Url -PassThru } | Should -Throw "tool check stopped the command"

			Should -Invoke Confirm-ExternalTool -Times 1 -Exactly -ParameterFilter { @($Name).Count -eq 1 -and $Name[0] -eq "yt-dlp" }
			Should -Invoke yt-dlp -Times 0 -Exactly
			Test-Path -LiteralPath $script:Output | Should -BeFalse
			Should -Invoke Write-LogSuccess -Times 0 -Exactly
		}

		It "reports the tool's own error when the video cannot be read" {
			$script:InfoExitCode = 1
			$script:InfoOutput = @("[site] VIDEO_ID: Downloading webpage", "ERROR: [site] VIDEO_ID: This video is unavailable")

			Get-VideoTranscript $script:Url -PassThru | Should -BeNullOrEmpty

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*This video is unavailable*" }
			Test-Path -LiteralPath $script:Output | Should -BeFalse
		}

		It "stops on a failed metadata call even when a metadata file was written" {
			$script:InfoExitCode = 1
			$script:InfoWrittenOnFailure = $true

			Get-VideoTranscript $script:Url -PassThru | Should -BeNullOrEmpty

			$script:Calls.Count | Should -Be 1
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Could not read the video*" }
		}

		It "treats a missing caption file as a failure even though the tool exited 0" {
			$script:WriteCaptions = $false

			Get-VideoTranscript $script:Url -PassThru | Should -BeNullOrEmpty

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Could not fetch*" }
			Test-Path -LiteralPath $script:Output | Should -BeFalse
		}

		It "reports captions that hold no text and writes nothing" {
			$script:Captions = @{ events = @(@{ tStartMs = 0; dDurationMs = 1000; segs = @(@{ utf8 = "`n" }) }) }

			Get-VideoTranscript $script:Url -PassThru | Should -BeNullOrEmpty

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*hold no text*" }
		}

		It "reports a bad setting instead of throwing" {
			$global:Configuration.Transcript.ParagraphMaxWords = 0

			{ Get-VideoTranscript $script:Url } | Should -Not -Throw
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*ParagraphMaxWords*" }
		}
	}
}
