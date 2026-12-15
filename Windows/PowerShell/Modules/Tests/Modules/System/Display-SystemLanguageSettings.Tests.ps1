#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The International cmdlets may be missing on a CI runner: script-scope stubs shadow them,
	# and every test mocks the stubs.
	function script:Get-WinUILanguageOverride { [CmdletBinding()] param() }
	function script:Get-WinDefaultInputMethodOverride { [CmdletBinding()] param() }
	function script:Get-WinUserLanguageList { [CmdletBinding()] param() }
	function script:Get-WinSystemLocale { [CmdletBinding()] param() }
	function script:Get-WinHomeLocation { [CmdletBinding()] param() }

	. "$FunctionsPath\Display-SystemLanguageSettings.ps1"
}

Describe "Display-SystemLanguageSettings" {
	BeforeEach {
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogList { }
		Mock Get-WinUILanguageOverride { [PSCustomObject]@{ Name = "en-US" } }
		Mock Get-WinDefaultInputMethodOverride { [PSCustomObject]@{ InputMethodTip = "0407:00000407"; Description = "German" } }
		Mock Get-WinUserLanguageList { @([PSCustomObject]@{ LanguageTag = "de-DE"; InputMethodTips = @("0407:00000407") }, [PSCustomObject]@{ LanguageTag = "en-US"; InputMethodTips = @("0409:00000409") }) }
		Mock Get-WinSystemLocale { [PSCustomObject]@{ Name = "en-US" } }
		Mock Get-Culture { [PSCustomObject]@{ Name = "de-DE" } }
		Mock Get-UICulture { [PSCustomObject]@{ Name = "en-GB" } }
		Mock Get-WinHomeLocation { [PSCustomObject]@{ GeoId = 94; HomeLocation = "Germany" } }
		Mock Get-ItemProperty { [PSCustomObject]@{ sShortDate = "dd.MM.yyyy"; sLongDate = "dddd, d. MMMM yyyy"; sShortTime = "HH:mm"; sTimeFormat = "HH:mm:ss" } } -ParameterFilter { $Path -eq "HKCU:\Control Panel\International" }
	}

	It "queries every language, keyboard, locale and culture source" {
		{ Display-SystemLanguageSettings } | Should -Not -Throw
		Should -Invoke Get-WinUILanguageOverride -Times 1
		Should -Invoke Get-WinDefaultInputMethodOverride -Times 1
		Should -Invoke Get-WinUserLanguageList -Times 1
		Should -Invoke Get-WinSystemLocale -Times 1
		Should -Invoke Get-Culture -Times 1
		Should -Invoke Get-WinHomeLocation -Times 1
	}

	It "shows the display language override and the language list under their own labels" {
		Display-SystemLanguageSettings

		Should -Invoke Write-LogStep -ParameterFilter { $Message -like "*Display Language*" }
		Should -Invoke Write-LogStep -ParameterFilter { $Message -like "*Language List*" }
		Should -Invoke Write-LogStep -Times 6 -Exactly -ParameterFilter { $Message -like " [[]*" -and $Style -eq "Title" }
		Should -Invoke Write-LogList -ParameterFilter { @($Items) -contains "Override: en-US" -and @($Items) -contains "In effect: en-GB" }
		Should -Invoke Write-LogList -ParameterFilter { @($Items) -contains "de-DE: 0407:00000407" }
	}

	It "shows none when no display language override is set" {
		Mock Get-WinUILanguageOverride { }

		Display-SystemLanguageSettings

		Should -Invoke Write-LogList -ParameterFilter { @($Items) -contains "Override: none" }
	}

	It "never writes to the host" {
		Display-SystemLanguageSettings

		Should -Invoke Write-Host -Times 0
	}
}
