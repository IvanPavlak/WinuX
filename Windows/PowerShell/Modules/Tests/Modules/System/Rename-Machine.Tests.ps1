#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Rename-Machine.ps1"
}

Describe "Rename-Machine" {
	BeforeEach {
		$env:COMPUTERNAME = "PC-HOST"
		$global:Configuration = [PSCustomObject]@{
			HostnameToMachineType = [ordered]@{
				"PC-HOST" = "PC"
			}
		}

		Mock Test-AdminPrivileges { }
		Mock Resolve-Selection { "No" }
		Mock Custom-ReadHost { "" }
		Mock Rename-Computer { }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogWarning { }
	}

	It "returns when hostname is already configured and override is not set" {
		{ Rename-Machine } | Should -Not -Throw
		Should -Invoke Resolve-Selection -Times 0
		Should -Invoke Rename-Computer -Times 0
		Should -Invoke Write-LogTitle -Times 1
		Should -Invoke Write-LogWarning -Times 1
	}

	Context "on a machine that is not configured" {
		BeforeEach {
			$global:Configuration = [PSCustomObject]@{ HostnameToMachineType = [ordered]@{ "OTHER" = "PC" } }
			Mock Write-LogError { }
			Mock Write-LogSuccess { }
			Mock Write-LogStep { }
		}

		It "returns the name and renames nothing with -AskOnly" {
			Mock Resolve-Selection { "Yes" }
			Mock Custom-ReadHost { "My-PC" }

			(Rename-Machine -AskOnly).NewName | Should -Be "My-PC"
			Should -Invoke Rename-Computer -Times 0
		}

		It "returns an empty name for No, which skips the rename without asking again" {
			$answer = Rename-Machine -AskOnly
			$answer.NewName | Should -BeExactly ""

			Rename-Machine @answer

			Should -Invoke Resolve-Selection -Times 1 -Exactly
			Should -Invoke Rename-Computer -Times 0
		}

		It "renames to a given name without a question" {
			Rename-Machine -NewName "My-PC"

			Should -Invoke Rename-Computer -Times 1 -Exactly -ParameterFilter { $NewName -eq "My-PC" }
			Should -Invoke Resolve-Selection -Times 0
			Should -Invoke Custom-ReadHost -Times 0
		}

		It "reports an invalid given name once and stops" {
			Rename-Machine -NewName "12345"

			Should -Invoke Rename-Computer -Times 0
			Should -Invoke Custom-ReadHost -Times 0
			Should -Invoke Write-LogError -Times 1
		}
	}

	It "prints nothing with -AskOnly when the hostname is already configured" {
		Rename-Machine -AskOnly | Should -BeNullOrEmpty

		Should -Invoke Write-LogTitle -Times 0 -Exactly
		Should -Invoke Write-LogWarning -Times 0 -Exactly
	}
}
