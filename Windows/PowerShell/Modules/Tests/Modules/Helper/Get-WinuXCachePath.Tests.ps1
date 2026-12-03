#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-WinuXCachePath.ps1"
}

Describe "Get-WinuXCachePath" {
	It "puts the file in a folder named after the checkout" {
		Get-WinuXCachePath -Name "WorkspaceTemplates.psd1" -Source "C:\MyRepo" -Root "D:\Cache" |
			Should -Be "D:\Cache\C_MyRepo\WorkspaceTemplates.psd1"
	}

	It "gives two checkouts two folders" {
		$first = Get-WinuXCachePath -Name "X.psd1" -Source "C:\Dev\MyRepo" -Root "D:\Cache"
		$second = Get-WinuXCachePath -Name "X.psd1" -Source "C:\Dev\MyRepo.worktrees\feature" -Root "D:\Cache"

		$first | Should -Not -Be $second
	}

	It "ignores a trailing separator and replaces spaces" {
		Get-WinuXCachePath -Name "X.psd1" -Source "C:\My Projects\MyRepo\" -Root "D:\Cache" |
			Should -Be "D:\Cache\C_My_Projects_MyRepo\X.psd1"
	}

	It "defaults to %LOCALAPPDATA%\WinuX\Cache" {
		Get-WinuXCachePath -Name "X.psd1" -Source "C:\MyRepo" |
			Should -Be (Join-Path $env:LOCALAPPDATA "WinuX\Cache\C_MyRepo\X.psd1")
	}

	It "creates nothing" {
		$root = Join-Path $TestDrive "cache-root"

		$null = Get-WinuXCachePath -Name "X.psd1" -Source "C:\MyRepo" -Root $root

		Test-Path -LiteralPath $root | Should -BeFalse
	}
}
