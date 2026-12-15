function Set-DisplayLanguage {
	<#
    .SYNOPSIS
        Sets the Windows display language.

    .DESCRIPTION
        Reads available display languages from `DisplayLanguages` in Configuration.psd1 (a map of
        friendly name to language tag, e.g. "English (US)" = "en-US").
        When called with a language name (a `DisplayLanguages` key), sets that display language.
        When called without arguments, shows an interactive menu of available languages; Enter
        selects `DefaultDisplayLanguage`.

        Sets the display language through the display language override
        (Set-WinUILanguageOverride) and never reads or writes the user language list, which
        belongs to Set-KeyboardLayouts. "Already set" means the override equals the target and
        its language pack is installed (Get-InstalledLanguage). A missing pack is installed
        first with Install-LanguagePack (Install-Language, run in Windows PowerShell), which is
        the only path that requires administrator privileges. A missing cmdlet or a failed install logs an error and leaves the override
        alone. The override is read back afterwards; a sign-out is needed for it to take full
        effect.

        When the target language is not a language of the `DefaultKeyboardLayoutSet` set, a
        warning says so: Windows may add the display language to the language list, which the
        keyboard step then removes again.

    .PARAMETER Language
        Language name as defined in `DisplayLanguages` in Configuration.psd1 (the key, e.g.
        "English (US)", not the tag "en-US"). Omit to show the interactive menu.

    .EXAMPLE
        Set-DisplayLanguage
        Shows the display language selection menu.

    .EXAMPLE
        Set-DisplayLanguage -Language "English (US)"
        Sets the display language to the tag configured for "English (US)" (e.g. en-US).
    #>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[string]$Language
	)

	$displayLanguages = Get-ConfigSetting -Path 'DisplayLanguages'
	if (-not (Confirm-ConfigValue $displayLanguages "DisplayLanguages not configured - leaving display language as-is!")) {
		return
	}

	$languageOptions = @($displayLanguages.Keys)
	$defaultLanguageName = Get-ConfigSetting -Path 'DefaultDisplayLanguage'
	$targetLanguageName = ""

	if (-not [string]::IsNullOrWhiteSpace($Language)) {
		if ($languageOptions -contains $Language) {
			$targetLanguageName = $Language
		}
		else {
			Write-LogError "Display Language [$Language] not found in configuration!"
			return
		}
	}
	else {
		$resolveParams = @{
			OptionList               = $languageOptions
			MenuTitle                = "[Available Display Languages]"
			PromptMessage            = "Select a display language (or press Enter for default [$defaultLanguageName])"
			AllowEmptyPromptResponse = $true
		}

		$selectedLanguageName = Resolve-Selection @resolveParams

		if ([string]::IsNullOrWhiteSpace($selectedLanguageName)) {
			$targetLanguageName = $defaultLanguageName
		}
		else {
			$targetLanguageName = $selectedLanguageName
		}
	}

	$targetLanguage = [string]$displayLanguages[$targetLanguageName]
	if ([string]::IsNullOrWhiteSpace($targetLanguage)) {
		Write-LogError "Display Language [$targetLanguageName] not found in configuration!"
		return
	}

	Write-LogTitle "Setting Windows Display Language to [$targetLanguage]"

	foreach ($commandName in @('Get-InstalledLanguage', 'Get-WinUILanguageOverride', 'Set-WinUILanguageOverride')) {
		if (-not (Get-Command -Name $commandName -ErrorAction SilentlyContinue)) {
			Write-LogError "$commandName is not available on this system - leaving display language as-is!"
			return
		}
	}

	# The layout set owns the language list; a display language outside it is worth a word.
	$layoutSetName = Get-ConfigSetting -Path 'DefaultKeyboardLayoutSet'
	if (-not [string]::IsNullOrWhiteSpace($layoutSetName) -and (Test-ConfigValue (Get-ConfigSetting -Path 'KeyboardLayoutSets'))) {
		$plan = Resolve-LanguageListPlan -LayoutSet $layoutSetName
		if ($plan -and -not (@($plan.Languages | ForEach-Object { [string]$_.LanguageTag }) -contains $targetLanguage)) {
			Write-LogWarning "Display language [$targetLanguage] is not a language of the layout set [$layoutSetName] - Windows may add it to the language list, and Set-KeyboardLayouts removes it again"
		}
	}

	try {
		$installedLanguage = @(foreach ($installedEntry in (Get-InstalledLanguage)) { $installedEntry }) | Where-Object { [string]$_.LanguageId -eq $targetLanguage -and -not [string]::IsNullOrWhiteSpace([string]$_.LanguagePacks) -and [string]$_.LanguagePacks -ne 'None' } | Select-Object -First 1
		$currentOverride = Get-WinUILanguageOverride
		$currentOverrideName = if ($currentOverride) { [string]$currentOverride.Name } else { "" }

		if ($installedLanguage -and $currentOverrideName -eq $targetLanguage) {
			Write-LogWarning "Display language already set to [$targetLanguageName]!"
			return
		}

		if (-not $installedLanguage) {
			if (-not (Get-Command -Name 'Install-Language' -ErrorAction SilentlyContinue)) {
				Write-LogError "Install-Language is not available on this system - cannot install the [$targetLanguage] language pack, leaving display language as-is!"
				return
			}

			Test-AdminPrivileges

			Write-LogStep " Installing the [$targetLanguage] language pack (this can take a while)..."
			try {
				Install-LanguagePack -Language $targetLanguage
			}
			catch {
				Write-LogError "Could not install the [$targetLanguage] language pack: $($_.Exception.Message)"
				return
			}

			$installedLanguage = @(foreach ($installedEntry in (Get-InstalledLanguage)) { $installedEntry }) | Where-Object { [string]$_.LanguageId -eq $targetLanguage -and -not [string]::IsNullOrWhiteSpace([string]$_.LanguagePacks) -and [string]$_.LanguagePacks -ne 'None' } | Select-Object -First 1
			if (-not $installedLanguage) {
				Write-LogError "The [$targetLanguage] language pack is still not installed after the install - leaving display language as-is!"
				return
			}
			Write-LogSuccess "Language pack [$targetLanguage] installed"
		}

		Set-WinUILanguageOverride -Language $targetLanguage

		$verifyOverride = Get-WinUILanguageOverride
		$verifyOverrideName = if ($verifyOverride) { [string]$verifyOverride.Name } else { "" }
		if ($verifyOverrideName -eq $targetLanguage) {
			Write-LogSuccess "Display language successfully set to [$targetLanguageName]!"
			Write-LogWarning "You must sign out and back in for this change to take full effect!"
		}
		else {
			Write-LogError "Display language was attempted to be set but verification failed!"
		}
	}
	catch {
		Write-LogError "An error occurred while setting display language: $($_.Exception.Message)"
	}
}
