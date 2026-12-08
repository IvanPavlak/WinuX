#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-TranscriptFileName.ps1"
}

Describe "Get-TranscriptFileName" {
	BeforeEach {
		Mock Get-Date { "20260102_030405" } -ParameterFilter { $Format }

		# A folder of its own per test, so a file of an earlier test never shifts a numbered name.
		$script:Folder = Join-Path $TestDrive ("out_" + [guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Folder -Force | Out-Null
	}

	Context "the name" {
		It "stamps the title with the time of the call" {
			Get-TranscriptFileName -Title "My Video" -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "My Video_20260102_030405.md"
		}

		It "drops the characters a file name cannot hold" {
			Get-TranscriptFileName -Title 'A\B/C:D*E?F"G<H>I|J' -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "ABCDEFGHIJ_20260102_030405.md"
		}

		It "drops control characters and collapses whitespace" {
			Get-TranscriptFileName -Title "My  Video`0   Part 1" -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "My Video Part 1_20260102_030405.md"
		}

		It "trims dots and spaces from both ends" {
			Get-TranscriptFileName -Title " ..My Video. . " -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "My Video_20260102_030405.md"
		}

		It "cuts the title to 120 characters and trims the cut end again" {
			$title = ("a" * 119) + " " + ("b" * 20)

			Get-TranscriptFileName -Title $title -Id "VIDEO_ID" -Folder $script:Folder | Should -Be (("a" * 119) + "_20260102_030405.md")
		}

		It "falls back to the id when the title has no usable character" {
			Get-TranscriptFileName -Title '???' -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "VIDEO_ID_20260102_030405.md"
			Get-TranscriptFileName -Title $null -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "VIDEO_ID_20260102_030405.md"
		}

		It "falls back to a fixed name when the id is empty too" {
			Get-TranscriptFileName -Title " . " -Id "" -Folder $script:Folder | Should -Be "transcript_20260102_030405.md"
			Get-TranscriptFileName -Folder $script:Folder | Should -Be "transcript_20260102_030405.md"
		}
	}

	Context "a taken name" {
		It "appends the first free number" {
			New-Item -ItemType File -Path (Join-Path $script:Folder "My Video_20260102_030405.md") | Out-Null
			Get-TranscriptFileName -Title "My Video" -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "My Video_20260102_030405_2.md"

			New-Item -ItemType File -Path (Join-Path $script:Folder "My Video_20260102_030405_2.md") | Out-Null
			Get-TranscriptFileName -Title "My Video" -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "My Video_20260102_030405_3.md"
		}

		It "treats a title with wildcard characters literally" {
			New-Item -ItemType File -Path (Join-Path $script:Folder "Video 1_20260102_030405.md") | Out-Null

			Get-TranscriptFileName -Title "Video [1]" -Id "VIDEO_ID" -Folder $script:Folder | Should -Be "Video [1]_20260102_030405.md"
		}

		It "creates nothing, and a folder that does not exist holds no file" {
			$missing = Join-Path $script:Folder "missing"

			Get-TranscriptFileName -Title "My Video" -Id "VIDEO_ID" -Folder $missing | Should -Be "My Video_20260102_030405.md"

			Test-Path -LiteralPath $missing | Should -BeFalse
			@(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 0
		}
	}
}
