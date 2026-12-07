#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-NpmBuildScripts.ps1"
}

Describe "Get-NpmBuildScripts" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
		$script:PackageJson = Join-Path $script:Ui "package.json"
	}

	It "Should return the sorted build* scripts of a folder's package.json" {
		Set-Content -Path $script:PackageJson -Value '{ "scripts": { "dev": "vite", "build:prod": "vite build", "build": "vite build", "build:dev": "vite build", "lint": "eslint" } }'

		Get-NpmBuildScripts -Path $script:Ui | Should -Be @("build", "build:dev", "build:prod")
	}

	It "Should accept the package.json path itself" {
		Set-Content -Path $script:PackageJson -Value '{ "scripts": { "build": "vite build" } }'

		Get-NpmBuildScripts -Path $script:PackageJson | Should -Be "build"
	}

	It "Should filter by a custom pattern" {
		Set-Content -Path $script:PackageJson -Value '{ "scripts": { "build": "x", "build:dev": "x", "build:prod": "x" } }'

		Get-NpmBuildScripts -Path $script:Ui -Pattern "build:*" | Should -Be @("build:dev", "build:prod")
	}

	It "Should return nothing for <Case>" -ForEach @(
		@{ Case = "a package.json without scripts"; Content = '{ "name": "my-ui" }' }
		@{ Case = "a package.json with null scripts"; Content = '{ "scripts": null }' }
		@{ Case = "invalid JSON"; Content = '{ not json' }
		@{ Case = "scripts without a build script"; Content = '{ "scripts": { "dev": "vite" } }' }
	) {
		Set-Content -Path $script:PackageJson -Value $Content

		@(Get-NpmBuildScripts -Path $script:Ui).Count | Should -Be 0
	}

	It "Should return nothing when there is no package.json" {
		@(Get-NpmBuildScripts -Path $script:Ui).Count | Should -Be 0
	}
}
