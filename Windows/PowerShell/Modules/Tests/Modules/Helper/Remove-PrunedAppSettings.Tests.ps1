#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Remove-PrunedAppSettings.ps1"
}

Describe "Remove-PrunedAppSettings" {
	BeforeEach {
		$script:Staging = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path (Join-Path $script:Staging "config") -Force | Out-Null
		foreach ($name in "appsettings.json", "appsettings.my-client-test.json", "appsettings.Development.json", "appsettings.my-client-prod.json", "appsettings.my-client-test.local.json", "web.config", "MyProject.Api.dll") {
			Set-Content -Path (Join-Path $script:Staging $name) -Value "x"
		}
		Set-Content -Path (Join-Path $script:Staging "config\appsettings.Development.json") -Value "x"
		$script:Keep = @("appsettings.json", "appsettings.my-client-test.json")
	}

	It "Should keep appsettings.json and appsettings.<Environment>.json only" {
		$null = Remove-PrunedAppSettings -Path $script:Staging -Keep $script:Keep -Prune @("appsettings*.json")

		$left = @(Get-ChildItem -Path $script:Staging -File | Where-Object { $_.Name -like "appsettings*" } | ForEach-Object { $_.Name } | Sort-Object)
		$left | Should -Be @("appsettings.json", "appsettings.my-client-test.json")
	}

	It "Should never touch files outside the prune patterns" {
		$null = Remove-PrunedAppSettings -Path $script:Staging -Keep $script:Keep -Prune @("appsettings*.json")

		Join-Path $script:Staging "web.config" | Should -Exist
		Join-Path $script:Staging "MyProject.Api.dll" | Should -Exist
	}

	It "Should prune the top folder only" {
		$null = Remove-PrunedAppSettings -Path $script:Staging -Keep $script:Keep -Prune @("appsettings*.json")

		Join-Path $script:Staging "config\appsettings.Development.json" | Should -Exist
	}

	It "Should return the names it removed" {
		$removed = Remove-PrunedAppSettings -Path $script:Staging -Keep $script:Keep -Prune @("appsettings*.json")

		@($removed | Sort-Object) | Should -Be @("appsettings.Development.json", "appsettings.my-client-prod.json", "appsettings.my-client-test.local.json")
	}

	It "Should remove every matching file when nothing is kept" {
		$null = Remove-PrunedAppSettings -Path $script:Staging -Keep @() -Prune @("appsettings*.json")

		@(Get-ChildItem -Path $script:Staging -File -Filter "appsettings*").Count | Should -Be 0
	}

	It "Should remove nothing with an empty prune list" {
		@(Remove-PrunedAppSettings -Path $script:Staging -Keep @() -Prune @()).Count | Should -Be 0
		@(Get-ChildItem -Path $script:Staging -File -Filter "appsettings*").Count | Should -Be 5
	}

	It "Should remove nothing under -WhatIf" {
		$null = Remove-PrunedAppSettings -Path $script:Staging -Keep $script:Keep -Prune @("appsettings*.json") -WhatIf

		@(Get-ChildItem -Path $script:Staging -File -Filter "appsettings*").Count | Should -Be 5
	}

	It "Should return nothing for a missing folder" {
		@(Remove-PrunedAppSettings -Path (Join-Path $script:Staging "missing")).Count | Should -Be 0
	}
}
