#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Resolve-PublishUiBuild.ps1"
}

Describe "Resolve-PublishUiBuild" {
	It "Should return a plain string template as-is" {
		Resolve-PublishUiBuild -UiBuild "npm run build:{Profile}" -Profile "my-client-test" | Should -Be "npm run build:{Profile}"
	}

	It "Should return null for <Case>" -ForEach @(
		@{ Case = "null"; Value = $null }
		@{ Case = "an empty string"; Value = "" }
		@{ Case = "whitespace"; Value = "  " }
	) {
		Resolve-PublishUiBuild -UiBuild $Value -Profile "my-client-test" | Should -BeNullOrEmpty
	}

	Context "Per-profile hashtable" {
		BeforeEach {
			$script:UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }
		}

		It "Should return the profile's own command" {
			Resolve-PublishUiBuild -UiBuild $script:UiBuild -Profile "my-client-prod" | Should -Be "npm run build:prod"
		}

		It "Should fall back to Default for another profile" {
			Resolve-PublishUiBuild -UiBuild $script:UiBuild -Profile "my-client-test" | Should -Be "npm run build -- --mode {Profile}"
		}

		It "Should fall back to Default when the profile's own command is blank" {
			$script:UiBuild["my-client-prod"] = " "

			Resolve-PublishUiBuild -UiBuild $script:UiBuild -Profile "my-client-prod" | Should -Be "npm run build -- --mode {Profile}"
		}

		It "Should return null when neither the profile nor Default is set" {
			Resolve-PublishUiBuild -UiBuild @{ "my-client-prod" = "npm run build:prod" } -Profile "my-client-test" | Should -BeNullOrEmpty
		}
	}
}
