#Requires -Modules Pester

BeforeAll {
	. (Join-Path (Get-RepositoryPath).Modules 'Helper\Functions\Get-MenuRow.ps1')
}

Describe "Get-MenuRow" {
	It "shows <Expected> when <Open> are open" -ForEach @(
		@{ Open = $null; Expected = 0, 1, 2, 3, 4, 5 }
		@{ Open = @(); Expected = 0, 4 }
		@{ Open = @(0); Expected = 0, 1, 3, 4 }
		@{ Open = @(0, 1); Expected = 0, 1, 2, 3, 4 }
		@{ Open = @(1); Expected = 0, 4 }
		@{ Open = @(4); Expected = 0, 4, 5 }
	) {
		@(Get-MenuRow -Depth 0, 1, 2, 1, 0, 1 -Open $Open) | Should -Be $Expected
	}

	It "shows every option of a menu without groups" {
		@(Get-MenuRow -Depth 0, 0, 0 -Open @()) | Should -Be @(0, 1, 2)
		@(Get-MenuRow -Depth @() -Open @()).Count | Should -Be 0
	}
}
