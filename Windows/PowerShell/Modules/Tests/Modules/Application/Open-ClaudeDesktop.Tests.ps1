#Requires -Modules Pester

BeforeAll {
	$AppFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
	. "$AppFunctionsPath\Open-ClaudeDesktop.ps1"
}

Describe "Open-ClaudeDesktop" {
	BeforeEach {
		Mock Start-Application { }
	}

	It "delegates to Start-Application activating the Claude MSIX package, without arguments" {
		Open-ClaudeDesktop

		Should -Invoke Start-Application -Times 1 -Exactly -ParameterFilter {
			$AppName -eq 'Claude' -and
			$ProcessName -eq 'claude' -and
			$StartMethod -eq 'AppxPackage' -and
			$PackageName -eq 'Claude' -and
			-not $ExecutablePath -and
			-not $Arguments
		}
	}

	It "scopes the running check to the package install folder so the Claude Code CLI is ignored" {
		Open-ClaudeDesktop

		Should -Invoke Start-Application -Times 1 -Exactly -ParameterFilter {
			$ProcessPathFilter -and
			'C:\Program Files\WindowsApps\AnthropicPBC.Claude_1.0.0.0_x64__abc\app\Claude.exe' -like $ProcessPathFilter -and
			-not ('C:\Users\me\AppData\Roaming\Claude\claude-code\2.0.0\claude.exe' -like $ProcessPathFilter)
		}
	}

	It "requires a visible main window so the background processes of a closed app are ignored" {
		Open-ClaudeDesktop

		Should -Invoke Start-Application -Times 1 -Exactly -ParameterFilter {
			$RequireMainWindow -eq $true
		}
	}
}
