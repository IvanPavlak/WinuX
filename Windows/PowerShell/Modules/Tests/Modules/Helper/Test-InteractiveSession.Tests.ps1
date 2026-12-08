#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Test-InteractiveSession.ps1"
}

Describe "Test-InteractiveSession" {
	It "returns a boolean" {
		Test-InteractiveSession | Should -BeOfType [bool]
	}

	It "is false in a shell whose input is redirected" {
		# A child shell fed through a pipe has nobody to answer a prompt.
		$file = "$ModuleRoot\Helper\Functions\Test-InteractiveSession.ps1"
		$result = "" | & ([System.Environment]::ProcessPath) -NoProfile -NonInteractive -Command ". '$file'; Test-InteractiveSession"

		"$result".Trim() | Should -Be "False"
	}
}
