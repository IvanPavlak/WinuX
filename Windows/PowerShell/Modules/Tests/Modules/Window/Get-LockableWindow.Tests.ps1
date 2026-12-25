#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Get-LockableWindow.ps1"

	function Get-VisibleWindowProcess { }
}

Describe "Get-LockableWindow" {
	It "returns one object per window of every process" {
		Mock Get-VisibleWindowProcess {
			[PSCustomObject]@{ ProcessName = 'firefox'; Id = 1; Windows = @([PSCustomObject]@{ Handle = 11; Title = 'Mail' }, [PSCustomObject]@{ Handle = 12; Title = 'Docs' }) }
			[PSCustomObject]@{ ProcessName = 'Code'; Id = 2; Windows = @([PSCustomObject]@{ Handle = 21; Title = 'MyRepo' }) }
		}

		$windows = @(Get-LockableWindow)

		$windows.Handle | Should -Be @(11, 12, 21)
		$windows[1].ProcessId | Should -Be 1
		$windows[1].ProcessName | Should -Be 'firefox'
		$windows[1].Title | Should -Be 'Docs'
	}

	It "leaves Windows Terminal out" {
		Mock Get-VisibleWindowProcess {
			[PSCustomObject]@{ ProcessName = 'WindowsTerminal'; Id = 1; Windows = @([PSCustomObject]@{ Handle = 11; Title = 'pwsh' }) }
		}

		@(Get-LockableWindow).Count | Should -Be 0
	}
}
