#Requires -Modules Pester

BeforeAll {
	. (Join-Path (Get-RepositoryPath).Modules "System\Functions\Show-PackageSummary.ps1")

	function New-TestResult {
		param($App, $Outcome, $Manager = 'WinGet', $Action = 'Upgrade', $ExitCode = $null, $Reason = '')
		[pscustomobject]@{ Manager = $Manager; App = $App; Action = $Action; Outcome = $Outcome; ExitCode = $ExitCode; Reason = $Reason; Unelevated = $false }
	}
}

Describe "Show-PackageSummary" {
	BeforeEach {
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "prints nothing for an empty list" {
		Show-PackageSummary -Result @()
		Show-PackageSummary -Result $null

		Should -Invoke Write-LogTitle -Times 0
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "names a failed app with its reason and code" {
		Show-PackageSummary -Result (New-TestResult 'Some.App' 'Failed' -ExitCode -1978335212 -Reason 'No packages found')

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*Some.App*No packages found*0x8a150014*' }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "names an app winget cannot update as a warning, not a failure" {
		Show-PackageSummary -Result (New-TestResult 'Some.App' 'NotSupported' -ExitCode -1978335090)

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*Some.App*' }
		Should -Invoke Write-LogError -Times 0
	}

	It "never counts a pinned app as a problem" {
		Show-PackageSummary -Result (New-TestResult 'Some.App' 'Pinned'), (New-TestResult 'Other.App' 'Updated')

		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "counts an app once, with its last result" {
		Show-PackageSummary -Result (New-TestResult 'Some.App' 'Failed' -Action Install), (New-TestResult 'some.app' 'Updated')

		Should -Invoke Write-LogError -Times 0
		Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -like '*Updated*some.app*' }
	}

	It "keeps apps of two managers with the same name apart" {
		Show-PackageSummary -Result (New-TestResult 'tool' 'Failed'), (New-TestResult 'tool' 'Failed' -Manager Chocolatey -ExitCode 1)

		Should -Invoke Write-LogError -Times 2 -Exactly
	}
}
