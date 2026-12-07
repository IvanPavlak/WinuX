#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Resolve-NpmInstallCommand.ps1"
}

Describe "Resolve-NpmInstallCommand" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
	}

	It "Should keep npm ci when the UI has a <Lockfile>" -ForEach @(
		@{ Lockfile = "package-lock.json" }
		@{ Lockfile = "npm-shrinkwrap.json" }
	) {
		Set-Content -Path (Join-Path $script:Ui $Lockfile) -Value "{}"

		Resolve-NpmInstallCommand -Command "npm ci" -UiPath $script:Ui | Should -Be "npm ci"
	}

	It "Should turn npm ci into npm install without a lockfile, keeping the arguments" {
		Resolve-NpmInstallCommand -Command "npm ci --no-audit" -UiPath $script:Ui | Should -Be "npm install --no-audit"
	}

	It "Should turn npm.cmd ci into npm.cmd install without a lockfile" {
		Resolve-NpmInstallCommand -Command "npm.cmd ci" -UiPath $script:Ui | Should -Be "npm.cmd install"
	}

	It "Should leave any other command alone: [<Command>]" -ForEach @(
		@{ Command = "npm install" }
		@{ Command = "pnpm install --frozen-lockfile" }
		@{ Command = "npm cit" }
		@{ Command = "" }
	) {
		Resolve-NpmInstallCommand -Command $Command -UiPath $script:Ui | Should -Be $Command
	}
}
