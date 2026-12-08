#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Get-TranscriptSettings.ps1"
}

Describe "Get-TranscriptSettings" {
	Context "defaults" {
		It "returns the built-in values when the section is absent" {
			$settings = Get-TranscriptSettings -Site "Youtube" -Configuration @{}

			$settings.OutputRoot | Should -Be ""
			$settings.Language | Should -Be "en"
			$settings.IncludeHeader | Should -BeTrue
			$settings.ParagraphGapSeconds | Should -Be 2
			$settings.ParagraphMaxWords | Should -Be 120
		}

		It "returns exactly the five settings, never a site block" {
			$configuration = @{ Transcript = @{ Language = "de"; YouTube = @{ Language = "fr" }; Unknown = "x" } }

			$settings = Get-TranscriptSettings -Configuration $configuration

			@($settings.Keys | Sort-Object) | Should -Be @("IncludeHeader", "Language", "OutputRoot", "ParagraphGapSeconds", "ParagraphMaxWords")
		}
	}

	Context "layering" {
		BeforeEach {
			$script:Configuration = @{
				Transcript = @{
					OutputRoot        = "Transcripts"
					Language          = "de"
					ParagraphMaxWords = 90
					YouTube           = @{ Language = "fr"; IncludeHeader = $false }
					Vimeo             = @{ Language = "it" }
				}
			}
		}

		It "lets the top-level keys win over the built-in values" {
			$settings = Get-TranscriptSettings -Configuration $script:Configuration

			$settings.OutputRoot | Should -Be "Transcripts"
			$settings.Language | Should -Be "de"
			$settings.ParagraphMaxWords | Should -Be 90
			$settings.ParagraphGapSeconds | Should -Be 2
		}

		It "lets the matching site block win over the top-level keys, whatever the letter case" {
			$settings = Get-TranscriptSettings -Site "Youtube" -Configuration $script:Configuration

			$settings.Language | Should -Be "fr"
			$settings.IncludeHeader | Should -BeFalse
			$settings.OutputRoot | Should -Be "Transcripts"
		}

		It "ignores the blocks of other sites" {
			$settings = Get-TranscriptSettings -Site "Dailymotion" -Configuration $script:Configuration

			$settings.Language | Should -Be "de"
			$settings.IncludeHeader | Should -BeTrue
		}

		It "ignores a null value instead of clearing the setting" {
			$settings = Get-TranscriptSettings -Site "Youtube" -Configuration @{ Transcript = @{ Language = $null; YouTube = @{ ParagraphMaxWords = $null } } }

			$settings.Language | Should -Be "en"
			$settings.ParagraphMaxWords | Should -Be 120
		}

		It "keeps the top-level value when the site block holds an empty one" {
			$settings = Get-TranscriptSettings -Site "Youtube" -Configuration @{ Transcript = @{ OutputRoot = "Transcripts"; Language = "de"; YouTube = @{ OutputRoot = ""; Language = " " } } }

			$settings.OutputRoot | Should -Be "Transcripts"
			$settings.Language | Should -Be "de"
		}
	}

	Context "validation" {
		It "throws on a non-boolean IncludeHeader" {
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ IncludeHeader = "yes" } } } | Should -Throw "*IncludeHeader*"
		}

		It "throws on an empty Language" {
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ Language = " " } } } | Should -Throw "*Language*"
		}

		It "throws on a negative ParagraphGapSeconds and accepts 0" {
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ ParagraphGapSeconds = -1 } } } | Should -Throw "*ParagraphGapSeconds*"
			(Get-TranscriptSettings -Configuration @{ Transcript = @{ ParagraphGapSeconds = 0 } }).ParagraphGapSeconds | Should -Be 0
		}

		It "throws on a ParagraphMaxWords below 1 and on values above the converter's ranges" {
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ ParagraphMaxWords = 0 } } } | Should -Throw "*ParagraphMaxWords*"
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ ParagraphMaxWords = 100001 } } } | Should -Throw "*ParagraphMaxWords*"
			{ Get-TranscriptSettings -Configuration @{ Transcript = @{ ParagraphGapSeconds = 3601 } } } | Should -Throw "*ParagraphGapSeconds*"
		}

		It "throws on a bad value that only a site block sets" {
			{ Get-TranscriptSettings -Site "youtube" -Configuration @{ Transcript = @{ YouTube = @{ ParagraphMaxWords = "many" } } } } | Should -Throw "*ParagraphMaxWords*"
		}
	}
}
