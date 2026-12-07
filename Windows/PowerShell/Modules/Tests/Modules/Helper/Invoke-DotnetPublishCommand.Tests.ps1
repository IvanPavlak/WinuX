#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Invoke-DotnetPublishCommand.ps1"
}

Describe "Invoke-DotnetPublishCommand" {
	BeforeEach {
		$script:ExitCode = 0
		# Start-Process is mocked, so the real dotnet CLI never runs.
		Mock Start-Process { [pscustomobject]@{ ExitCode = $script:ExitCode } }
	}

	It "Should start dotnet publish in this console with the profile and the output folder" {
		$null = Invoke-DotnetPublishCommand -ProjectFile "C:\Src\MyProject.Api\MyProject.Api.csproj" -Profile "My Client Test" -OutputPath "C:\Temp\api"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$FilePath -eq "dotnet" -and
			$ArgumentList -eq 'publish "C:\Src\MyProject.Api\MyProject.Api.csproj" "-p:PublishProfile=My Client Test" -o "C:\Temp\api" -c "Release"' -and
			$NoNewWindow -and $Wait -and $PassThru
		}
	}

	It "Should trim a trailing backslash so it cannot escape the closing quote" {
		$null = Invoke-DotnetPublishCommand -ProjectFile "C:\Src\MyProject.Api.csproj" -Profile "my-client-test" -OutputPath "C:\Temp\api\"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$ArgumentList -like '*-o "C:\Temp\api" -c *'
		}
	}

	It "Should pass the configuration it is given" {
		$null = Invoke-DotnetPublishCommand -ProjectFile "C:\Src\MyProject.Api.csproj" -Profile "my-client-test" -OutputPath "C:\Temp\api" -Configuration "Staging"

		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$ArgumentList -like '* -c "Staging"'
		}
	}

	It "Should return the exit code <Code>" -ForEach @(
		@{ Code = 0 }
		@{ Code = 1 }
	) {
		$script:ExitCode = $Code

		Invoke-DotnetPublishCommand -ProjectFile "C:\Src\MyProject.Api.csproj" -Profile "my-client-test" -OutputPath "C:\Temp\api" | Should -Be $Code
	}
}
