#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Invoke-NpmBuildCommand.ps1"
}

Describe "Invoke-NpmBuildCommand" {
	BeforeEach {
		Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
	}

	It "Should run the command through cmd.exe in the working folder and wait for it" {
		$null = Invoke-NpmBuildCommand -Command "npm run build -- --mode my-client-test" -WorkingDirectory "C:\Src\MyProject.Ui"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$FilePath -eq "cmd.exe" -and
			"$ArgumentList" -like "*npm run build -- --mode my-client-test*" -and
			$WorkingDirectory -eq "C:\Src\MyProject.Ui" -and
			$Wait -and $PassThru -and $NoNewWindow
		}
	}

	It "Should return the process exit code" {
		Mock Start-Process { [pscustomobject]@{ ExitCode = 7 } }

		Invoke-NpmBuildCommand -Command "npm run build" -WorkingDirectory "C:\Src\MyProject.Ui" | Should -Be 7
	}
}
