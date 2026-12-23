#Requires -Modules Pester

BeforeAll {
	$AppFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
	. "$AppFunctionsPath\Start-MicrosoftActivationScripts.ps1"
}

Describe "Start-MicrosoftActivationScripts" {
	BeforeEach {
		Mock Write-Host { }
		Mock Resolve-Selection { 'No' }
		Mock cscript { 'The machine is permanently activated.' }
		Mock Get-ItemProperty {
			[PSCustomObject]@{ 'Excel.Application.16' = 'dummy' }
		}
	}

	It "returns early without prompt when Windows is activated and Office is installed" {
		Start-MicrosoftActivationScripts

		Should -Invoke Resolve-Selection -Times 0
	}

	It "prompts and exits when Override is set and selection resolves to No" {
		Start-MicrosoftActivationScripts -Override

		Should -Invoke Resolve-Selection -Times 1 -Exactly
	}

	It "returns the answer with -AskOnly, and Enter as No" {
		Mock cscript { 'not activated' }
		Mock Resolve-Selection { 'Yes' }
		(Start-MicrosoftActivationScripts -AskOnly).Selection | Should -Be 'Yes'

		Mock Resolve-Selection { $null }
		(Start-MicrosoftActivationScripts -AskOnly).Selection | Should -Be 'No'
	}

	It "prints nothing with -AskOnly when there is nothing to ask" {
		Mock Write-LogTitle { }
		Mock Write-LogWarning { }

		Start-MicrosoftActivationScripts -AskOnly | Should -BeNullOrEmpty

		Should -Invoke Write-LogTitle -Times 0 -Exactly
		Should -Invoke Write-LogWarning -Times 0 -Exactly
		Should -Invoke Resolve-Selection -Times 0 -Exactly
	}
}
