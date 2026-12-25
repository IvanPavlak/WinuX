#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Test-WindowLockMatch.ps1"
	. (Join-Path $ModuleRoot "System\Functions\Test-WindowTitleMatch.ps1")
}

Describe "Test-WindowLockMatch" {
	It "matches <Pattern> against <Title> (<ProcessName>) => <Expected>" -ForEach @(
		@{ Pattern = 'YouTube'; ProcessName = 'firefox'; Title = 'A song - YouTube - Mozilla Firefox'; Expected = $true }
		@{ Pattern = '*YouTube*'; ProcessName = 'firefox'; Title = 'A song - YouTube - Mozilla Firefox'; Expected = $true }
		@{ Pattern = 'Docs|Mail'; ProcessName = 'firefox'; Title = 'Mail - Mozilla Firefox'; Expected = $true }
		@{ Pattern = 'MyPlayer'; ProcessName = 'MyPlayer'; Title = 'A song'; Expected = $true }
		@{ Pattern = 'Song (Live)'; ProcessName = 'firefox'; Title = 'Song (Live) - YouTube'; Expected = $true }
		@{ Pattern = 'C++'; ProcessName = 'Code'; Title = 'C++ notes'; Expected = $true }
		@{ Pattern = 'YouTube'; ProcessName = 'firefox'; Title = 'Mail - Mozilla Firefox'; Expected = $false }
	) {
		Test-WindowLockMatch -Window ([PSCustomObject]@{ ProcessName = $ProcessName; Title = $Title }) -Pattern $Pattern | Should -Be $Expected
	}
}
