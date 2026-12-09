#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Invoke-NpmInstallCommand.ps1"
}

Describe "Invoke-NpmInstallCommand" {
	BeforeEach {
		$script:ExitCode = 0
		$script:WaitedForExit = 0
		# Start-Process is mocked, so npm never runs.
		Mock Start-Process {
			$process = [pscustomobject]@{ Handle = 1; ExitCode = $script:ExitCode }
			$process | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { $script:WaitedForExit++ }
			$process
		}
	}

	It "Should run the command through cmd.exe in the working folder" {
		$null = Invoke-NpmInstallCommand -Command "npm ci" -WorkingDirectory "C:\Src\MyProject.Ui"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$FilePath -eq "cmd.exe" -and
			"$ArgumentList" -like "*npm ci*" -and
			$WorkingDirectory -eq "C:\Src\MyProject.Ui" -and
			$PassThru
		}
	}

	It "Should wait for the command alone, not for the processes it leaves running" {
		$null = Invoke-NpmInstallCommand -Command "npm install" -WorkingDirectory "C:\Src\MyProject.Ui"

		# Start-Process -Wait waits for the whole process tree.
		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { -not $Wait }
		$script:WaitedForExit | Should -Be 1
	}

	It "Should return the process exit code" {
		$script:ExitCode = 1

		Invoke-NpmInstallCommand -Command "npm install" -WorkingDirectory "C:\Src\MyProject.Ui" | Should -Be 1
	}
}
