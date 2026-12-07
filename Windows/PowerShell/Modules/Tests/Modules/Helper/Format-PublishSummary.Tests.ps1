#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Format-PublishSummary.ps1"
}

Describe "Format-PublishSummary" {
	BeforeEach {
		$script:Results = @(
			[pscustomobject]@{ Profile = "my-client-test"; Api = "OK"; Ui = "OK"; Status = "OK"; Package = "C:\Out\my-client-test-package"; Message = "" }
			[pscustomobject]@{ Profile = "my-client-prod"; Api = "OK"; Ui = "Skipped"; Status = "Partial"; Package = "C:\Out\my-client-prod-package"; Message = "" }
			[pscustomobject]@{ Profile = "x"; Api = "Failed"; Ui = "-"; Status = "Failed"; Package = ""; Message = "dotnet publish exited with code 1" }
		)
	}

	It "Should return a header row and one row per result" {
		$rows = @(Format-PublishSummary -Results $script:Results)

		$rows.Count | Should -Be 4
		$rows[0].Style | Should -Be "Title"
	}

	It "Should style OK as Success, Partial as Warning and Failed as Error" {
		$rows = @(Format-PublishSummary -Results $script:Results)

		@($rows[1..3].Style) | Should -Be @("Success", "Warning", "Error")
	}

	It "Should align the columns across rows" {
		$rows = @(Format-PublishSummary -Results $script:Results)

		$apiColumn = $rows[0].Text.IndexOf("[Api]")
		$apiColumn | Should -BeGreaterThan 0
		$rows[1].Text.Substring($apiColumn, 2) | Should -Be "OK"
		$rows[3].Text.Substring($apiColumn, 6) | Should -Be "Failed"
	}

	It "Should bracket the header names and indent every row by two spaces" {
		$rows = @(Format-PublishSummary -Results $script:Results)

		$rows[0].Text | Should -Match '^  \[Profile\]\s+\[Api\]\s+\[Ui\]\s+\[Status\]\s+\[Package\]$'
		$rows[1].Text | Should -Match '^  my-client-test '
	}

	It "Should return only the header for no results" {
		$rows = @(Format-PublishSummary -Results @())

		$rows.Count | Should -Be 1
		$rows[0].Style | Should -Be "Title"
	}
}
