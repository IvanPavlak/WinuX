#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Test-ExternalTool.ps1"
}

Describe "Test-ExternalTool" {
	It "finds a program that is on PATH" {
		# The shell running the suite is itself a program on PATH.
		$self = [System.IO.Path]::GetFileNameWithoutExtension([System.Environment]::ProcessPath)

		Test-ExternalTool -Name $self | Should -BeTrue
	}

	It "does not find a program that does not exist" {
		Test-ExternalTool -Name "winux-no-such-program-anywhere" | Should -BeFalse
	}

	It "does not count a function of that name" {
		function winux-only-a-function { }

		Test-ExternalTool -Name "winux-only-a-function" | Should -BeFalse
	}

	It "asks for applications and script shims only" {
		Mock Get-Command { }

		Test-ExternalTool -Name "winux-tool" | Should -BeFalse

		Should -Invoke Get-Command -Times 1 -Exactly -ParameterFilter {
			# -CommandType is a flags value: both kinds asked for, and nothing else.
			"$Name" -eq "winux-tool" -and $CommandType -eq ([System.Management.Automation.CommandTypes]::Application -bor [System.Management.Automation.CommandTypes]::ExternalScript)
		}
	}
}
