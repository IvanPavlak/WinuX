function Set-KeyboardLayouts {
	<#
	.SYNOPSIS
		Configures keyboard layouts from predefined layout sets.

	.DESCRIPTION
		Reads layout sets from `KeyboardLayoutSets` in Configuration.psd1 (e.g. "Gaming", "Development").
		Each set is a named, ordered list of layout names, each mapped to its keyboard layout id
		through `KeyboardLayouts`.
		When called with a layout set name, applies that set.
		When called without arguments, shows an interactive menu of available layout sets; Enter
		selects `DefaultKeyboardLayoutSet`.

		Resolves the set with Resolve-LanguageListPlan and compares it with the live list through
		Get-LanguageListDrift. No drift and no -Override means the set is already configured and
		nothing is written. Otherwise it builds a new user language list holding exactly the
		set's languages and input methods, in order (languages outside the set are removed),
		applies it with one Set-WinUserLanguageList call, sets the default input method override
		to the set's first layout, and rewrites HKCU:\Keyboard Layout\Preload for legacy
		applications. The display language override is read before the list write and restored
		when the write cleared it, so switching layout sets never changes the interface language.
		The drift is read again afterwards: success is logged only when none is left, otherwise
		an error lists what still differs.

	.PARAMETER LayoutSet
		Name of the layout set to install (e.g. "Gaming"). Omit to show the interactive menu.

	.PARAMETER Override
		Force reconfiguration even if the layout set is already active.

	.EXAMPLE
		Set-KeyboardLayouts
		Shows the layout set selection menu.

	.EXAMPLE
		Set-KeyboardLayouts -LayoutSet "Gaming"
		Installs the Gaming layout set.
	#>
	[CmdletBinding()]
	param (
		[Parameter(Mandatory = $false)]
		[string]$LayoutSet,

		[Parameter(Mandatory = $false)]
		[switch]$Override
	)

	$layoutSets = Get-ConfigSetting -Path 'KeyboardLayoutSets'
	$allLayouts = Get-ConfigSetting -Path 'KeyboardLayouts'
	if (-not (Confirm-ConfigValue $layoutSets "KeyboardLayoutSets not configured - leaving input layouts as-is!")) {
		return
	}
	if (-not (Confirm-ConfigValue $allLayouts "KeyboardLayouts not configured - leaving input layouts as-is!")) {
		return
	}

	$defaultSetName = Get-ConfigSetting -Path 'DefaultKeyboardLayoutSet'
	$targetSetName = ""

	$layoutSetOptions = @(Get-OrderedNames $layoutSets)

	if (-not [string]::IsNullOrWhiteSpace($LayoutSet)) {
		if ($layoutSetOptions -contains $LayoutSet) {
			$targetSetName = $LayoutSet
		}
		else {
			Write-LogError "Error: Layout set [$LayoutSet] not found in configuration!"
			return
		}
	}
	else {
		$resolveParams = @{
			OptionList               = $layoutSetOptions
			OptionGroups             = @(Get-ConfigSetting -Path 'MenuGroups.KeyboardLayoutSets' -Default @())
			MenuTitle                = "[Available Keyboard Layout Sets]"
			PromptMessage            = "Select a layout set (or press Enter for default [$defaultSetName])"
			AllowEmptyPromptResponse = $true
		}

		$selectedSetName = Resolve-Selection @resolveParams

		if ([string]::IsNullOrWhiteSpace($selectedSetName)) {
			$targetSetName = $defaultSetName
		}
		else {
			$targetSetName = $selectedSetName
		}
	}

	if ([string]::IsNullOrWhiteSpace($targetSetName)) {
		Write-LogError "Error: No layout set selected and DefaultKeyboardLayoutSet is empty."
		return
	}

	$plan = Resolve-LanguageListPlan -LayoutSet $targetSetName
	if (-not $plan) {
		return
	}

	Write-LogTitle "Setting Keyboard Layouts to the [$targetSetName] set" -BlankLineAfter

	try {
		$drift = @(Get-LanguageListDrift -Plan $plan)

		if ($drift.Count -eq 0 -and -not $Override) {
			Write-LogWarning "Keyboard layouts already configured to the '$targetSetName' set" -NoLeadingNewline
			return
		}

		if ($drift.Count -gt 0) {
			Write-LogStep " The language list differs from the set:" -NoLeadingNewline
			Write-LogList $drift
		}

		# The list write may clear the display language override; read it first so it can be restored.
		$uiLanguageOverride = Get-WinUILanguageOverride
		$uiLanguageName = if ($uiLanguageOverride) { [string]$uiLanguageOverride.Name } else { "" }

		# One new list, holding exactly the set's languages and input methods in order. Each entry
		# comes from New-WinUserLanguageList, so the list never has to be constructed by type.
		$languageList = $null
		foreach ($plannedLanguage in $plan.Languages) {
			$created = New-WinUserLanguageList -Language $plannedLanguage.LanguageTag
			if ($null -eq $languageList) {
				$languageList = $created
				$entry = @($languageList)[0]
			}
			else {
				$entry = @($created)[0]
				$languageList.Add($entry)
			}

			$entry.InputMethodTips.Clear()
			foreach ($tip in $plannedLanguage.InputMethodTips) {
				$entry.InputMethodTips.Add($tip)
			}
		}

		Write-LogStep " Applying new keyboard layout configuration..."
		Set-WinUserLanguageList -LanguageList $languageList -Force -WarningAction SilentlyContinue

		Set-WinDefaultInputMethodOverride -InputTip $plan.DefaultInputMethodTip

		# Also update the Preload registry for legacy application compatibility
		$preloadPath = "HKCU:\Keyboard Layout\Preload"
		if (-not (Test-Path $preloadPath)) {
			New-Item -Path $preloadPath -Force | Out-Null
		}

		$existingPreload = Get-ItemProperty -Path $preloadPath -ErrorAction SilentlyContinue
		if ($existingPreload) {
			$existingPreload.PSObject.Properties |
				Where-Object { $_.Name -match '^\d+$' } |
				ForEach-Object {
					Remove-ItemProperty -Path $preloadPath -Name $_.Name -Force
				}
		}

		for ($i = 0; $i -lt $plan.Preload.Count; $i++) {
			Set-ItemProperty -Path $preloadPath -Name ($i + 1).ToString() -Value $plan.Preload[$i] -Force
		}

		if (-not [string]::IsNullOrWhiteSpace($uiLanguageName)) {
			$overrideAfter = Get-WinUILanguageOverride
			$overrideAfterName = if ($overrideAfter) { [string]$overrideAfter.Name } else { "" }
			if ($overrideAfterName -ne $uiLanguageName) {
				Set-WinUILanguageOverride -Language $uiLanguageName
				Write-LogWarning "The language list write changed the display language override - restored [$uiLanguageName]"
			}
		}

		Write-LogTitle "Final Configuration" -BlankLineAfter
		$layoutIndex = 1
		foreach ($layoutCode in $plan.Preload) {
			$layoutName = ($allLayouts.GetEnumerator() | Where-Object { [string]$_.Value -eq $layoutCode } | Select-Object -First 1).Name
			if (-not $layoutName) { $layoutName = "Unknown" }
			Write-LogStep " ${layoutIndex}: $layoutCode ($layoutName)" -NoLeadingNewline
			$layoutIndex++
		}

		$driftLeft = @(Get-LanguageListDrift -Plan $plan)
		if ($driftLeft.Count -gt 0) {
			Write-LogError "Keyboard layouts were applied, but the language list still differs from the '$targetSetName' set:"
			Write-LogList $driftLeft
			return
		}

		Write-LogSuccess "Keyboard layouts configured successfully!"
		Write-LogWarning "You may need to log off and back on for changes to take effect"
	}
	catch {
		Write-LogError "An error occurred while configuring keyboard layouts: $_"
	}
}
