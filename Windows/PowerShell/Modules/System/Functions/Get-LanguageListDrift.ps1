function Get-LanguageListDrift {
	<#
	.SYNOPSIS
		Lists every difference between the live Windows language list and a layout set's plan.

	.DESCRIPTION
		Reads the live user language list (Get-WinUserLanguageList) and the default input method
		override (Get-WinDefaultInputMethodOverride) and compares them with a plan from
		Resolve-LanguageListPlan. Returns one line per difference, naming it:

		- a language of the plan missing from the list
		- a language in the list that is not in the plan
		- the languages in a different order
		- a language whose input method tips differ from the plan
		- a default input method other than the plan's first layout

		Returns nothing when the list matches the plan. Comparisons are case-insensitive.
		`HKCU:\Keyboard Layout\Preload` is not compared: Set-KeyboardLayouts writes it, but
		Windows may rewrite it on its own. Changes nothing.

	.PARAMETER Plan
		A plan from Resolve-LanguageListPlan.

	.EXAMPLE
		Get-LanguageListDrift -Plan (Resolve-LanguageListPlan -LayoutSet "German-US")
		Lists how the live language list differs from the German-US set; nothing when it matches.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param (
		[Parameter(Mandatory = $true)]
		[object]$Plan
	)

	$drift = [System.Collections.Generic.List[string]]::new()

	# The cmdlet writes the whole list as one object; foreach unrolls it into its languages.
	$liveLanguages = @(foreach ($liveLanguage in (Get-WinUserLanguageList)) { $liveLanguage })
	$liveTags = @($liveLanguages | ForEach-Object { [string]$_.LanguageTag })
	$plannedTags = @($Plan.Languages | ForEach-Object { [string]$_.LanguageTag })

	foreach ($tag in $plannedTags) {
		if (-not ($liveTags -contains $tag)) {
			$drift.Add("Language [$tag] is missing from the language list")
		}
	}

	foreach ($tag in $liveTags) {
		if (-not ($plannedTags -contains $tag)) {
			$drift.Add("Language [$tag] is in the language list but not in the layout set [$($Plan.LayoutSet)]")
		}
	}

	$sharedLive = @($liveTags | Where-Object { $plannedTags -contains $_ })
	$sharedPlanned = @($plannedTags | Where-Object { $liveTags -contains $_ })
	if (($sharedLive -join ',') -ne ($sharedPlanned -join ',')) {
		$drift.Add("Languages are in the order [$($sharedLive -join ', ')] - expected [$($sharedPlanned -join ', ')]")
	}

	foreach ($plannedLanguage in $Plan.Languages) {
		$liveLanguage = $liveLanguages | Where-Object { [string]$_.LanguageTag -eq [string]$plannedLanguage.LanguageTag } | Select-Object -First 1
		if (-not $liveLanguage) {
			continue
		}

		$liveTips = @($liveLanguage.InputMethodTips | ForEach-Object { [string]$_ })
		$plannedTips = @($plannedLanguage.InputMethodTips | ForEach-Object { [string]$_ })
		if (($liveTips -join ',') -ne ($plannedTips -join ',')) {
			$drift.Add("Language [$($plannedLanguage.LanguageTag)] has the input methods [$($liveTips -join ', ')] - expected [$($plannedTips -join ', ')]")
		}
	}

	$defaultOverride = Get-WinDefaultInputMethodOverride
	$liveDefaultTip = if ($defaultOverride -is [string]) { $defaultOverride } elseif ($defaultOverride) { [string]$defaultOverride.InputMethodTip } else { "" }
	if ($liveDefaultTip -ne [string]$Plan.DefaultInputMethodTip) {
		$shownDefault = if ([string]::IsNullOrWhiteSpace($liveDefaultTip)) { "none" } else { $liveDefaultTip }
		$drift.Add("Default input method is [$shownDefault] - expected [$($Plan.DefaultInputMethodTip)]")
	}

	return $drift.ToArray()
}
