#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The language pack and International cmdlets may be missing on a CI runner, and the real ones
	# must never run here: script-scope stubs shadow them, and every test mocks the stubs.
	function script:Get-InstalledLanguage { [CmdletBinding()] param([string]$Language) }
	function script:Install-Language { [CmdletBinding()] param([string]$Language, [switch]$CopyToSettings) }
	function script:Get-WinUILanguageOverride { [CmdletBinding()] param() }
	function script:Set-WinUILanguageOverride { [CmdletBinding()] param($Language) }

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Confirm-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Resolve-LanguageListPlan.ps1"
	. "$FunctionsPath\Install-LanguagePack.ps1"
	. "$FunctionsPath\Set-DisplayLanguage.ps1"

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Set-DisplayLanguage" {
	BeforeEach {
		$global:Configuration = @{
			DisplayLanguages         = [ordered]@{
				"English (US)" = "en-US"
				"German"       = "de-DE"
			}
			DefaultDisplayLanguage   = "English (US)"
			KeyboardLayouts          = @{ German = "00000407"; US = "00000409" }
			KeyboardLayoutSets       = @(@{ "German-US" = @("German", "US") })
			DefaultKeyboardLayoutSet = "German-US"
		}

		$script:Installed = @([PSCustomObject]@{ LanguageId = "en-US"; LanguagePacks = "LpCab" })
		Mock Get-InstalledLanguage { $script:Installed }
		Mock Install-LanguagePack { $script:Installed += [PSCustomObject]@{ LanguageId = $Language; LanguagePacks = "LXP" } }

		$script:Override = [PSCustomObject]@{ Name = "de-DE" }
		Mock Get-WinUILanguageOverride { $script:Override }
		Mock Set-WinUILanguageOverride { $script:Override = [PSCustomObject]@{ Name = [string]$Language } }

		Mock Test-AdminPrivileges { }
		Mock Resolve-Selection { "" }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "returns when requested language is not configured" {
		{ Set-DisplayLanguage -Language "Klingon" } | Should -Not -Throw
		Should -Invoke Write-LogError -Times 1
		Should -Invoke Set-WinUILanguageOverride -Times 0
	}

	It "sets the override of an installed language without administrator privileges or an install" {
		Set-DisplayLanguage -Language "English (US)"

		Should -Invoke Set-WinUILanguageOverride -Times 1 -Exactly -ParameterFilter { [string]$Language -eq "en-US" }
		Should -Invoke Install-LanguagePack -Times 0
		Should -Invoke Test-AdminPrivileges -Times 0
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "reports already set when the override matches and the pack is installed" {
		$script:Override = [PSCustomObject]@{ Name = "en-US" }

		Set-DisplayLanguage -Language "English (US)"

		Should -Invoke Set-WinUILanguageOverride -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*already set*" }
	}

	It "installs a missing pack as administrator, then sets the override" {
		Set-DisplayLanguage -Language "German"

		Should -Invoke Test-AdminPrivileges -Times 1 -Exactly
		Should -Invoke Install-LanguagePack -Times 1 -Exactly -ParameterFilter { $Language -eq "de-DE" }
		Should -Invoke Set-WinUILanguageOverride -Times 1 -Exactly -ParameterFilter { [string]$Language -eq "de-DE" }
	}

	It "does not count an entry without a language pack as installed" {
		$script:Installed = @([PSCustomObject]@{ LanguageId = "en-US"; LanguagePacks = "None" })

		Set-DisplayLanguage -Language "English (US)"

		Should -Invoke Install-LanguagePack -Times 1 -Exactly
	}

	It "logs an error and leaves the override alone when the install fails" {
		Mock Install-LanguagePack { throw "download failed" }

		Set-DisplayLanguage -Language "German"

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Set-WinUILanguageOverride -Times 0
	}

	It "logs an error and leaves the override alone when the pack is still missing after the install" {
		Mock Install-LanguagePack { }

		Set-DisplayLanguage -Language "German"

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Set-WinUILanguageOverride -Times 0
	}

	It "logs an error and returns without writing when <Command> is missing" -TestCases @(
		@{ Command = "Get-InstalledLanguage"; Target = "English (US)" }
		@{ Command = "Install-Language"; Target = "German" }
	) {
		param($Command, $Target)
		$script:MissingCommand = $Command
		# A default mock, not a filtered one: the function also asks for the commands that are present.
		Mock Get-Command { if (@($Name) -notcontains $script:MissingCommand) { [PSCustomObject]@{ Name = @($Name)[0] } } }

		Set-DisplayLanguage -Language $Target

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Set-WinUILanguageOverride -Times 0
		Should -Invoke Install-LanguagePack -Times 0
	}

	It "logs an error when the override does not read back" {
		Mock Set-WinUILanguageOverride { }

		Set-DisplayLanguage -Language "English (US)"

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "warns when the display language is not a language of the default layout set" {
		$global:Configuration.DisplayLanguages["French"] = "fr-FR"
		$script:Installed += [PSCustomObject]@{ LanguageId = "fr-FR"; LanguagePacks = "LXP" }

		Set-DisplayLanguage -Language "French"

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*not a language of the layout set*" }
	}

	It "does not warn about a display language the layout set holds" {
		Set-DisplayLanguage -Language "English (US)"

		Should -Invoke Write-LogWarning -Times 0 -ParameterFilter { $Message -like "*not a language of the layout set*" }
	}

	It "uses DefaultDisplayLanguage when Enter is pressed in the menu" {
		Set-DisplayLanguage

		Should -Invoke Resolve-Selection -Times 1 -Exactly
		Should -Invoke Set-WinUILanguageOverride -Times 1 -Exactly -ParameterFilter { [string]$Language -eq "en-US" }
	}

	It "never writes to the host" {
		Set-DisplayLanguage -Language "German"

		Should -Invoke Write-Host -Times 0
	}
}
