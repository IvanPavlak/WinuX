#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Resolve-TranscriptTrack.ps1"

	$script:Json3 = @(@{ ext = "json3" }, @{ ext = "vtt" })
	$script:VttOnly = @(@{ ext = "vtt" })
}

Describe "Resolve-TranscriptTrack" {
	Context "manual captions" {
		It "picks the exact language" {
			$info = @{ language = "en"; subtitles = @{ en = $script:Json3; de = $script:Json3 }; automatic_captions = @{ en = $script:Json3 } }

			$track = Resolve-TranscriptTrack -Info $info -Language "de"

			$track.Key | Should -Be "de"
			$track.Automatic | Should -BeFalse
			$track.HasJson3 | Should -BeTrue
		}

		It "falls back to a regional track of the language" {
			$info = @{ subtitles = @{ 'en-US' = $script:Json3; 'de' = $script:Json3 } }

			(Resolve-TranscriptTrack -Info $info -Language "en").Key | Should -Be "en-US"
		}

		It "does not take another language that merely starts with the same letters" {
			$info = @{ subtitles = @{ 'eng' = $script:Json3 } }

			Resolve-TranscriptTrack -Info $info -Language "en" | Should -BeNullOrEmpty
		}

		It "never picks the live chat track" {
			$info = @{ subtitles = @{ live_chat = $script:Json3 } }

			Resolve-TranscriptTrack -Info $info -Language "live_chat" | Should -BeNullOrEmpty
		}

		It "wins over the automatic track of the same language" {
			$info = @{ language = "en"; subtitles = @{ en = $script:Json3 }; automatic_captions = @{ en = $script:Json3 } }

			(Resolve-TranscriptTrack -Info $info -Language "en").Automatic | Should -BeFalse
		}
	}

	Context "automatic captions" {
		It "picks the automatic track in the video's own language" {
			$info = @{ language = "en"; subtitles = @{}; automatic_captions = @{ en = $script:Json3; de = $script:Json3 } }

			$track = Resolve-TranscriptTrack -Info $info -Language "en"

			$track.Key | Should -Be "en"
			$track.Automatic | Should -BeTrue
		}

		It "matches a regional video language by its base code" {
			$info = @{ language = "en-US"; automatic_captions = @{ en = $script:Json3 } }

			(Resolve-TranscriptTrack -Info $info -Language "en").Key | Should -Be "en"
		}

		It "prefers the -orig track over the plain code, which can be a translation of a regional original" {
			$info = @{ language = "en-US"; automatic_captions = @{ en = $script:Json3; 'en-orig' = $script:Json3; de = $script:Json3 } }

			(Resolve-TranscriptTrack -Info $info -Language "en").Key | Should -Be "en-orig"
			(Resolve-TranscriptTrack -Info $info -Language "en-US").Key | Should -Be "en-orig"
		}

		It "refuses a machine translation into another language" {
			$info = @{ language = "en"; subtitles = @{}; automatic_captions = @{ en = $script:Json3; de = $script:Json3 } }

			Resolve-TranscriptTrack -Info $info -Language "de" | Should -BeNullOrEmpty
		}

		It "takes the -orig track when the video language is unknown" {
			$info = @{ language = $null; automatic_captions = @{ 'de-orig' = $script:Json3; de = $script:Json3; en = $script:Json3 } }

			(Resolve-TranscriptTrack -Info $info -Language "de").Key | Should -Be "de-orig"
		}

		It "accepts no automatic track when the video language is unknown and there is no -orig track" {
			$info = @{ language = $null; automatic_captions = @{ en = $script:Json3; de = $script:Json3 } }

			Resolve-TranscriptTrack -Info $info -Language "en" | Should -BeNullOrEmpty
		}
	}

	Context "edge cases" {
		It "returns nothing for a video without captions" {
			Resolve-TranscriptTrack -Info @{ language = "en" } -Language "en" | Should -BeNullOrEmpty
			Resolve-TranscriptTrack -Info $null -Language "en" | Should -BeNullOrEmpty
		}

		It "reports a track that is not offered as json3" {
			$info = @{ subtitles = @{ en = $script:VttOnly } }

			$track = Resolve-TranscriptTrack -Info $info -Language "en"

			$track.Key | Should -Be "en"
			$track.HasJson3 | Should -BeFalse
		}
	}
}
