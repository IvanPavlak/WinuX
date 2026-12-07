#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Find-GitRoot.ps1"
}

Describe "Find-GitRoot" {
	BeforeEach {
		$script:Repo = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path (Join-Path $script:Repo "src\MyProject.Ui") -Force | Out-Null
	}

	It "Should return the folder holding .git when started inside it" {
		New-Item -ItemType Directory -Path (Join-Path $script:Repo ".git") -Force | Out-Null

		Find-GitRoot -Path (Join-Path $script:Repo "src\MyProject.Ui") | Should -Be $script:Repo
	}

	It "Should accept a .git file, as a worktree or submodule has" {
		Set-Content -Path (Join-Path $script:Repo ".git") -Value "gitdir: elsewhere"

		Find-GitRoot -Path (Join-Path $script:Repo "src") | Should -Be $script:Repo
	}

	It "Should return the nearest repository when repositories are nested" {
		New-Item -ItemType Directory -Path (Join-Path $script:Repo ".git") -Force | Out-Null
		New-Item -ItemType Directory -Path (Join-Path $script:Repo "src\.git") -Force | Out-Null

		Find-GitRoot -Path (Join-Path $script:Repo "src\MyProject.Ui") | Should -Be (Join-Path $script:Repo "src")
	}

	It "Should default to the current location" {
		New-Item -ItemType Directory -Path (Join-Path $script:Repo ".git") -Force | Out-Null

		Push-Location (Join-Path $script:Repo "src")
		try {
			Find-GitRoot | Should -Be $script:Repo
		}
		finally {
			Pop-Location
		}
	}
}
