#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-NpmBuildScripts.ps1"
	. "$FunctionsPath\Find-NpmBuildCandidates.ps1"

	function New-TestPackage {
		param([string]$Folder, [string]$Scripts)
		New-Item -ItemType Directory -Path $Folder -Force | Out-Null
		Set-Content -Path (Join-Path $Folder "package.json") -Value "{ `"scripts`": { $Scripts } }"
	}
}

Describe "Find-NpmBuildCandidates" {
	BeforeEach {
		$script:Root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Root -Force | Out-Null
	}

	It "Should find a package.json holding a build script" {
		New-TestPackage -Folder (Join-Path $script:Root "src\MyProject.Ui") -Scripts '"build": "vite build"'

		Find-NpmBuildCandidates -Root $script:Root | Should -Be (Join-Path $script:Root "src\MyProject.Ui")
	}

	It "Should skip a package.json without a matching script" {
		New-TestPackage -Folder (Join-Path $script:Root "tools") -Scripts '"lint": "eslint"'

		@(Find-NpmBuildCandidates -Root $script:Root).Count | Should -Be 0
	}

	It "Should never look inside node_modules" {
		New-TestPackage -Folder (Join-Path $script:Root "node_modules\some-package") -Scripts '"build": "tsc"'

		@(Find-NpmBuildCandidates -Root $script:Root).Count | Should -Be 0
	}

	It "Should skip the excluded folder names" {
		New-TestPackage -Folder (Join-Path $script:Root "e2e") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "apps\mobile") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "apps\web") -Scripts '"build": "x"'

		Find-NpmBuildCandidates -Root $script:Root -Exclude @("e2e", "mobile") | Should -Be (Join-Path $script:Root "apps\web")
	}

	It "Should narrow the search to the script pattern" {
		New-TestPackage -Folder (Join-Path $script:Root "plain") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "per-env") -Scripts '"build:dev": "x", "build:prod": "x"'

		Find-NpmBuildCandidates -Root $script:Root -ScriptPattern "build:*" | Should -Be (Join-Path $script:Root "per-env")
	}

	It "Should treat a blank script pattern as build*" {
		New-TestPackage -Folder (Join-Path $script:Root "web") -Scripts '"build": "x"'

		@(Find-NpmBuildCandidates -Root $script:Root -ScriptPattern " ").Count | Should -Be 1
	}

	It "Should list the root itself first, then the others by path" {
		New-TestPackage -Folder $script:Root -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "b") -Scripts '"build": "x"'
		New-TestPackage -Folder (Join-Path $script:Root "a") -Scripts '"build": "x"'

		Find-NpmBuildCandidates -Root $script:Root | Should -Be @($script:Root, (Join-Path $script:Root "a"), (Join-Path $script:Root "b"))
	}

	It "Should return nothing for a missing root" {
		@(Find-NpmBuildCandidates -Root (Join-Path $script:Root "missing")).Count | Should -Be 0
	}

	It "Should not search folders whose name starts with a dot" {
		$root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		foreach ($folder in "ui", ".tool\worktrees\copy\ui") {
			New-Item -ItemType Directory -Path (Join-Path $root $folder) -Force | Out-Null
			Set-Content -Path (Join-Path $root "$folder\package.json") -Value '{ "scripts": { "build": "x" } }'
		}

		Find-NpmBuildCandidates -Root $root | Should -Be (Join-Path $root "ui")
	}
}
