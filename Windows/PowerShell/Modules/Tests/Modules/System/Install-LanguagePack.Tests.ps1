#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Invoke-ProcessWithTimeout.ps1"
	. "$ModuleRoot\System\Functions\Install-LanguagePack.ps1"
}

Describe "Install-LanguagePack" {
	BeforeEach {
		Mock Write-Host { }
		Mock Test-Path { $true }
		Mock Invoke-ProcessWithTimeout { [PSCustomObject]@{ Output = @(); ExitCode = 0; TimedOut = $false } }
	}

	It "runs Install-Language for the language in Windows PowerShell, without a profile" {
		{ Install-LanguagePack -Language "de-DE" } | Should -Not -Throw

		Should -Invoke Invoke-ProcessWithTimeout -Times 1 -Exactly -ParameterFilter {
			$FilePath -like "*\WindowsPowerShell\v1.0\powershell.exe" -and
			$ArgumentList -contains "-NoProfile" -and
			$ArgumentList -contains "-NonInteractive" -and
			($ArgumentList -join ' ') -like "*Install-Language -Language 'de-DE'*" -and
			$TimeoutSeconds -eq 3600
		}
	}

	It "passes the time limit on" {
		Install-LanguagePack -Language "de-DE" -TimeoutSeconds 120

		Should -Invoke Invoke-ProcessWithTimeout -Times 1 -Exactly -ParameterFilter { $TimeoutSeconds -eq 120 }
	}

	It "throws what the installer reported when it fails" {
		Mock Invoke-ProcessWithTimeout { [PSCustomObject]@{ Output = @("Access is denied."); ExitCode = 1; TimedOut = $false } }

		{ Install-LanguagePack -Language "de-DE" } | Should -Throw "*Access is denied.*"
	}

	It "throws the exit code when a failing install reported nothing" {
		Mock Invoke-ProcessWithTimeout { [PSCustomObject]@{ Output = @(); ExitCode = 3; TimedOut = $false } }

		{ Install-LanguagePack -Language "de-DE" } | Should -Throw "*exit code 3*"
	}

	It "throws when the install does not finish in time" {
		Mock Invoke-ProcessWithTimeout { [PSCustomObject]@{ Output = @(); ExitCode = $null; TimedOut = $true } }

		{ Install-LanguagePack -Language "de-DE" -TimeoutSeconds 5 } | Should -Throw "*did not finish within 5 seconds*"
	}

	It "throws without starting anything when Windows PowerShell is missing" {
		Mock Test-Path { $false }

		{ Install-LanguagePack -Language "de-DE" } | Should -Throw "*Windows PowerShell was not found*"
		Should -Invoke Invoke-ProcessWithTimeout -Times 0
	}

	It "rejects a language tag that is not letters, digits and hyphens" {
		{ Install-LanguagePack -Language "de-DE'; Remove-Item x" } | Should -Throw
		Should -Invoke Invoke-ProcessWithTimeout -Times 0
	}

	It "never writes to the host" {
		Install-LanguagePack -Language "de-DE"

		Should -Invoke Write-Host -Times 0
	}
}
