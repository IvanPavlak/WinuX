#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. (Join-Path $ModuleRoot "Helper\Functions\Get-UniqueLabel.ps1")
}

Describe "Get-UniqueLabel" {
	It "leaves different labels as they are" {
		Get-UniqueLabel -Label 'Mail', 'Docs' | Should -Be @('Mail', 'Docs')
	}

	It "numbers repeated labels in order, ignoring case" {
		Get-UniqueLabel -Label 'Tab', 'Docs', 'tab', 'Tab' | Should -Be @('Tab', 'Docs', 'tab #2', 'Tab #3')
	}

	It "does not hand out a number another label already has" {
		Get-UniqueLabel -Label 'Tab #2', 'Tab', 'Tab' | Should -Be @('Tab #2', 'Tab', 'Tab #3')
	}

	It "returns nothing for no labels" {
		@(Get-UniqueLabel -Label @()).Count | Should -Be 0
	}
}
