#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The International cmdlet may be missing on a CI runner, and the real one must never run
	# here: a script-scope stub shadows it, and every test mocks the stub.
	function script:Copy-UserInternationalSettingsToSystem { [CmdletBinding()] param([bool]$WelcomeScreen, [bool]$NewUser) }

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Resolve-LanguageListPlan.ps1"
	. "$FunctionsPath\Get-LanguageListDrift.ps1"
	. "$FunctionsPath\Copy-LanguageSettingsToSystem.ps1"

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Copy-LanguageSettingsToSystem" {
	BeforeEach {
		$global:Configuration = @{
			SystemLanguageSettings   = @{ WelcomeScreen = $true; NewUser = $true }
			KeyboardLayouts          = @{ German = "00000407"; US = "00000409" }
			KeyboardLayoutSets       = @(@{ "German-US" = @("German", "US") })
			DefaultKeyboardLayoutSet = "German-US"
		}

		$script:Drift = @()
		Mock Get-LanguageListDrift { $script:Drift }
		Mock Copy-UserInternationalSettingsToSystem { }

		Mock Test-AdminPrivileges { }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogList { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "copies to the sign-in screen and new users as an administrator" {
		Copy-LanguageSettingsToSystem

		Should -Invoke Test-AdminPrivileges -Times 1 -Exactly
		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 1 -Exactly -ParameterFilter { $WelcomeScreen -eq $true -and $NewUser -eq $true }
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "passes each switch as configured" {
		$global:Configuration.SystemLanguageSettings = @{ WelcomeScreen = $true; NewUser = $false }

		Copy-LanguageSettingsToSystem

		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 1 -Exactly -ParameterFilter { $WelcomeScreen -eq $true -and $NewUser -eq $false }
	}

	It "does nothing when both switches are off or the section is absent" {
		$global:Configuration.SystemLanguageSettings = @{ WelcomeScreen = $false; NewUser = $false }
		Copy-LanguageSettingsToSystem

		$global:Configuration.Remove('SystemLanguageSettings')
		Copy-LanguageSettingsToSystem

		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 0
		Should -Invoke Test-AdminPrivileges -Times 0
	}

	It "skips with a warning while the language list differs from the default layout set" {
		$script:Drift = @("Language [de-DE] is missing from the language list")

		Copy-LanguageSettingsToSystem

		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*not copied*" }
		Should -Invoke Write-LogList -Times 1 -Exactly
	}

	It "copies without a drift check when no default layout set is configured" {
		$global:Configuration.DefaultKeyboardLayoutSet = ""

		Copy-LanguageSettingsToSystem

		Should -Invoke Get-LanguageListDrift -Times 0
		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 1 -Exactly
	}

	It "logs an error and copies nothing when the cmdlet is missing" {
		Mock Get-Command { } -ParameterFilter { @($Name) -contains 'Copy-UserInternationalSettingsToSystem' }

		Copy-LanguageSettingsToSystem

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Copy-UserInternationalSettingsToSystem -Times 0
	}

	It "logs an error when the copy fails" {
		Mock Copy-UserInternationalSettingsToSystem { throw "access denied" }

		Copy-LanguageSettingsToSystem

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "never writes to the host" {
		Copy-LanguageSettingsToSystem

		Should -Invoke Write-Host -Times 0
	}
}
