#Requires -Modules Pester

BeforeAll {
	$script:Suite = Join-Path (Get-RepositoryPath).Modules 'Tests\Invoke-TestSuite.ps1'
}

# A real worker process over one throwaway test file.
Describe "Invoke-TestSuite worker" -Tag 'Integration' {
	It "exits <Expected> for a file whose test data <Case>" -ForEach @(
		@{ Case = 'Pester can report'; Value = 'plain'; Expected = 0; Files = 1 }
		@{ Case = 'breaks the report, so no result comes back'; Value = '`e[32m'; Expected = 2; Files = 0 }
	) {
		$folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $folder | Out-Null
		$testFile = Join-Path $folder 'Sample.Tests.ps1'
		Set-Content -LiteralPath $testFile -Value "Describe 'sample' { It 'passes' -ForEach @(@{ Value = ""$Value"" }) { 1 | Should -Be 1 } }"
		Set-Content -LiteralPath (Join-Path $folder 'files.txt') -Value $testFile
		$summary = Join-Path $folder 'summary.json'

		& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File $script:Suite -Worker -FileListPath (Join-Path $folder 'files.txt') -ResultXmlPath (Join-Path $folder 'result.xml') -SummaryJsonPath $summary *> $null

		$LASTEXITCODE | Should -Be $Expected
		@((Get-Content -LiteralPath $summary -Raw | ConvertFrom-Json).containers).Count | Should -Be $Files
	}
}
