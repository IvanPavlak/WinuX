#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Resolve-LanguageListPlan.ps1"

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Resolve-LanguageListPlan" {
	BeforeEach {
		$global:Configuration = @{
			KeyboardLayouts    = @{
				German         = "00000407"
				US             = "00000409"
				"US-Intl"      = "00020409"
				"French-Ext"   = "0001040c"
				Broken         = "409"
			}
			KeyboardLayoutSets = @(
				@{ "German-US" = @("German", "US") }
				@{ "Back-And-Forth" = @("US", "German", "US-Intl") }
				@{ "Low-Word" = @("French-Ext") }
				@{ "Missing-Layout" = @("US", "Klingon") }
				@{ "Bad-Id" = @("Broken") }
			)
		}
		Mock Write-Host { }
		Mock Write-LogError { }
	}

	It "returns the languages, input methods, default and Preload of a set in order" {
		$plan = Resolve-LanguageListPlan -LayoutSet "German-US"

		$plan.LayoutSet | Should -Be "German-US"
		@($plan.Languages).Count | Should -Be 2
		$plan.Languages[0].LanguageTag | Should -Be "de-DE"
		(@($plan.Languages[0].InputMethodTips) -join ',') | Should -Be "0407:00000407"
		$plan.Languages[1].LanguageTag | Should -Be "en-US"
		(@($plan.Languages[1].InputMethodTips) -join ',') | Should -Be "0409:00000409"
		$plan.DefaultInputMethodTip | Should -Be "0407:00000407"
		(@($plan.Preload) -join ',') | Should -Be "00000407,00000409"
		Should -Invoke Write-LogError -Times 0
	}

	It "groups a layout under the first position of a language the set returns to" {
		$plan = Resolve-LanguageListPlan -LayoutSet "Back-And-Forth"

		(@($plan.Languages | ForEach-Object { $_.LanguageTag }) -join ',') | Should -Be "en-US,de-DE"
		(@($plan.Languages[0].InputMethodTips) -join ',') | Should -Be "0409:00000409,0409:00020409"
		$plan.DefaultInputMethodTip | Should -Be "0409:00000409"
		(@($plan.Preload) -join ',') | Should -Be "00000409,00020409,00000407"
	}

	It "takes the language from the low word of the layout id and upper-cases the id" {
		$plan = Resolve-LanguageListPlan -LayoutSet "Low-Word"

		$plan.Languages[0].LanguageTag | Should -Be "fr-FR"
		(@($plan.Languages[0].InputMethodTips) -join ',') | Should -BeExactly "040C:0001040C"
	}

	It "logs an error and returns nothing for <Case>" -TestCases @(
		@{ Case = "a set that is not configured"; SetName = "Nope" }
		@{ Case = "a layout missing from KeyboardLayouts"; SetName = "Missing-Layout" }
		@{ Case = "a layout id that is not eight hexadecimal digits"; SetName = "Bad-Id" }
	) {
		param($Case, $SetName)

		Resolve-LanguageListPlan -LayoutSet $SetName | Should -BeNullOrEmpty

		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "never writes to the host" {
		Resolve-LanguageListPlan -LayoutSet "German-US" | Out-Null

		Should -Invoke Write-Host -Times 0
	}
}
