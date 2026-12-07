#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Clear-PublishPackageFolder.ps1"
}

Describe "Clear-PublishPackageFolder" {
	BeforeEach {
		$script:Package = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path (Join-Path $script:Package "my-client-test-ui") -Force | Out-Null
		Set-Content -Path (Join-Path $script:Package "my-client-test-ui\index.html") -Value "x"
		Set-Content -Path (Join-Path $script:Package "my-client-test-api.zip") -Value "x"
		Set-Content -Path (Join-Path $script:Package "web.config") -Value "x"
	}

	It "Should empty the folder, files and subfolders, but keep the folder itself" {
		$null = Clear-PublishPackageFolder -Path $script:Package

		$script:Package | Should -Exist
		@(Get-ChildItem -Path $script:Package -Force).Count | Should -Be 0
	}

	It "Should keep the named items" {
		$null = Clear-PublishPackageFolder -Path $script:Package -Keep @("my-client-test-ui")

		@(Get-ChildItem -Path $script:Package -Force).Name | Should -Be @("my-client-test-ui")
		Join-Path $script:Package "my-client-test-ui\index.html" | Should -Exist
	}

	It "Should return the names it removed" {
		$removed = Clear-PublishPackageFolder -Path $script:Package -Keep @("web.config")

		@($removed | Sort-Object) | Should -Be @("my-client-test-api.zip", "my-client-test-ui")
	}

	It "Should remove nothing under -WhatIf" {
		$null = Clear-PublishPackageFolder -Path $script:Package -WhatIf

		@(Get-ChildItem -Path $script:Package -Force).Count | Should -Be 3
	}

	It "Should refuse to empty a folder that holds a git repository, removing nothing" {
		New-Item -ItemType Directory -Path (Join-Path $script:Package ".git") -Force | Out-Null

		{ Clear-PublishPackageFolder -Path $script:Package } | Should -Throw "*git repository*"

		@(Get-ChildItem -Path $script:Package -Force).Count | Should -Be 4
	}

	It "Should return nothing for a missing folder" {
		@(Clear-PublishPackageFolder -Path (Join-Path $script:Package "missing")).Count | Should -Be 0
	}
}
