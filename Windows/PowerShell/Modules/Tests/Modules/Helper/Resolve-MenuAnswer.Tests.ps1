#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Resolve-MenuAnswer.ps1"
}

Describe "Resolve-MenuAnswer" {
	Context "In a flat menu" {
		It "finds <Expected> for '<Text>'" -ForEach @(
			@{ Text = '2'; Expected = @('Beta') }
			@{ Text = 'gamma'; Expected = @('Gamma') }
			@{ Text = '1, gamma'; Expected = @('Alpha', 'Gamma') }
			@{ Text = '3 1'; Expected = @('Gamma', 'Alpha') }
			@{ Text = '1 alpha 1'; Expected = @('Alpha') }
			@{ Text = ' no, just SHOW '; Expected = @('No, just show') }
		) {
			$answer = Resolve-MenuAnswer -Text $Text -OptionList @('Alpha', 'Beta', 'Gamma', 'No, just show')

			$answer.Picked | Should -Be $Expected
			$answer.Invalid.Count | Should -Be 0
		}

		It "reports what names no option, a number too large for an integer included" {
			$answer = Resolve-MenuAnswer -Text '1 0 9 nope 99999999999999' -OptionList @('Alpha', 'Beta')

			$answer.Picked | Should -Be @('Alpha')
			$answer.Invalid | Should -Be @('0', '9', 'nope', '99999999999999')
		}

		It "reads a number as a position even when an option is named by another number" {
			(Resolve-MenuAnswer -Text '1' -OptionList @('2', '1')).Picked | Should -Be @('2')
		}

		It "picks nothing for an answer of separators" {
			$answer = Resolve-MenuAnswer -Text ' , ' -OptionList @('Alpha')
			$answer.Picked.Count | Should -Be 0
			$answer.Invalid.Count | Should -Be 0
		}
	}

	Context "In a hierarchical menu" {
		BeforeAll {
			$group = [PSCustomObject]@{ Path = '1' }
			$item = [PSCustomObject]@{ Path = '1.1' }
			$script:Lookup = @{ '1' = $group; 'My Group' = $group; '1.1' = $item; 'Item' = $item }
		}

		It "finds paths <Expected> for '<Text>'" -ForEach @(
			@{ Text = '1.1'; Expected = @('1.1') }
			@{ Text = 'my group'; Expected = @('1') }
			@{ Text = 'item 1 1.1'; Expected = @('1.1', '1') }
		) {
			(Resolve-MenuAnswer -Text $Text -LookupMap $Lookup).Picked.Path | Should -Be $Expected
		}

		It "reports an unknown path" {
			(Resolve-MenuAnswer -Text '1.2' -LookupMap $Lookup).Invalid | Should -Be @('1.2')
		}
	}
}
