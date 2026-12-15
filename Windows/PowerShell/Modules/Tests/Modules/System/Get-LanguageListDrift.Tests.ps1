#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The International cmdlets may be missing on a CI runner, and the real ones must never run
	# here: script-scope stubs shadow them, and every test mocks the stubs.
	function script:Get-WinUserLanguageList { }
	function script:Get-WinDefaultInputMethodOverride { }

	. "$FunctionsPath\Get-LanguageListDrift.ps1"

	$script:Plan = [PSCustomObject]@{
		LayoutSet             = "German-US"
		Languages             = @(
			[PSCustomObject]@{ LanguageTag = "de-DE"; InputMethodTips = @("0407:00000407") }
			[PSCustomObject]@{ LanguageTag = "en-US"; InputMethodTips = @("0409:00000409") }
		)
		DefaultInputMethodTip = "0407:00000407"
		Preload               = @("00000407", "00000409")
	}
}

Describe "Get-LanguageListDrift" {
	BeforeEach {
		$script:LiveList = @(
			[PSCustomObject]@{ LanguageTag = "de-DE"; InputMethodTips = [System.Collections.Generic.List[string]]@("0407:00000407") }
			[PSCustomObject]@{ LanguageTag = "en-US"; InputMethodTips = [System.Collections.Generic.List[string]]@("0409:00000409") }
		)
		Mock Get-WinUserLanguageList { $script:LiveList }
		Mock Get-WinDefaultInputMethodOverride { [PSCustomObject]@{ InputMethodTip = "0407:00000407"; Description = "German" } }
		Mock Write-Host { }
	}

	It "returns nothing when the list matches the plan" {
		@(Get-LanguageListDrift -Plan $script:Plan).Count | Should -Be 0
	}

	It "compares case-insensitively" {
		$script:LiveList[0].LanguageTag = "DE-de"
		Mock Get-WinDefaultInputMethodOverride { [PSCustomObject]@{ InputMethodTip = "0407:00000407".ToLower() } }

		@(Get-LanguageListDrift -Plan $script:Plan).Count | Should -Be 0
	}

	It "names a missing language" {
		$script:LiveList = @($script:LiveList[0])

		$drift = @(Get-LanguageListDrift -Plan $script:Plan)

		$drift.Count | Should -Be 1
		$drift[0] | Should -BeLike '*`[en-US`]*missing*'
	}

	It "names a language outside the layout set" {
		$script:LiveList += [PSCustomObject]@{ LanguageTag = "fr-FR"; InputMethodTips = [System.Collections.Generic.List[string]]@("040C:0000040C") }

		$drift = @(Get-LanguageListDrift -Plan $script:Plan)

		$drift.Count | Should -Be 1
		$drift[0] | Should -BeLike '*`[fr-FR`]*not in the layout set*'
	}

	It "names a different order" {
		$script:LiveList = @($script:LiveList[1], $script:LiveList[0])

		$drift = @(Get-LanguageListDrift -Plan $script:Plan)

		$drift.Count | Should -Be 1
		$drift[0] | Should -BeLike "*order*en-US, de-DE*de-DE, en-US*"
	}

	It "names a language with other input methods" {
		$script:LiveList[1].InputMethodTips.Add("0409:00020409")

		$drift = @(Get-LanguageListDrift -Plan $script:Plan)

		$drift.Count | Should -Be 1
		$drift[0] | Should -BeLike '*`[en-US`]*input methods*'
	}

	It "names a different default input method, and a missing one" {
		Mock Get-WinDefaultInputMethodOverride { [PSCustomObject]@{ InputMethodTip = "0409:00000409" } }
		@(Get-LanguageListDrift -Plan $script:Plan) | Should -BeLike '*Default input method is `[0409:00000409`]*'

		Mock Get-WinDefaultInputMethodOverride { }
		@(Get-LanguageListDrift -Plan $script:Plan) | Should -BeLike '*Default input method is `[none`]*'
	}

	It "returns one line per difference" {
		$script:LiveList = @(
			[PSCustomObject]@{ LanguageTag = "en-US"; InputMethodTips = [System.Collections.Generic.List[string]]@("0409:00000409") }
			[PSCustomObject]@{ LanguageTag = "fr-FR"; InputMethodTips = [System.Collections.Generic.List[string]]@("040C:0000040C") }
		)
		Mock Get-WinDefaultInputMethodOverride { [PSCustomObject]@{ InputMethodTip = "0409:00000409" } }

		@(Get-LanguageListDrift -Plan $script:Plan).Count | Should -Be 3
	}

	It "only reads and never writes to the host" {
		Get-LanguageListDrift -Plan $script:Plan | Out-Null

		Should -Invoke Get-WinUserLanguageList -Times 1 -Exactly
		Should -Invoke Write-Host -Times 0
	}
}
