#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Resolve-PublishUiBuild.ps1"
	. "$FunctionsPath\Get-NpmBuildScripts.ps1"
	. "$FunctionsPath\Get-NpmScriptPattern.ps1"
	. "$FunctionsPath\Select-PublishUiBuildCommand.ps1"
}

Describe "Select-PublishUiBuildCommand" {
	BeforeEach {
		Mock Write-LogWarning { }
		Mock Resolve-Selection { $null }

		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
		Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build": "vite build" } }'

		$script:Settings = @{
			UiBuildExplicit = $false
			UiBuild         = "npm run build -- --mode {Profile}"
			DefaultUiBuild  = "npm run build -- --mode {Profile}"
		}
	}

	Context "Explicit project UiBuild" {
		It "Should return the project's own command" {
			$script:Settings.UiBuildExplicit = $true
			$script:Settings.UiBuild = "npm run build:{Profile}"

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui -EnvProfiles @() |
				Should -Be "npm run build:{Profile}"
		}

		It "Should return the profile's entry of a per-profile UiBuild" {
			$script:Settings.UiBuildExplicit = $true
			$script:Settings.UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-prod" -UiPath $script:Ui -EnvProfiles @("my-client-prod") |
				Should -Be "npm run build:prod"
		}

		It "Should fall through to the env rule when the explicit UiBuild has nothing for the profile" {
			$script:Settings.UiBuildExplicit = $true
			$script:Settings.UiBuild = @{ "my-client-prod" = "npm run build:prod" }

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui -EnvProfiles @("my-client-test") |
				Should -Be "npm run build -- --mode {Profile}"
		}
	}

	Context "Env files" {
		It "Should use the default UiBuild for a profile with an env file" {
			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui -EnvProfiles @("my-client-test", "my-client-prod") |
				Should -Be "npm run build -- --mode {Profile}"
		}

		It "Should run the profile's own build script for a UI with env files whose only scripts are per environment" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:demo": "vite build --mode demo", "build:prod": "vite build --mode prod" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "demo" -UiPath $script:Ui -EnvProfiles @("demo", "prod") |
				Should -Be "npm run build:{Profile}"
		}

		It "Should not use a per-profile default command whose script this profile lacks" {
			$script:Settings.DefaultUiBuild = "npm run build:{Profile}"
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build": "y", "test": "z" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "demo" -UiPath $script:Ui -EnvProfiles @("demo", "prod") |
				Should -Be "npm run build"
		}

		It "Should keep a default command that runs no npm script" {
			$script:Settings.DefaultUiBuild = "yarn build --mode {Profile}"
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:demo": "x" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "demo" -UiPath $script:Ui -EnvProfiles @("demo") |
				Should -Be "yarn build --mode {Profile}"
		}

		It "Should skip the UI and warn for a profile without an env file" {
			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-demo" -UiPath $script:Ui -EnvProfiles @("my-client-test") |
				Should -BeNullOrEmpty

			Should -Invoke Write-LogWarning -Times 1 -Exactly
		}

		It "Should skip the UI when the defaults hold no command for the profile" {
			$script:Settings.DefaultUiBuild = @{ "my-client-prod" = "npm run build:prod" }

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui -EnvProfiles @("my-client-test") |
				Should -BeNullOrEmpty
		}
	}

	Context "Build scripts, no env files" {
		It "Should pick build:<Profile> when the UI has it" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:my-client-test": "x", "build:my-client-prod": "x" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui |
				Should -Be "npm run build:{Profile}"
			Should -Invoke Resolve-Selection -Times 0 -Exactly
		}

		It "Should run the only build script" {
			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui |
				Should -Be "npm run build"
		}

		It "Should offer a menu of several build scripts and run the picked one" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:dev": "x", "build:prod": "x" } }'
			Mock Resolve-Selection { @("build:prod") }

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-prod" -UiPath $script:Ui |
				Should -Be "npm run build:prod"
		}

		It "Should skip the UI when the script menu is cancelled" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:dev": "x", "build:prod": "x" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-prod" -UiPath $script:Ui | Should -BeNullOrEmpty
		}

		It "Should skip the UI when it has no build script" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "dev": "vite" } }'

			Select-PublishUiBuildCommand -Settings $script:Settings -Profile "my-client-test" -UiPath $script:Ui | Should -BeNullOrEmpty
		}
	}
}
