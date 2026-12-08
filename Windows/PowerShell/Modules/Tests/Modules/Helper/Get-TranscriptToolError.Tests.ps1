#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-TranscriptToolError.ps1"
}

Describe "Get-TranscriptToolError" {
	It "returns the tool's error line" {
		$output = @("[site] VIDEO_ID: Downloading webpage", "ERROR: [site] VIDEO_ID: This video is unavailable")

		Get-TranscriptToolError -Output $output -Default "fallback" | Should -Be "ERROR: [site] VIDEO_ID: This video is unavailable"
	}

	It "returns the last error line when there are several" {
		$output = @("ERROR: first", "WARNING: something", "ERROR: second", "[site] done")

		Get-TranscriptToolError -Output $output -Default "fallback" | Should -Be "ERROR: second"
	}

	It "reads an error record as its text" {
		$record = [System.Management.Automation.ErrorRecord]::new([System.Exception]::new("ERROR: HTTP Error 429: Too Many Requests"), "NativeCommandError", "NotSpecified", $null)

		Get-TranscriptToolError -Output @("[site] VIDEO_ID: Downloading subtitles", $record) -Default "fallback" | Should -Be "ERROR: HTTP Error 429: Too Many Requests"
	}

	It "ignores a line that only mentions an error" {
		$output = @("WARNING: ERROR: not at the start", "[site] no ERROR: here")

		Get-TranscriptToolError -Output $output -Default "fallback" | Should -Be "fallback"
	}

	It "returns the default for no output at all" {
		Get-TranscriptToolError -Output $null -Default "fallback" | Should -Be "fallback"
		Get-TranscriptToolError -Output @() -Default "fallback" | Should -Be "fallback"
		Get-TranscriptToolError -Default "fallback" | Should -Be "fallback"
	}
}
