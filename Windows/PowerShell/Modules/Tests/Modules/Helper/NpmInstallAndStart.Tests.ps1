#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\NpmInstallAndStart.ps1"

	# The tool check lives in the Application module and has its own tests; a stand-in here
	# lets Mock attach without loading it.
	if (-not (Get-Command Confirm-ExternalTool -ErrorAction SilentlyContinue)) {
		function Confirm-ExternalTool { param([string[]]$Name, [switch]$PassThru) }
	}
}

Describe "NpmInstallAndStart" {
	BeforeEach {
		Mock Confirm-ExternalTool { }
		$script:npmCommands = @()
		function global:npm {
			param([string]$Command)
			$script:npmCommands += $Command
		}
	}

	AfterEach {
		Remove-Item Function:\npm -ErrorAction SilentlyContinue
	}

	It "invokes npm install then npm start" {
		NpmInstallAndStart

		$script:npmCommands.Count | Should -Be 2
		$script:npmCommands[0] | Should -Be "install"
		$script:npmCommands[1] | Should -Be "start"
	}

	It "runs nothing when the tool check fails" {
		# The real check stops the pipeline, which no test can observe: a plain error stands in.
		Mock Confirm-ExternalTool { throw "tool check stopped the command" }

		{ NpmInstallAndStart } | Should -Throw "tool check stopped the command"

		Should -Invoke Confirm-ExternalTool -Times 1 -Exactly -ParameterFilter { @($Name).Count -eq 1 -and $Name[0] -eq "npm" }
		$script:npmCommands | Should -BeNullOrEmpty
	}
}
