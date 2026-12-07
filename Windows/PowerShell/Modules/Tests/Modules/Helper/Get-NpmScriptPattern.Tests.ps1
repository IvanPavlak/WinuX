#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-NpmScriptPattern.ps1"
}

Describe "Get-NpmScriptPattern" {
	It "Should return <Expected> for [<Command>]" -ForEach @(
		@{ Command = "npm run build -- --mode {Profile}"; Expected = "build" }
		@{ Command = "npm run build:{Profile}"; Expected = "build:*" }
		@{ Command = "npm run-script build:prod"; Expected = "build:prod" }
		@{ Command = "  npm.cmd run build"; Expected = "build" }
		@{ Command = 'npm run "build:{Profile}" -- --x'; Expected = "build:*" }
		@{ Command = "npm run {Project}-{Profile}"; Expected = "*-*" }
	) {
		Get-NpmScriptPattern -Command $Command | Should -Be $Expected
	}

	It "Should return null for a command that runs no npm script: [<Command>]" -ForEach @(
		@{ Command = "" }
		@{ Command = "yarn build" }
		@{ Command = "npm ci" }
		@{ Command = "npx vite build" }
	) {
		Get-NpmScriptPattern -Command $Command | Should -BeNullOrEmpty
	}
}
