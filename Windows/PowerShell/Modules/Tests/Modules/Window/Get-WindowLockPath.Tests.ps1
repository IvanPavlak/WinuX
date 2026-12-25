#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Get-WindowLockPath.ps1"
}

Describe "Get-WindowLockPath" {
	It "points into the Window module of the repository it was loaded from" {
		Get-WindowLockPath | Should -Be (Join-Path $ModuleRoot "Window\State\WindowLocks.json")
	}

	It "is ignored by git, because it names windows that are open right now" {
		$ignored = Get-Content -LiteralPath (Join-Path (Get-RepositoryPath).Repo ".gitignore")

		$ignored | Should -Contain "Windows/PowerShell/Modules/Window/State/*"
	}
}
