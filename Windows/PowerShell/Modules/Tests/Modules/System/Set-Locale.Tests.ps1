#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The International cmdlets may be missing on a CI runner, and the real ones must never run
	# here: script-scope stubs shadow them, and every test mocks the stubs.
	function script:Set-Culture { [CmdletBinding()] param($CultureInfo) }
	function script:Get-WinHomeLocation { [CmdletBinding()] param() }
	function script:Set-WinHomeLocation { [CmdletBinding()] param($GeoId) }

	# The unconfigured-section guards warn through Confirm-ConfigValue (Helper);
	# dot-source it (and its Test-ConfigValue dependency) so the Write-LogWarning
	# mocks in these tests apply to the guard's warning.
	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Confirm-ConfigValue.ps1"

	. "$ModuleRoot\Helper\Functions\Get-OrderedNames.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Set-Locale.ps1"

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Set-Locale" {
	BeforeEach {
		$global:Configuration = @{
			Locales       = @(
				@{ "German" = @{ Code = "de-DE"; GeoId = 94; Formats = @{ ShortDate = "dd.MM.yyyy"; LongTime = "HH:mm:ss" } } }
				@{ "English (US)" = @{ Code = "en-US"; GeoId = 244 } }
			)
			DefaultLocale = "German"
		}

		$script:Culture = "de-DE"
		Mock Get-Culture { [PSCustomObject]@{ Name = $script:Culture } }
		Mock Set-Culture { $script:Culture = [string]$CultureInfo }

		$script:GeoId = 94
		Mock Get-WinHomeLocation { [PSCustomObject]@{ GeoId = $script:GeoId; HomeLocation = "Germany" } }
		Mock Set-WinHomeLocation { }

		$script:Formats = @{ sShortDate = "dd.MM.yyyy"; sLongDate = "dddd, d. MMMM yyyy"; sShortTime = "HH:mm"; sTimeFormat = "HH:mm:ss" }
		Mock Get-ItemProperty { [PSCustomObject]$script:Formats } -ParameterFilter { $Path -eq "HKCU:\Control Panel\International" }
		Mock Set-ItemProperty { }

		Mock Test-AdminPrivileges { }
		Mock Resolve-Selection { "" }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "returns when requested locale is not configured" {
		{ Set-Locale -Locale "Klingon" } | Should -Not -Throw
		Should -Invoke Write-LogError -Times 1
		Should -Invoke Set-Culture -Times 0
	}

	It "returns with a warning and no menu when Locales is empty (empty base)" {
		$global:Configuration = @{
			Locales       = @()
			DefaultLocale = ""
		}

		{ Set-Locale } | Should -Not -Throw

		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -match "Locales not configured" }
		Should -Invoke Resolve-Selection -Times 0
	}

	It "changes nothing and reports already set when culture, home location and formats match" {
		Set-Locale -Locale "German"

		Should -Invoke Set-Culture -Times 0
		Should -Invoke Set-WinHomeLocation -Times 0
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*already set*" }
	}

	It "never checks for administrator privileges" {
		Set-Locale -Locale "German"

		Should -Invoke Test-AdminPrivileges -Times 0
	}

	It "sets a wrong home location even when the culture is right" {
		$script:GeoId = 244

		Set-Locale -Locale "German"

		Should -Invoke Set-Culture -Times 0
		Should -Invoke Set-WinHomeLocation -Times 1 -Exactly -ParameterFilter { $GeoId -eq 94 }
	}

	It "falls back to the Geo registry value when Set-WinHomeLocation fails" {
		$script:GeoId = 244
		Mock Set-WinHomeLocation { throw "not supported" }

		Set-Locale -Locale "German"

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -like "*International\Geo" -and $Name -eq "Nation" -and $Value -eq 94 }
	}

	It "sets the culture when it differs" {
		$script:Culture = "en-US"

		Set-Locale -Locale "German"

		Should -Invoke Set-Culture -Times 1 -Exactly -ParameterFilter { $CultureInfo -eq "de-DE" }
	}

	It "writes a wrong format even when the culture is right, and only that one" {
		$script:Formats.sShortDate = "d.M.yyyy"

		Set-Locale -Locale "German"

		Should -Invoke Set-Culture -Times 0
		Should -Invoke Set-ItemProperty -Times 1 -Exactly
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "sShortDate" -and $Value -eq "dd.MM.yyyy" }
	}

	It "compares formats case-sensitively" {
		$script:Formats.sTimeFormat = "hh:mm:ss"

		Set-Locale -Locale "German"

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "sTimeFormat" -and $Value -eq "HH:mm:ss" }
	}

	It "writes the formats after Set-Culture, which resets them" {
		$script:Culture = "en-US"
		# Set-Culture puts the culture's own patterns back; the formats are read after it.
		Mock Set-Culture {
			$script:Culture = [string]$CultureInfo
			$script:Formats.sShortDate = "d.M.yyyy"
			$script:Formats.sTimeFormat = "H:mm:ss"
		}

		Set-Locale -Locale "German"

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "sShortDate" -and $Value -eq "dd.MM.yyyy" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "sTimeFormat" -and $Value -eq "HH:mm:ss" }
	}

	It "writes no format for a locale without Formats" {
		$script:Culture = "en-US"
		$script:GeoId = 244
		$script:Formats.sShortDate = "M/d/yyyy"

		Set-Locale -Locale "English (US)"

		Should -Invoke Set-ItemProperty -Times 0
	}

	It "warns about an unknown Formats key and ignores it" {
		$global:Configuration.Locales[0]["German"].Formats.MediumDate = "d.M.yyyy"

		Set-Locale -Locale "German"

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*MediumDate*" }
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "uses DefaultLocale when Enter is pressed in the menu" {
		$script:Culture = "en-US"

		Set-Locale

		Should -Invoke Resolve-Selection -Times 1 -Exactly
		Should -Invoke Set-Culture -Times 1 -Exactly -ParameterFilter { $CultureInfo -eq "de-DE" }
	}

	It "never writes to the host" {
		$script:Culture = "en-US"

		Set-Locale -Locale "German"

		Should -Invoke Write-Host -Times 0
	}

	It "hands the groups of the section to the menu" {
		$global:Configuration.MenuGroups = @{ Locales = @(, @{ Work = @(, @{ German = "German" }) }) }

		$null = Set-Locale

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { @($OptionGroups).Count -eq 1 -and $OptionGroups[0].ContainsKey("Work") }
	}
}
