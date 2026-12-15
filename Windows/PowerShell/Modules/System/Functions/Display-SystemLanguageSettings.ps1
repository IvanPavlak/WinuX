function Display-SystemLanguageSettings {
	<#
	.SYNOPSIS
		Displays the current display language, keyboards, locale, culture and formats.

	.DESCRIPTION
		Prints one section per setting, each under the name of the mechanism that holds it:
		- Display Language: the override from `Get-WinUILanguageOverride` (or "none") and the language
		  in effect for this session (`Get-UICulture`)
		- Default Input Method: the override from `Get-WinDefaultInputMethodOverride` (or "none")
		- Language List (keyboards): each language of `Get-WinUserLanguageList` with its input methods
		- System Locale: `Get-WinSystemLocale`
		- User Culture: `Get-Culture`, with the four date and time patterns read from
		  HKCU:\Control Panel\International
		- Home Location: `Get-WinHomeLocation`
		Changes nothing.

	.EXAMPLE
		Display-SystemLanguageSettings
		Prints the current language, keyboard, locale and culture information.
	#>
	Write-LogTitle "System Language Settings"

	$uiLanguageOverride = Get-WinUILanguageOverride
	$uiLanguageName = if ($uiLanguageOverride) { [string]$uiLanguageOverride.Name } else { "none" }
	Write-LogStep " [Display Language]" -Style Title
	Write-LogList @("Override: $uiLanguageName", "In effect: $((Get-UICulture).Name)")

	$defaultInputMethod = Get-WinDefaultInputMethodOverride
	$defaultInputMethodTip = if ($defaultInputMethod -is [string]) { $defaultInputMethod } elseif ($defaultInputMethod) { "$($defaultInputMethod.InputMethodTip) ($($defaultInputMethod.Description))" } else { "none" }
	Write-LogStep " [Default Input Method]" -Style Title
	Write-LogList @($defaultInputMethodTip)

	Write-LogStep " [Language List (keyboards)]" -Style Title
	# The cmdlet writes the whole list as one object; foreach unrolls it into its languages.
	Write-LogList @(foreach ($language in (Get-WinUserLanguageList)) { "$($language.LanguageTag): $(@($language.InputMethodTips) -join ', ')" })

	$systemLocale = Get-WinSystemLocale
	Write-LogStep " [System Locale]" -Style Title
	Write-LogList @("$($systemLocale.Name)")

	# The formats are read from the registry, not from Get-Culture, which keeps the culture this
	# session started with and so misses a change made a moment ago.
	$culture = Get-Culture
	$formats = Get-ItemProperty -Path "HKCU:\Control Panel\International" -ErrorAction SilentlyContinue
	Write-LogStep " [User Culture]" -Style Title
	Write-LogList @("$($culture.Name)", "Short date: $($formats.sShortDate)", "Long date: $($formats.sLongDate)", "Short time: $($formats.sShortTime)", "Long time: $($formats.sTimeFormat)")

	$homeLocation = Get-WinHomeLocation
	Write-LogStep " [Home Location]" -Style Title
	Write-LogList @("$($homeLocation.HomeLocation) ($($homeLocation.GeoId))")
}
