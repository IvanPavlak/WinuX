#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-NpmScriptPattern.ps1"
	. "$FunctionsPath\Get-NpmBuildScripts.ps1"
	. "$FunctionsPath\Find-NpmBuildCandidates.ps1"
	. "$FunctionsPath\Select-PublishUiFolder.ps1"

	function New-TestPackage {
		param([string]$Folder, [string]$Scripts)
		New-Item -ItemType Directory -Path $Folder -Force | Out-Null
		Set-Content -Path (Join-Path $Folder "package.json") -Value "{ `"scripts`": { $Scripts } }"
	}
}

Describe "Select-PublishUiFolder" {
	BeforeEach {
		Mock Write-LogSuccess { }
		Mock Resolve-Selection { $null }

		$script:Root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
		$script:Settings = @{ UiBuildExplicit = $false; UiBuild = "npm run build -- --mode {Profile}"; UiExclude = @("e2e", "docs") }
	}

	It "Should return the only candidate without a menu" {
		New-TestPackage -Folder (Join-Path $script:Root "MyProject.Ui") -Scripts '"build": "vite build"'

		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -Be (Join-Path $script:Root "MyProject.Ui")
		Should -Invoke Resolve-Selection -Times 0 -Exactly
	}

	It "Should return null when there is no candidate" {
		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -BeNullOrEmpty
	}

	It "Should skip the UiExclude folders" {
		New-TestPackage -Folder (Join-Path $script:Root "e2e") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "web") -Scripts '"build": "x"'

		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -Be (Join-Path $script:Root "web")
	}

	It "Should offer a menu of relative paths for several candidates and return the picked one" {
		New-TestPackage -Folder $script:Root -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "apps\web") -Scripts '"build": "x"'
		Mock Resolve-Selection { @("apps\web") }

		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -Be (Join-Path $script:Root "apps\web")
		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { $OptionList -contains "." -and $OptionList -contains "apps\web" }
	}

	It "Should return null when the menu is cancelled" {
		New-TestPackage -Folder (Join-Path $script:Root "a") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "b") -Scripts '"build": "x"'

		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -BeNullOrEmpty
	}

	It "Should narrow the search to the script an explicit UiBuild runs" {
		New-TestPackage -Folder (Join-Path $script:Root "plain") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "per-env") -Scripts '"build:my-client-test": "x"'
		$script:Settings.UiBuildExplicit = $true
		$script:Settings.UiBuild = "npm run build:{Profile}"

		Select-PublishUiFolder -Root $script:Root -Settings $script:Settings | Should -Be (Join-Path $script:Root "per-env")
	}

	It "Should keep build* when an explicit per-profile UiBuild runs several scripts" {
		New-TestPackage -Folder (Join-Path $script:Root "plain") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "per-env") -Scripts '"build:prod": "x"'
		$script:Settings.UiBuildExplicit = $true
		$script:Settings.UiBuild = @{ Default = "npm run build"; "my-client-prod" = "npm run build:prod" }

		@(Select-PublishUiFolder -Root $script:Root -Settings $script:Settings) | Should -BeNullOrEmpty
		Should -Invoke Resolve-Selection -Times 1 -Exactly
	}
}
