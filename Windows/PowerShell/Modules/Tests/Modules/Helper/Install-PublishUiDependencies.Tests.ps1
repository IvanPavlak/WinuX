#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	foreach ($functionName in "Resolve-NpmInstallCommand", "Test-NpmDependenciesCurrent", "Invoke-NpmInstallCommand", "Install-PublishUiDependencies") {
		. (Join-Path $FunctionsPath "$functionName.ps1")
	}
}

Describe "Install-PublishUiDependencies" {
	BeforeEach {
		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
		Set-Content -Path (Join-Path $script:Ui "package.json") -Value "{}"
		Set-Content -Path (Join-Path $script:Ui "package-lock.json") -Value "{}"

		Mock Write-LogStep { }
		Mock Write-LogWarning { }
		Mock Invoke-NpmInstallCommand { 0 }
	}

	It "Should run the resolved command in the UI folder and return 0" {
		Install-PublishUiDependencies -Command "npm ci" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm ci" -and $WorkingDirectory -eq $script:Ui }
	}

	It "Should skip an npm install when the dependencies are current" {
		Mock Test-NpmDependenciesCurrent { $true }

		Install-PublishUiDependencies -Command "npm ci" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
	}

	It "Should run an npm install that names a package even when the dependencies are current" {
		Mock Test-NpmDependenciesCurrent { $true }

		Install-PublishUiDependencies -Command "npm i my-package --no-audit" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm i my-package --no-audit" }
	}

	It "Should skip an npm install with options only when the dependencies are current" {
		Mock Test-NpmDependenciesCurrent { $true }

		Install-PublishUiDependencies -Command "npm ci --no-audit --no-fund" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
	}

	It "Should run a non-npm command even when the dependencies are current" {
		Mock Test-NpmDependenciesCurrent { $true }

		Install-PublishUiDependencies -Command "pnpm install --frozen-lockfile" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "pnpm install --frozen-lockfile" }
	}

	It "Should retry a failed npm ci as npm install --no-save, keeping its arguments" {
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "node_modules") -Force | Out-Null
		Mock Invoke-NpmInstallCommand { if ($Command -like "npm ci*") { -4048 } else { 0 } }

		Install-PublishUiDependencies -Command "npm ci --no-audit" -UiPath $script:Ui | Should -Be 0

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm install --no-save --no-audit" }
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "Should return the retry's exit code when it fails too" {
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "node_modules") -Force | Out-Null
		Mock Invoke-NpmInstallCommand { if ($Command -eq "npm ci") { -4048 } else { 1 } }

		Install-PublishUiDependencies -Command "npm ci" -UiPath $script:Ui | Should -Be 1

		Should -Invoke Invoke-NpmInstallCommand -Times 2 -Exactly
	}

	It "Should not retry an npm ci that npm refused with exit code 1 (a lockfile out of sync)" {
		New-Item -ItemType Directory -Path (Join-Path $script:Ui "node_modules") -Force | Out-Null
		Mock Invoke-NpmInstallCommand { 1 }

		Install-PublishUiDependencies -Command "npm ci" -UiPath $script:Ui | Should -Be 1

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly
	}

	It "Should not retry a failed npm ci when there is no node_modules" {
		Mock Invoke-NpmInstallCommand { -4048 }

		Install-PublishUiDependencies -Command "npm ci" -UiPath $script:Ui | Should -Be -4048

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly
	}

	It "Should not retry a failed command that is not npm ci" {
		Mock Invoke-NpmInstallCommand { 1 }

		Install-PublishUiDependencies -Command "npm install" -UiPath $script:Ui | Should -Be 1

		Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly
	}
}
