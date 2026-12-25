function Set-Locale {
	<#
    .SYNOPSIS
        Sets the user culture, home location and date and time formats from a configured locale.

    .DESCRIPTION
        Reads available locales from `Locales` in Configuration.psd1 (an ordered list of
        `@{ <Name> = @{ Code; GeoId; Formats } }` entries). When called with a locale name, sets that
        locale. When called without arguments, shows an interactive menu of available locales;
        Enter selects `DefaultLocale`.

        Three settings are compared and applied independently, so a correct culture never hides
        a wrong home location or format:

        - Culture: `Code` with Set-Culture.
        - Home location: `GeoId` with Set-WinHomeLocation, read back with Get-WinHomeLocation
          (falling back to HKCU:\Control Panel\International\Geo when the cmdlet fails).
        - Formats: the optional `Formats` block (`ShortDate`, `LongDate`, `ShortTime`, `LongTime`),
          written to `sShortDate`, `sLongDate`, `sShortTime` and `sTimeFormat` under
          HKCU:\Control Panel\International. Only the keys present are written; they are compared
          case-sensitively and written after Set-Culture, which resets them.

        When nothing differs it reports the locale as already set. The system locale
        (Set-WinSystemLocale) is not changed, and no administrator privileges are needed.

    .PARAMETER Locale
        Locale name as defined in `Locales` in Configuration.psd1 (the entry name, e.g.
        "English (US)", not the culture code "en-US"). Omit to show the interactive menu.

    .EXAMPLE
        Set-Locale
        Shows the locale selection menu.

    .EXAMPLE
        Set-Locale -Locale "English (US)"
        Sets the user culture to the Code configured for "English (US)" (e.g. en-US).
    #>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[string]$Locale
	)

	$locales = Get-ConfigSetting -Path 'Locales'
	if (-not (Confirm-ConfigValue $locales "Locales not configured - leaving system locale as-is!")) {
		return
	}

	$localeOptions = @(Get-OrderedNames $locales)
	$defaultLocaleName = Get-ConfigSetting -Path 'DefaultLocale'
	$targetLocaleName = ""

	if (-not [string]::IsNullOrWhiteSpace($Locale)) {
		if ($localeOptions -contains $Locale) {
			$targetLocaleName = $Locale
		}
		else {
			Write-LogError "Error: Locale [$Locale] not found in the list of configured locales!"
			return
		}
	}
	else {
		$resolveParams = @{
			OptionList               = $localeOptions
			OptionGroups             = @(Get-ConfigSetting -Path 'MenuGroups.Locales' -Default @())
			MenuTitle                = "[Available Locales]"
			PromptMessage            = "Select a locale (or press Enter for default [$defaultLocaleName])"
			AllowEmptyPromptResponse = $true
		}

		$selectedLocaleName = Resolve-Selection @resolveParams

		if ([string]::IsNullOrWhiteSpace($selectedLocaleName)) {
			$targetLocaleName = $defaultLocaleName
		}
		else {
			$targetLocaleName = $selectedLocaleName
		}
	}

	$localeConfig = Get-OrderedEntry $locales $targetLocaleName
	if (-not $localeConfig) {
		Write-LogError "Error: Locale [$targetLocaleName] not found in the list of configured locales!"
		return
	}

	$targetLocale = [string](Get-ConfigSetting -Path 'Code' -Configuration $localeConfig)
	$targetGeoId = Get-ConfigSetting -Path 'GeoId' -Configuration $localeConfig
	$formats = Get-ConfigSetting -Path 'Formats' -Configuration $localeConfig

	# Formats key -> registry value under HKCU:\Control Panel\International
	$formatValueNames = [ordered]@{
		ShortDate = 'sShortDate'
		LongDate  = 'sLongDate'
		ShortTime = 'sShortTime'
		LongTime  = 'sTimeFormat'
	}
	$internationalPath = "HKCU:\Control Panel\International"

	Write-LogTitle "Setting User Culture to $targetLocaleName ($targetLocale)"

	$changed = $false

	try {
		# Culture
		$currentCulture = [string](Get-Culture).Name
		if ($currentCulture -ne $targetLocale) {
			Set-Culture -CultureInfo $targetLocale
			$changed = $true

			$verifyCulture = [string](Get-Culture).Name
			if ($verifyCulture -eq $targetLocale) {
				Write-LogSuccess "Culture set to [$targetLocale]"
			}
			else {
				Write-LogWarning "User culture was attempted to be set but verification failed - current culture reported as [$verifyCulture]"
			}
		}

		# Home location
		if ($null -ne $targetGeoId) {
			$currentGeoId = $null
			try {
				$currentGeoId = (Get-WinHomeLocation).GeoId
			}
			catch {
				Write-LogWarning "Could not read the home location: $_"
			}

			if ([string]$currentGeoId -ne [string]$targetGeoId) {
				$changed = $true
				try {
					Set-WinHomeLocation -GeoId $targetGeoId
					Write-LogSuccess "Home location GeoID set to $targetGeoId ($targetLocaleName)"
				}
				catch {
					Write-LogWarning "Could not set home location via cmdlet: $_"

					try {
						Set-ItemProperty -Path "$internationalPath\Geo" -Name "Nation" -Value $targetGeoId -Type String -Force
						Write-LogSuccess "Home location set via registry"
					}
					catch {
						Write-LogWarning "Could not set home location via registry: $_"
					}
				}
			}
		}

		# Formats, written after Set-Culture (which resets them)
		if ($formats) {
			if ($formats -is [System.Collections.IDictionary]) {
				foreach ($key in @($formats.Keys)) {
					if (-not $formatValueNames.Contains([string]$key)) {
						Write-LogWarning "Formats key [$key] of the locale [$targetLocaleName] is not one of ShortDate, LongDate, ShortTime, LongTime - ignored"
					}
				}
			}

			foreach ($formatKey in $formatValueNames.Keys) {
				$targetFormat = Get-ConfigSetting -Path $formatKey -Configuration $formats
				if ([string]::IsNullOrEmpty([string]$targetFormat)) {
					continue
				}

				$valueName = $formatValueNames[$formatKey]
				$currentFormat = (Get-ItemProperty -Path $internationalPath -Name $valueName -ErrorAction SilentlyContinue).$valueName
				if ([string]$currentFormat -cne [string]$targetFormat) {
					Set-ItemProperty -Path $internationalPath -Name $valueName -Value ([string]$targetFormat) -Type String -Force
					$changed = $true
					Write-LogSuccess "$formatKey format set to [$targetFormat]"
				}
			}
		}

		if ($changed) {
			Write-LogWarning "Some settings may require a sign-out to take full effect"
		}
		else {
			Write-LogWarning "User culture already set to [$targetLocaleName]"
		}
	}
	catch {
		Write-LogError "An error occurred while setting user culture: $_"
	}
}
