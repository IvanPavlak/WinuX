#Requires -Modules Pester

BeforeAll {
	$script:OriginalMachineType = $global:MachineType

	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Get-PublishPathTokens.ps1"
}

AfterAll {
	$global:MachineType = $script:OriginalMachineType
}

Describe "Get-PublishPathTokens" {
	BeforeEach {
		$global:MachineType = "Test"

		Mock Write-LogDebug { }
		Mock Get-RepositoryPath { [pscustomobject]@{ Repo = "C:\MyRepo"; Modules = "C:\MyRepo\Modules" } }
	}

	It "Should take Desktop from Universal.Desktop" {
		$tokens = Get-PublishPathTokens -Configuration @{ Universal = @{ Desktop = "D:\MyDesktop" } }

		$tokens.Desktop | Should -Be "D:\MyDesktop"
	}

	It "Should fall back to the shell Desktop folder when Universal.Desktop is not set" {
		$tokens = Get-PublishPathTokens -Configuration @{}

		$tokens.Desktop | Should -Be ([Environment]::GetFolderPath('Desktop'))
	}

	It "Should take Dev and User from the machine type's BasePaths, expanding environment variables" {
		$env:WINUX_PUBLISH_TEST_ROOT = "E:\Root"
		try {
			$configuration = @{ BasePaths = @{ Test = @{ Dev = "%WINUX_PUBLISH_TEST_ROOT%\Dev"; User = "E:\User" } } }

			$tokens = Get-PublishPathTokens -Configuration $configuration

			$tokens.Dev | Should -Be "E:\Root\Dev"
			$tokens.User | Should -Be "E:\User"
			$tokens.MachineType | Should -Be "Test"
		}
		finally {
			Remove-Item Env:\WINUX_PUBLISH_TEST_ROOT -ErrorAction SilentlyContinue
		}
	}

	It "Should leave out a BasePaths token the machine type does not define" {
		$configuration = @{ BasePaths = @{ Test = @{ User = "E:\User" } } }

		$tokens = Get-PublishPathTokens -Configuration $configuration

		$tokens.ContainsKey("Dev") | Should -BeFalse
		$tokens.ContainsKey("User") | Should -BeTrue
	}

	It "Should leave out MachineType, Dev and User when no machine type is detected" {
		$global:MachineType = $null
		$configuration = @{ BasePaths = @{ Test = @{ Dev = "E:\Dev" } } }

		$tokens = Get-PublishPathTokens -Configuration $configuration

		$tokens.ContainsKey("MachineType") | Should -BeFalse
		$tokens.ContainsKey("Dev") | Should -BeFalse
	}

	It "Should take RepoRoot from the repository path" {
		(Get-PublishPathTokens -Configuration @{}).RepoRoot | Should -Be "C:\MyRepo"
	}

	It "Should leave out RepoRoot when the repository path cannot be resolved" {
		Mock Get-RepositoryPath { throw "no repository" }

		$tokens = Get-PublishPathTokens -Configuration @{}

		$tokens.ContainsKey("RepoRoot") | Should -BeFalse
	}

	It "Should take AppData from the environment" {
		(Get-PublishPathTokens -Configuration @{}).AppData | Should -Be $env:APPDATA
	}
}
