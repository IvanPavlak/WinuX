#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Select-PublishProfiles.ps1"
}

Describe "Select-PublishProfiles" {
	BeforeEach {
		Mock Write-LogSuccess { }
		Mock Resolve-Selection { if ($InputObject) { $InputObject } else { @("my-client-prod", "my-client-test") } }
	}

	It "Should take the only profile without a menu" {
		Select-PublishProfiles -Available @("my-client-test") | Should -Be "my-client-test"

		Should -Invoke Resolve-Selection -Times 0 -Exactly
	}

	It "Should offer a multi-select menu for several profiles" {
		$selected = Select-PublishProfiles -Available @("my-client-prod", "my-client-test")

		$selected | Should -Be @("my-client-prod", "my-client-test")
		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { $AllowMultipleSelections -and -not $InputObject }
	}

	It "Should pass the requested profiles to Resolve-Selection to validate" {
		$selected = Select-PublishProfiles -Available @("my-client-prod", "my-client-test") -Requested @("my-client-test")

		$selected | Should -Be "my-client-test"
		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { $InputObject -contains "my-client-test" }
	}

	It "Should validate a requested profile even when only one is available" {
		$null = Select-PublishProfiles -Available @("my-client-test") -Requested @("my-client-test")

		Should -Invoke Resolve-Selection -Times 1 -Exactly
	}

	It "Should return the requested profiles as-is when none are discovered" {
		Select-PublishProfiles -Available @() -Requested @("my-client-test", "my-client-prod") | Should -Be @("my-client-test", "my-client-prod")

		Should -Invoke Resolve-Selection -Times 0 -Exactly
	}

	It "Should remove duplicates and blanks from the selection" {
		Mock Resolve-Selection { @("my-client-test", "", "my-client-test") }

		Select-PublishProfiles -Available @("my-client-prod", "my-client-test") | Should -Be "my-client-test"
	}

	It "Should return nothing when the menu is cancelled" {
		Mock Resolve-Selection { $null }

		@(Select-PublishProfiles -Available @("my-client-prod", "my-client-test")).Count | Should -Be 0
	}
}
