function Get-TranscriptSettings {
	<#
	.SYNOPSIS
		Returns the merged Get-VideoTranscript settings for one site.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript. Layers three sources, later wins, key by key:
		1. the built-in defaults (the same values Configuration.psd1 ships),
		2. the top-level keys of the Transcript section,
		3. the site block of the Transcript section whose name matches -Site, compared
		   case-insensitively (a `YouTube` block matches the site name `Youtube`).

		A site block is any hashtable-valued key of the section; it may set any of the five
		settings and nothing else. A site with no block gets the top-level values, and so does a
		key the block leaves $null or empty: a site block overrides a value, it cannot blank one.

		The result is a hashtable with exactly these keys: OutputRoot, Language, IncludeHeader,
		ParagraphGapSeconds, ParagraphMaxWords.

		A non-boolean IncludeHeader, a ParagraphGapSeconds outside 0 to 3600, a ParagraphMaxWords
		outside 1 to 100000 and an empty Language throw. A key the section or a site block holds
		beyond the five settings is ignored.

	.PARAMETER Site
		The site name the caption tool reports for the video. $null or empty for the top-level
		values only.

	.PARAMETER Configuration
		The configuration to read. Defaults to $global:Configuration.

	.EXAMPLE
		$settings = Get-TranscriptSettings -Site "Youtube"
		$settings.Language   # "en" unless configured otherwise
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter(Position = 0)]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$Site,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$settings = @{
		OutputRoot          = ""
		Language            = "en"
		IncludeHeader       = $true
		ParagraphGapSeconds = 2
		ParagraphMaxWords   = 120
	}
	$known = @($settings.Keys)

	$section = Get-ConfigSetting -Path 'Transcript' -Configuration $Configuration

	if ($section -is [System.Collections.IDictionary]) {
		$siteBlock = $null

		foreach ($key in @($section.Keys)) {
			$value = $section[$key]

			if ($value -is [System.Collections.IDictionary]) {
				if (-not [string]::IsNullOrWhiteSpace($Site) -and [string]$key -ieq $Site) { $siteBlock = $value }
				continue
			}

			if ($known -contains [string]$key -and $null -ne $value) { $settings[[string]$key] = $value }
		}

		if ($null -ne $siteBlock) {
			foreach ($key in @($siteBlock.Keys)) {
				$value = $siteBlock[$key]
				if ($known -notcontains [string]$key -or $null -eq $value) { continue }
				if ($value -is [string] -and [string]::IsNullOrWhiteSpace($value)) { continue }
				$settings[[string]$key] = $value
			}
		}
	}

	if ($settings.IncludeHeader -isnot [bool]) {
		throw "Transcript: IncludeHeader must be `$true or `$false, not [$($settings.IncludeHeader)]."
	}

	if ([string]::IsNullOrWhiteSpace([string]$settings.Language)) {
		throw "Transcript: Language must not be empty."
	}

	$gap = 0.0
	if (-not [double]::TryParse([string]$settings.ParagraphGapSeconds, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$gap) -or $gap -lt 0 -or $gap -gt 3600) {
		throw "Transcript: ParagraphGapSeconds must be a number from 0 to 3600, not [$($settings.ParagraphGapSeconds)]."
	}

	$words = 0
	if (-not [int]::TryParse([string]$settings.ParagraphMaxWords, [ref]$words) -or $words -lt 1 -or $words -gt 100000) {
		throw "Transcript: ParagraphMaxWords must be a whole number from 1 to 100000, not [$($settings.ParagraphMaxWords)]."
	}

	$settings.OutputRoot = [string]$settings.OutputRoot
	$settings.Language = ([string]$settings.Language).Trim()
	$settings.ParagraphGapSeconds = $gap
	$settings.ParagraphMaxWords = $words

	return $settings
}
