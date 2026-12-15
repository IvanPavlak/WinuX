function Resolve-LanguageListPlan {
	<#
	.SYNOPSIS
		Resolves a keyboard layout set into the Windows language list it stands for.

	.DESCRIPTION
		Pure: reads `KeyboardLayoutSets` and `KeyboardLayouts` from the configuration and changes
		nothing on the machine. Returns what Set-KeyboardLayouts applies and Get-LanguageListDrift
		compares against:

		- LayoutSet: the set name.
		- Languages: the ordered languages of the list, one object each with LanguageTag and
		  InputMethodTips (`<LANGID>:<KLID>`, e.g. `0407:00000407`).
		- DefaultInputMethodTip: the input method tip of the set's first layout, the default
		  keyboard.
		- Preload: the ordered layout ids for `HKCU:\Keyboard Layout\Preload`, in list order.

		A layout's language is the low word of its keyboard layout id: `00010407` belongs to
		`0407` (de-DE). Languages follow the order of their first layout in the set, so a set that
		returns to an earlier language groups that layout under the language's first position.

		Logs an error and returns nothing when the set is not configured, names a layout missing
		from `KeyboardLayouts`, or a layout id is not eight hexadecimal digits.

	.PARAMETER LayoutSet
		Name of the layout set in `KeyboardLayoutSets` (e.g. "German-US").

	.EXAMPLE
		Resolve-LanguageListPlan -LayoutSet "German-US"
		Returns the plan for the German-US set: de-DE with 0407:00000407, then en-US with 0409:00000409.

	.EXAMPLE
		(Resolve-LanguageListPlan -LayoutSet "German-US").DefaultInputMethodTip
		Returns the default keyboard of the set, 0407:00000407.
	#>
	[CmdletBinding()]
	param (
		[Parameter(Mandatory = $true)]
		[string]$LayoutSet
	)

	$layoutSets = @(Get-ConfigSetting -Path 'KeyboardLayoutSets' -Default @())

	$layoutNames = @(Get-OrderedEntry $layoutSets $LayoutSet | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
	if ($layoutNames.Count -eq 0) {
		Write-LogError "Layout set [$LayoutSet] not found in KeyboardLayoutSets!"
		return
	}

	$languageTags = [System.Collections.Generic.List[string]]::new()
	$tipsByLanguage = @{}
	$defaultTip = $null

	foreach ($layoutName in $layoutNames) {
		$layoutCode = Get-ConfigSetting -Path 'KeyboardLayouts', ([string]$layoutName)
		if ([string]::IsNullOrWhiteSpace([string]$layoutCode)) {
			Write-LogError "Layout [$layoutName] of the set [$LayoutSet] is not in KeyboardLayouts!"
			return
		}

		$layoutCode = ([string]$layoutCode).ToUpperInvariant()
		if ($layoutCode -notmatch '^[0-9A-F]{8}$') {
			Write-LogError "Layout [$layoutName] has the id [$layoutCode] - expected eight hexadecimal digits, e.g. 00000409!"
			return
		}

		$languageId = $layoutCode.Substring(4)
		$languageTag = [System.Globalization.CultureInfo]::GetCultureInfo([int]"0x$languageId").Name
		$inputMethodTip = "${languageId}:${layoutCode}"

		$knownTag = $languageTags | Where-Object { $_ -eq $languageTag } | Select-Object -First 1
		if ($knownTag) {
			$languageTag = $knownTag
		}
		else {
			$languageTags.Add($languageTag)
			$tipsByLanguage[$languageTag] = [System.Collections.Generic.List[string]]::new()
		}

		if (-not ($tipsByLanguage[$languageTag] -contains $inputMethodTip)) {
			$tipsByLanguage[$languageTag].Add($inputMethodTip)
		}

		if (-not $defaultTip) {
			$defaultTip = $inputMethodTip
		}
	}

	$languages = @(foreach ($languageTag in $languageTags) {
			[PSCustomObject]@{
				LanguageTag     = $languageTag
				InputMethodTips = @($tipsByLanguage[$languageTag])
			}
		})

	$preload = @(foreach ($language in $languages) {
			foreach ($tip in $language.InputMethodTips) { ($tip -split ':')[1] }
		})

	return [PSCustomObject]@{
		LayoutSet             = $LayoutSet
		Languages             = $languages
		DefaultInputMethodTip = $defaultTip
		Preload               = $preload
	}
}
