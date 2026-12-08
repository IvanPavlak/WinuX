#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\DotnetRun.ps1"

	# The tool check lives in the Application module and has its own tests; a stand-in here
	# lets Mock attach without loading it.
	if (-not (Get-Command Confirm-ExternalTool -ErrorAction SilentlyContinue)) {
		function Confirm-ExternalTool { param([string[]]$Name, [switch]$PassThru) }
	}
}

Describe "DotnetRun" {
	BeforeEach {
		Mock Confirm-ExternalTool { }
		function global:dotnet {
			param([string]$Command)
			$script:DotnetCommand = $Command
		}
		$script:DotnetCommand = $null
	}

	AfterEach {
		Remove-Item Function:\dotnet -ErrorAction SilentlyContinue
	}

	It "invokes dotnet run" {
		DotnetRun

		$script:DotnetCommand | Should -Be "run"
	}

	It "runs nothing when the tool check fails" {
		# The real check stops the pipeline, which no test can observe: a plain error stands in.
		Mock Confirm-ExternalTool { throw "tool check stopped the command" }

		{ DotnetRun } | Should -Throw "tool check stopped the command"

		Should -Invoke Confirm-ExternalTool -Times 1 -Exactly -ParameterFilter { @($Name).Count -eq 1 -and $Name[0] -eq "dotnet" }
		$script:DotnetCommand | Should -BeNullOrEmpty
	}
}
