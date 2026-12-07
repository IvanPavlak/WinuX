#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-PublishUiProfiles.ps1"
}

Describe "Get-PublishUiProfiles" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "env") -Force | Out-Null
	}

	It "Should return the profile names of the env folder's .env.<Profile> files, sorted" {
		foreach ($name in ".env.my-client-test", ".env.my-client-prod") {
			Set-Content -LiteralPath (Join-Path $script:Ui "env\$name") -Value "VITE_X=1"
		}

		Get-PublishUiProfiles -UiPath $script:Ui | Should -Be @("my-client-prod", "my-client-test")
	}

	It "Should also read .env.<Profile> files in the UI root" {
		Set-Content -LiteralPath (Join-Path $script:Ui ".env.my-client-test") -Value "VITE_X=1"

		Get-PublishUiProfiles -UiPath $script:Ui | Should -Be "my-client-test"
	}

	It "Should leave out .env, .env.development, .env.local and any *.local file" {
		foreach ($name in ".env", ".env.development", ".env.local", ".env.my-client-test.local", ".env.my-client-test") {
			Set-Content -LiteralPath (Join-Path $script:Ui $name) -Value "VITE_X=1"
		}

		Get-PublishUiProfiles -UiPath $script:Ui | Should -Be "my-client-test"
	}

	It "Should list a profile found by both patterns once" {
		Set-Content -LiteralPath (Join-Path $script:Ui ".env.my-client-test") -Value "VITE_X=1"
		Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.my-client-test") -Value "VITE_X=1"

		@(Get-PublishUiProfiles -UiPath $script:Ui).Count | Should -Be 1
	}

	It "Should ignore files that do not start with .env." {
		Set-Content -LiteralPath (Join-Path $script:Ui "env\settings.json") -Value "{}"

		@(Get-PublishUiProfiles -UiPath $script:Ui -Patterns @("env\*")).Count | Should -Be 0
	}

	It "Should use only the given patterns" {
		Set-Content -LiteralPath (Join-Path $script:Ui ".env.my-client-test") -Value "VITE_X=1"
		Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.my-client-prod") -Value "VITE_X=1"

		Get-PublishUiProfiles -UiPath $script:Ui -Patterns @("env\.env.*") | Should -Be "my-client-prod"
	}

	It "Should keep a profile name with spaces" {
		Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.My Client Test") -Value "VITE_X=1"

		Get-PublishUiProfiles -UiPath $script:Ui | Should -Be "My Client Test"
	}

	It "Should return nothing for a missing folder or no env files" {
		@(Get-PublishUiProfiles -UiPath (Join-Path $script:Ui "missing")).Count | Should -Be 0
		@(Get-PublishUiProfiles -UiPath $script:Ui).Count | Should -Be 0
	}
}
