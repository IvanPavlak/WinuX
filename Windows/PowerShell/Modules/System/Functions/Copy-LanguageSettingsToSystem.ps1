function Copy-LanguageSettingsToSystem {
	<#
	.SYNOPSIS
		Copies the current user's language, keyboard and format settings to the sign-in screen and new user accounts.

	.DESCRIPTION
		Reads `SystemLanguageSettings` from Configuration.psd1 and passes its two switches to
		Copy-UserInternationalSettingsToSystem:

		- WelcomeScreen: the sign-in screen and system accounts get the current user's display
		  language, keyboards and formats.
		- NewUser: accounts created afterwards start with them.

		With both off (or the section absent) it does nothing. Before copying, it resolves the
		`DefaultKeyboardLayoutSet` set with Resolve-LanguageListPlan (when one is configured) and
		skips with a warning when Get-LanguageListDrift reports that the user's language list
		still differs from it, so a half-applied keyboard step is never copied to the sign-in
		screen. A missing cmdlet or a failed copy logs an error. Requires administrator
		privileges. The copy is unconditional otherwise: it does not compare what the sign-in
		screen already has.

	.EXAMPLE
		Copy-LanguageSettingsToSystem
		Copies the current user's international settings to the sign-in screen and new users, as
		SystemLanguageSettings configures.
	#>
	[CmdletBinding()]
	param ()

	$welcomeScreen = [bool](Get-ConfigSetting -Path 'SystemLanguageSettings.WelcomeScreen' -Default $false)
	$newUser = [bool](Get-ConfigSetting -Path 'SystemLanguageSettings.NewUser' -Default $false)

	Write-LogTitle "Copying Language Settings to the Sign-in Screen and New Users"

	if (-not $welcomeScreen -and -not $newUser) {
		Write-LogWarning "SystemLanguageSettings turns both WelcomeScreen and NewUser off - nothing to copy!"
		return
	}

	if (-not (Get-Command -Name 'Copy-UserInternationalSettingsToSystem' -ErrorAction SilentlyContinue)) {
		Write-LogError "Copy-UserInternationalSettingsToSystem is not available on this system - leaving the sign-in screen as-is!"
		return
	}

	$layoutSetName = Get-ConfigSetting -Path 'DefaultKeyboardLayoutSet'
	if (-not [string]::IsNullOrWhiteSpace($layoutSetName) -and (Test-ConfigValue (Get-ConfigSetting -Path 'KeyboardLayoutSets'))) {
		$plan = Resolve-LanguageListPlan -LayoutSet $layoutSetName
		if ($plan) {
			$drift = @(Get-LanguageListDrift -Plan $plan)
			if ($drift.Count -gt 0) {
				Write-LogWarning "Language settings not copied - the language list still differs from the layout set [$layoutSetName]:"
				Write-LogList $drift
				return
			}
		}
	}

	Test-AdminPrivileges

	try {
		Copy-UserInternationalSettingsToSystem -WelcomeScreen $welcomeScreen -NewUser $newUser -ErrorAction Stop
		Write-LogSuccess "Language settings copied (sign-in screen: $welcomeScreen, new users: $newUser)"
		Write-LogWarning "The sign-in screen shows them after the next sign-out"
	}
	catch {
		Write-LogError "Could not copy language settings to the system: $($_.Exception.Message)"
	}
}
