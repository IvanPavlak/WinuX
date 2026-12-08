#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-TranscriptStats.ps1"
}

Describe "Get-TranscriptStats" {
	Context "the word count" {
		It "counts the words of the text, not the headings or the empty lines" {
			$lines = @("## Intro to it all", "", "Hello there. Good to see you.", "", "## Later", "", "Later   words.")

			Get-TranscriptStats -Lines $lines | Should -Be "8 words"
		}

		It "says one word for one" {
			Get-TranscriptStats -Lines @("Hello.") | Should -Be "1 word"
		}

		It "counts nothing for no lines" {
			Get-TranscriptStats -Lines $null | Should -Be "0 words"
			Get-TranscriptStats -Lines @() | Should -Be "0 words"
			Get-TranscriptStats | Should -Be "0 words"
		}
	}

	Context "the length of the video" {
		It "adds minutes and seconds below an hour" {
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 785 | Should -Be "2 words, 13:05"
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 59 | Should -Be "2 words, 0:59"
		}

		It "adds hours from an hour on" {
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 3600 | Should -Be "2 words, 1:00:00"
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 37230 | Should -Be "2 words, 10:20:30"
		}

		It "drops fractions of a second" {
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 785.9 | Should -Be "2 words, 13:05"
		}

		It "leaves the length out when it is zero or less than a second" {
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 0 | Should -Be "2 words"
			Get-TranscriptStats -Lines @("a b") -DurationSeconds 0.4 | Should -Be "2 words"
		}
	}
}
