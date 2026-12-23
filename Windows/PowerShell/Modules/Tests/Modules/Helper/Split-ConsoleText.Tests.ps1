#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Split-ConsoleText.ps1"
}

Describe "Split-ConsoleText" {
	It "splits <Name>" -ForEach @(
		@{ Name = 'an empty text into one empty row'; Text = ''; Expected = @('') }
		@{ Name = 'nothing off a text that fits exactly'; Text = '12345678'; Expected = @('12345678') }
		@{ Name = 'at the last cell'; Text = '123456789'; Expected = @('12345678', '9') }
		@{ Name = 'at a line break'; Text = "ab`r`ncd`nef"; Expected = @('ab', 'cd', 'ef') }
		@{ Name = 'a tab to the next multiple of eight'; Text = "ab`tc"; Expected = @('ab      ', 'c') }
		@{ Name = 'without color sequences'; Text = '<esc>[32m1234<esc>[0m5678'; Expected = @('12345678') }
	) {
		# Pester cannot write its report with an escape character in the test data
		$rows = @(Split-ConsoleText -Text ($Text -replace '<esc>', [char]27) -Width 8)

		$rows.Count | Should -Be $Expected.Count
		$rows -join '|' | Should -BeExactly ($Expected -join '|')
	}

	It "counts a double-width character as two cells and never cuts it" {
		$wide = [string][char]0x6F22
		$rows = @(Split-ConsoleText -Text "123$wide$wide" -Width 4)

		$rows.Count | Should -Be 2
		$rows[0] | Should -BeExactly '123'
		$rows[1] | Should -BeExactly "$wide$wide"
	}
}
