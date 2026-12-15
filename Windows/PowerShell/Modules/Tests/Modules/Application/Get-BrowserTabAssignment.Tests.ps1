#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Get-BrowserTabAssignment.ps1"
}

Describe "Get-BrowserTabAssignment" {
	It "gives each URL its preferred tab when nothing competes" {
		$result = Get-BrowserTabAssignment -Candidates @(@(0, 1), @(1, 0)) -TabCount 2

		$result | Should -Be @(0, 1)
	}

	It "moves an earlier URL to another tab it matches when a later URL needs its tab" {
		# Taking the first match in order would leave the second URL missing.
		$result = Get-BrowserTabAssignment -Candidates @(@(0, 1), @(, 0)) -TabCount 2

		$result | Should -Be @(1, 0)
	}

	It "follows a longer chain of moves" {
		$result = Get-BrowserTabAssignment -Candidates @(@(0, 2), @(0, 1), @(, 1)) -TabCount 3

		$result | Should -Be @(2, 0, 1)
	}

	It "never gives one tab to two URLs" {
		$result = Get-BrowserTabAssignment -Candidates @(@(, 0), @(, 0)) -TabCount 1

		$result | Should -Be @(0, -1)
	}

	It "leaves a URL that matches no tab at -1" {
		$result = Get-BrowserTabAssignment -Candidates @(@(), @(, 0)) -TabCount 1

		$result | Should -Be @(-1, 0)
	}

	It "ignores indexes outside the window" {
		$result = Get-BrowserTabAssignment -Candidates @(, @(5, 0)) -TabCount 1

		$result | Should -Be @(0)
	}

	It "returns an empty assignment for no URLs" {
		$result = Get-BrowserTabAssignment -Candidates @() -TabCount 3

		$result.Count | Should -Be 0
	}
}
