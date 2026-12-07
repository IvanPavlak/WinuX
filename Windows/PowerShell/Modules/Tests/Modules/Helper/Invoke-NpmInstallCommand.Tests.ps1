#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Invoke-NpmInstallCommand.ps1"
}

Describe "Invoke-NpmInstallCommand" {
	BeforeEach {
		Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
	}

	It "Should run the command through cmd.exe in the working folder and wait for it" {
		$null = Invoke-NpmInstallCommand -Command "npm ci" -WorkingDirectory "C:\Src\MyProject.Ui"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$FilePath -eq "cmd.exe" -and
			"$ArgumentList" -like "*npm ci*" -and
			$WorkingDirectory -eq "C:\Src\MyProject.Ui" -and
			$Wait -and $PassThru
		}
	}

	It "Should return the process exit code" {
		Mock Start-Process { [pscustomobject]@{ ExitCode = 1 } }

		Invoke-NpmInstallCommand -Command "npm install" -WorkingDirectory "C:\Src\MyProject.Ui" | Should -Be 1
	}
}
