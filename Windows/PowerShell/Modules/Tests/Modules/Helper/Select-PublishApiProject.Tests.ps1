#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Find-PublishApiProjects.ps1"
	. "$FunctionsPath\Select-PublishApiProject.ps1"

	function New-TestApiProject {
		param([string]$Root, [string]$Name, [string[]]$Profiles)
		$projectPath = Join-Path $Root $Name
		New-Item -ItemType Directory -Path (Join-Path $projectPath "Properties\PublishProfiles") -Force | Out-Null
		Set-Content -Path (Join-Path $projectPath "$Name.csproj") -Value "<Project />"
		foreach ($profileName in $Profiles) {
			Set-Content -LiteralPath (Join-Path $projectPath "Properties\PublishProfiles\$profileName.pubxml") -Value "<Project />"
		}
	}
}

Describe "Select-PublishApiProject" {
	BeforeEach {
		Mock Write-LogError { }
		Mock Write-LogSuccess { }
		Mock Find-Item { $null }
		Mock Resolve-Selection { $null }

		$script:Root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
	}

	It "Should return the only project with profiles in the given folder without a menu" {
		New-TestApiProject -Root $script:Root -Name "MyProject.Api" -Profiles "my-client-test"

		$project = Select-PublishApiProject -SearchPath $script:Root

		$project.Name | Should -Be "MyProject.Api"
		Should -Invoke Resolve-Selection -Times 0 -Exactly
		Should -Invoke Find-Item -Times 0 -Exactly
	}

	It "Should return null for a configured folder that does not exist" {
		Select-PublishApiProject -SearchPath (Join-Path $script:Root "missing") | Should -BeNullOrEmpty

		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "Should return null when the folder holds no project with profiles" {
		Select-PublishApiProject -SearchPath $script:Root | Should -BeNullOrEmpty

		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "Should search around the solution file when no folder is given" {
		New-TestApiProject -Root $script:Root -Name "MyProject.Api" -Profiles "my-client-test"
		Mock Find-Item { [pscustomobject]@{ Name = "MyProject.sln"; Path = $script:Root } }

		(Select-PublishApiProject).Name | Should -Be "MyProject.Api"
		Should -Invoke Find-Item -Times 1 -Exactly -ParameterFilter { $Pattern -eq "*.sln?" }
	}

	It "Should search with a pattern that takes .sln and .slnx files" {
		$folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $folder -Force | Out-Null
		foreach ($name in "MyProject.sln", "Other.slnx", "MyProject.sln.DotSettings", "notes.txt") {
			Set-Content -Path (Join-Path $folder $name) -Value "x"
		}
		New-TestApiProject -Root $script:Root -Name "MyProject.Api" -Profiles "my-client-test"
		$script:Pattern = $null
		Mock Find-Item { $script:Pattern = $Pattern; [pscustomobject]@{ Name = "MyProject.slnx"; Path = $script:Root } }

		(Select-PublishApiProject).Name | Should -Be "MyProject.Api"

		@(Get-ChildItem -Path $folder -Filter $script:Pattern -File).Name | Sort-Object | Should -Be @("MyProject.sln", "Other.slnx")
	}

	It "Should return null when no solution file is found" {
		Select-PublishApiProject | Should -BeNullOrEmpty

		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "Should offer a menu for several projects and return the picked one" {
		New-TestApiProject -Root $script:Root -Name "MyProject.Admin" -Profiles "my-client-test"
		New-TestApiProject -Root $script:Root -Name "MyProject.Api" -Profiles "my-client-test", "my-client-prod"
		Mock Resolve-Selection { @($OptionList | Where-Object { $_ -like "MyProject.Api*" }) }

		$project = Select-PublishApiProject -SearchPath $script:Root

		$project.Name | Should -Be "MyProject.Api"
		@($project.Profiles).Count | Should -Be 2
	}

	It "Should return null when the project menu is cancelled" {
		New-TestApiProject -Root $script:Root -Name "MyProject.Admin" -Profiles "my-client-test"
		New-TestApiProject -Root $script:Root -Name "MyProject.Api" -Profiles "my-client-test"

		Select-PublishApiProject -SearchPath $script:Root | Should -BeNullOrEmpty
	}
}
