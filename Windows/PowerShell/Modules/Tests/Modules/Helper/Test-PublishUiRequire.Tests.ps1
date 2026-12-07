#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Expand-PublishName.ps1"
	. "$FunctionsPath\Test-PublishUiRequire.ps1"
}

Describe "Test-PublishUiRequire" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "env") -Force | Out-Null
		$script:Values = @{ Profile = "my-client-test"; Environment = "my-client-test"; Project = "MyProject"; Date = "2026_01_31" }
	}

	It "Should return nothing when there are no patterns" {
		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns @() -Values $script:Values).Count | Should -Be 0
		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns $null -Values $script:Values).Count | Should -Be 0
	}

	It "Should return nothing when every required file exists" {
		Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.my-client-test.local") -Value "VITE_KEY=x"

		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns "env\.env.{Profile}.local" -Values $script:Values).Count | Should -Be 0
	}

	It "Should return the expanded relative path of a missing file" {
		$missing = @(Test-PublishUiRequire -UiPath $script:Ui -Patterns "env\.env.{Profile}.local" -Values $script:Values)

		$missing | Should -Be @("env\.env.my-client-test.local")
	}

	It "Should return only the missing ones of several patterns" {
		Set-Content -LiteralPath (Join-Path $script:Ui "license.key") -Value "x"

		$missing = @(Test-PublishUiRequire -UiPath $script:Ui -Patterns "license.key", "env\.env.{Profile}.local" -Values $script:Values)

		$missing | Should -Be @("env\.env.my-client-test.local")
	}

	It "Should expand {Environment} apart from {Profile}" {
		$script:Values.Profile = "My Client Test"
		Set-Content -LiteralPath (Join-Path $script:Ui ".env.my-client-test.local") -Value "VITE_KEY=x"

		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns ".env.{Environment}.local" -Values $script:Values).Count | Should -Be 0
		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns ".env.{Profile}.local" -Values $script:Values) | Should -Be @(".env.My Client Test.local")
	}

	It "Should not accept a folder as the required file" {
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "secrets") -Force | Out-Null

		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns "secrets" -Values $script:Values) | Should -Be @("secrets")
	}

	It "Should check a rooted path as-is" {
		$rooted = Join-Path $TestDrive "outside.key"
		Set-Content -LiteralPath $rooted -Value "x"

		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns $rooted -Values $script:Values).Count | Should -Be 0
	}

	It "Should ignore blank patterns" {
		@(Test-PublishUiRequire -UiPath $script:Ui -Patterns "", " " -Values $script:Values).Count | Should -Be 0
	}

	It "Should throw on an unknown token" {
		{ Test-PublishUiRequire -UiPath $script:Ui -Patterns ".env.{Nope}" -Values $script:Values } | Should -Throw "*{Nope}*"
	}
}
