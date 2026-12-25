#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. (Join-Path $ModuleRoot "System\Functions\Get-ProcessLineage.ps1")
}

Describe "Get-ProcessLineage" {
	It "returns the process and everything above it, nearest first" {
		$top = [PSCustomObject]@{ Id = 1; Parent = $null }
		$middle = [PSCustomObject]@{ Id = 2; Parent = $top }

		Get-ProcessLineage -Process ([PSCustomObject]@{ Id = 3; Parent = $middle }) | Should -Be @(3, 2, 1)
	}

	It "ends when a reused process ID leads back into the chain" {
		$first = [PSCustomObject]@{ Id = 1; Parent = $null }
		$second = [PSCustomObject]@{ Id = 2; Parent = $first }
		$first.Parent = $second

		Get-ProcessLineage -Process $second | Should -Be @(2, 1)
	}

	It "starts with the process itself for a real one" {
		@(Get-ProcessLineage -Process (Get-Process -Id $PID))[0] | Should -Be $PID
	}
}
