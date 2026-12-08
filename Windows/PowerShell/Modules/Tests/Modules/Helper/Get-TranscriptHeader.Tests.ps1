#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-TranscriptHeader.ps1"
}

Describe "Get-TranscriptHeader" {
	It "writes the title, the channel, the link, the video id and the upload date" {
		$info = @{ title = "My Video"; channel = "My Channel"; webpage_url = "https://video.example/watch?v=VIDEO_ID"; id = "VIDEO_ID"; upload_date = "20260102" }

		Get-TranscriptHeader -Info $info -Url "https://video.example/short" | Should -Be @(
			"# My Video", "",
			"- Channel: My Channel",
			"- URL: https://video.example/watch?v=VIDEO_ID",
			"- Video ID: VIDEO_ID",
			"- Uploaded: 2026-01-02", ""
		)
	}

	It "leaves out what the metadata does not have, and falls back to the given link" {
		Get-TranscriptHeader -Info @{ title = "My Video" } -Url "https://video.example/short" | Should -Be @(
			"# My Video", "",
			"- URL: https://video.example/short", ""
		)
	}

	It "leaves out an upload date that is not eight digits" {
		foreach ($date in "2026-01-02", "202601", "unknown", "") {
			$header = Get-TranscriptHeader -Info @{ title = "My Video"; id = "VIDEO_ID"; upload_date = $date } -Url "https://video.example/short"

			$header -join "|" | Should -Not -BeLike "*Uploaded*"
			$header[-2] | Should -Be "- Video ID: VIDEO_ID"
		}
	}

	It "always ends with one empty line" {
		$header = @(Get-TranscriptHeader -Info @{ title = "My Video"; upload_date = "20260102" } -Url "https://video.example/short")

		$header[-1] | Should -Be ""
		$header[-2] | Should -Be "- Uploaded: 2026-01-02"
	}
}
