#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Test-NpmDependenciesCurrent.ps1"

	function Set-TestFileTime {
		param([string]$Path, [int]$MinutesFromNow)
		New-Item -ItemType File -Path $Path -Force | Out-Null
		(Get-Item -LiteralPath $Path).LastWriteTimeUtc = [datetime]::UtcNow.AddMinutes($MinutesFromNow)
	}
}

Describe "Test-NpmDependenciesCurrent" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
		$script:Installed = Join-Path $script:Ui "node_modules\.package-lock.json"
		Set-TestFileTime -Path (Join-Path $script:Ui "package.json") -MinutesFromNow -10
		Set-TestFileTime -Path (Join-Path $script:Ui "package-lock.json") -MinutesFromNow -10
	}

	It "Should be false without node_modules\.package-lock.json" {
		Test-NpmDependenciesCurrent -UiPath $script:Ui | Should -BeFalse
	}

	It "Should be true when node_modules was installed after package.json and the lockfile" {
		Set-TestFileTime -Path $script:Installed -MinutesFromNow -5

		Test-NpmDependenciesCurrent -UiPath $script:Ui | Should -BeTrue
	}

	It "Should be false when <Name> changed after the install" -ForEach @(
		@{ Name = "package.json" }
		@{ Name = "package-lock.json" }
		@{ Name = "npm-shrinkwrap.json" }
	) {
		Set-TestFileTime -Path $script:Installed -MinutesFromNow -5
		Set-TestFileTime -Path (Join-Path $script:Ui $Name) -MinutesFromNow -1

		Test-NpmDependenciesCurrent -UiPath $script:Ui | Should -BeFalse
	}
}
