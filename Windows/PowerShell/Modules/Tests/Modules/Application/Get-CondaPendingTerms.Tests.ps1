#Requires -Modules Pester

BeforeAll {
	. (Join-Path (Get-RepositoryPath).Modules "Application\Functions\Get-CondaPendingTerms.ps1")

	# A function named after the full path stands in for conda.exe.
	$script:CondaExe = Join-Path $TestDrive "miniconda3\Scripts\conda.exe"
	Set-Item -Path "Function:global:$script:CondaExe" -Value { if ($args[0] -eq "info") { $global:CondaInfoOutput } else { $global:CondaTermsOutput } }
}

AfterAll {
	Remove-Item -Path "Function:global:$script:CondaExe" -ErrorAction SilentlyContinue
	Remove-Variable -Name CondaTermsOutput, CondaInfoOutput -Scope Global -ErrorAction SilentlyContinue
}

Describe "Get-CondaPendingTerms" {
	BeforeEach {
		Mock Write-LogDebug { }
		$global:CondaInfoOutput = $null
	}

	It "returns only the channels that are not accepted" {
		$global:CondaTermsOutput = '{ "https://repo.example.com/a": { "tos_accepted": true }, "https://repo.example.com/b": { "tos_accepted": false }, "https://repo.example.com/c": { "tos_accepted": null } }'

		@(Get-CondaPendingTerms -CondaExe $script:CondaExe | Sort-Object) | Should -Be @("https://repo.example.com/b", "https://repo.example.com/c")
	}

	It "returns nothing for <Case>" -ForEach @(
		@{ Case = "an error as JSON"; Output = '{ "error": "failed", "message": "https://example.com" }' }
		@{ Case = "output that is not JSON"; Output = "usage: conda [-h]" }
		@{ Case = "no output"; Output = $null }
	) {
		$global:CondaTermsOutput = $Output

		@(Get-CondaPendingTerms -CondaExe $script:CondaExe).Count | Should -Be 0
	}


	It "returns a channel whose accepted terms were updated" {
		$global:CondaTermsOutput = '{ "https://repo.example.com/a": { "tos_accepted": true, "outdated": true }, "https://repo.example.com/b": { "tos_accepted": true, "outdated": false } }'

		@(Get-CondaPendingTerms -CondaExe $script:CondaExe) | Should -Be @("https://repo.example.com/a")
	}

	It "leaves out a channel conda does not use" {
		$global:CondaTermsOutput = '{ "https://repo.example.com/used": { "tos_accepted": false }, "https://repo.example.com/unused": { "tos_accepted": false } }'
		$global:CondaInfoOutput = '{ "channels": ["https://repo.example.com/used/win-64", "https://repo.example.com/used/noarch"] }'

		@(Get-CondaPendingTerms -CondaExe $script:CondaExe) | Should -Be @("https://repo.example.com/used")
	}
}
