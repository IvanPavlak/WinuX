#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Find-PublishApiProjects.ps1"
}

Describe "Find-PublishApiProjects" {
	BeforeEach {
		$script:Root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
	}

	It "Should return a project with its sorted pubxml profile names" {
		$projectPath = Join-Path $script:Root "src\MyProject.Api"
		$profilesPath = Join-Path $projectPath "Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $profilesPath -Force | Out-Null
		Set-Content -Path (Join-Path $projectPath "MyProject.Api.csproj") -Value "<Project />"
		Set-Content -Path (Join-Path $profilesPath "my-client-test.pubxml") -Value "<Project />"
		Set-Content -Path (Join-Path $profilesPath "My Client Prod.pubxml") -Value "<Project />"
		Set-Content -Path (Join-Path $profilesPath "notes.txt") -Value "x"

		$projects = @(Find-PublishApiProjects -Path $script:Root)

		$projects.Count | Should -Be 1
		$projects[0].Name | Should -Be "MyProject.Api"
		$projects[0].ProjectFile | Should -Be (Join-Path $projectPath "MyProject.Api.csproj")
		$projects[0].Path | Should -Be $projectPath
		$projects[0].Profiles | Should -Be @("My Client Prod", "my-client-test")
	}

	It "Should skip a project without publish profiles" {
		$projectPath = Join-Path $script:Root "MyProject.Core"
		New-Item -ItemType Directory -Path $projectPath -Force | Out-Null
		Set-Content -Path (Join-Path $projectPath "MyProject.Core.csproj") -Value "<Project />"

		@(Find-PublishApiProjects -Path $script:Root).Count | Should -Be 0
	}

	It "Should skip a project whose PublishProfiles folder holds no pubxml" {
		$projectPath = Join-Path $script:Root "MyProject.Api"
		New-Item -ItemType Directory -Path (Join-Path $projectPath "Properties\PublishProfiles") -Force | Out-Null
		Set-Content -Path (Join-Path $projectPath "MyProject.Api.csproj") -Value "<Project />"

		@(Find-PublishApiProjects -Path $script:Root).Count | Should -Be 0
	}

	It "Should never enter bin, obj or node_modules" {
		foreach ($skipped in "bin", "obj", "node_modules") {
			$projectPath = Join-Path $script:Root "$skipped\Copy"
			New-Item -ItemType Directory -Path (Join-Path $projectPath "Properties\PublishProfiles") -Force | Out-Null
			Set-Content -Path (Join-Path $projectPath "Copy.csproj") -Value "<Project />"
			Set-Content -Path (Join-Path $projectPath "Properties\PublishProfiles\p.pubxml") -Value "<Project />"
		}

		@(Find-PublishApiProjects -Path $script:Root).Count | Should -Be 0
	}

	It "Should return every project with profiles, sorted by path" {
		foreach ($name in "B.Api", "A.Api") {
			$projectPath = Join-Path $script:Root $name
			New-Item -ItemType Directory -Path (Join-Path $projectPath "Properties\PublishProfiles") -Force | Out-Null
			Set-Content -Path (Join-Path $projectPath "$name.csproj") -Value "<Project />"
			Set-Content -Path (Join-Path $projectPath "Properties\PublishProfiles\p.pubxml") -Value "<Project />"
		}

		@(Find-PublishApiProjects -Path $script:Root).Name | Should -Be @("A.Api", "B.Api")
	}

	It "Should stop at MaxDepth" {
		$projectPath = Join-Path $script:Root "a\b\c"
		New-Item -ItemType Directory -Path (Join-Path $projectPath "Properties\PublishProfiles") -Force | Out-Null
		Set-Content -Path (Join-Path $projectPath "Deep.csproj") -Value "<Project />"
		Set-Content -Path (Join-Path $projectPath "Properties\PublishProfiles\p.pubxml") -Value "<Project />"

		@(Find-PublishApiProjects -Path $script:Root -MaxDepth 2).Count | Should -Be 0
		@(Find-PublishApiProjects -Path $script:Root -MaxDepth 3).Count | Should -Be 1
	}

	It "Should return nothing for a missing folder" {
		@(Find-PublishApiProjects -Path (Join-Path $script:Root "missing")).Count | Should -Be 0
	}

	It "Should not search folders whose name starts with a dot" {
		$root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		foreach ($folder in "src\MyProject.Api", ".tool\worktrees\copy\src\MyProject.Api") {
			$profiles = Join-Path $root "$folder\Properties\PublishProfiles"
			New-Item -ItemType Directory -Path $profiles -Force | Out-Null
			Set-Content -Path (Join-Path $root "$folder\MyProject.Api.csproj") -Value "<Project />"
			Set-Content -Path (Join-Path $profiles "my-client-test.pubxml") -Value "<Project />"
		}

		$found = @(Find-PublishApiProjects -Path $root)

		$found.Count | Should -Be 1
		$found[0].Path | Should -Be (Join-Path $root "src\MyProject.Api")
	}
}
