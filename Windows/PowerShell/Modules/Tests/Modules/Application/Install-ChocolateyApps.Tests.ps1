#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineSpecificPaths = $global:MachineSpecificPaths

	$AppFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
	. "$AppFunctionsPath\Install-ChocolateyApps.ps1"
	# Dot-source the machine-scope gate so the Machine-column filtering resolves even in
	# sessions whose imported Bootstrap module predates the Test-MachineTypeScope export.
	. (Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions\Test-MachineTypeScope.ps1")
	# Same reason for the layered CSV reader the installer now reads through.
	. (Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions\Import-AppCsv.ps1")
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineSpecificPaths = $script:OriginalMachineSpecificPaths
}

Describe "Install-ChocolateyApps" {
	BeforeEach {
		Mock Write-Host { }
		Mock Test-AdminPrivileges { }
		Mock DetermineMachineType { 'Laptop' }
		Mock choco { }

		$global:MachineSpecificPaths = @{ Projects = @{ Self = @{ Root = $TestDrive } } }
		$global:Configuration = @{ BootstrapConfig = @{ DataFiles = @{ ChocolateyApps = 'choco.csv' } } }
	}

	It "installs only entries matching machine type or All" {
		$csv = @'
App,Machine,Params,Version,Force
git,All,,,
vlc,Laptop,,,
paint,PC,,,
'@
		Set-Content -Path (Join-Path $TestDrive 'choco.csv') -Value $csv

		Install-ChocolateyApps

		Should -Invoke choco -Times 2 -Exactly
	}

	It "passes no --version for Latest and no empty arguments" {
		$csv = @'
App,Version,Params,Force,Machine
rustdesk,latest,,false,All
git,2.45.0,,,All
'@
		Set-Content -Path (Join-Path $TestDrive 'choco.csv') -Value $csv

		Install-ChocolateyApps

		Should -Invoke choco -Times 1 -Exactly -ParameterFilter {
			$args -contains 'rustdesk' -and -not ($args -match '^--version') -and -not ($args -contains '')
		}
		Should -Invoke choco -Times 1 -Exactly -ParameterFilter { $args -contains '--version=2.45.0' }
	}

	It "shows what choco prints, errors included, and returns none of it" {
		. (Join-Path (Get-RepositoryPath).Modules "Logging\Functions\Invoke-LoggedCommand.ps1")
		$script:Shown = [System.Collections.Generic.List[string]]::new()
		Mock Out-Host { $script:Shown.Add("$InputObject") }
		Mock choco { $global:LASTEXITCODE = 0; 'installed git' }
		Set-Content -Path (Join-Path $TestDrive 'choco.csv') -Value @('App,Machine,Params,Version,Force', 'git,All,,,')

		Install-ChocolateyApps | Should -BeNullOrEmpty

		$script:Shown | Should -Contain 'installed git'
	}

	It "returns a result object for a failed app with -PassThru, and nothing for the others" {
		Mock Write-LogError { }
		Mock choco { $global:LASTEXITCODE = if ($args -contains 'git') { 1 } else { 0 } }
		Set-Content -Path (Join-Path $TestDrive 'choco.csv') -Value @('App,Machine,Params,Version,Force', 'git,All,,,', 'vlc,All,,,')

		$results = @(Install-ChocolateyApps -PassThru)

		$results.App | Should -Be 'git'
		$results.Outcome | Should -Be 'Failed'
	}
}
