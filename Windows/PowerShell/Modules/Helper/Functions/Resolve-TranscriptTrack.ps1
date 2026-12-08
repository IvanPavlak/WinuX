function Resolve-TranscriptTrack {
	<#
	.SYNOPSIS
		Picks the caption track of a video for one language.

	.DESCRIPTION
		Pure helper of Get-VideoTranscript. Reads the video metadata the caption tool wrote
		(parsed with ConvertFrom-Json -AsHashtable) and decides which caption track answers
		-Language:

		1. A manual track: the exact language code, then the first code that starts with
		   "<language>-" (a regional track such as en-US).
		2. Otherwise the automatic track, and only when the language is the video's own: an
		   "<language>-orig" track exists (preferred, it is the track as spoken), or the
		   metadata's `language` has the same base code.
		   The site's machine translations into other languages are never picked, and a video
		   whose own language is unknown and has no "-orig" track gets no automatic track.

		Returns $null when no track qualifies. Otherwise a hashtable:
		- Key       : the track's code as the metadata spells it (what the caption tool is asked for).
		- Automatic : $true for an automatic track, $false for a manual one.
		- HasJson3  : $true when the track is offered in the json3 format, the one format
		              ConvertTo-TranscriptText reads.

	.PARAMETER Info
		The parsed video metadata. Uses `subtitles`, `automatic_captions` and `language`.

	.PARAMETER Language
		The wanted language code (for example "en").

	.EXAMPLE
		$track = Resolve-TranscriptTrack -Info $info -Language "en"
		if ($null -eq $track) { "no English captions" }
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowNull()]
		[System.Collections.IDictionary]$Info,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$Language
	)

	if ($null -eq $Info) { return $null }

	$wanted = $Language.Trim()
	$wantedBase = ($wanted -split '-')[0]

	$manual = $Info['subtitles']
	$automatic = $Info['automatic_captions']

	$key = $null
	$source = $null

	if ($manual -is [System.Collections.IDictionary]) {
		$names = @($manual.Keys | ForEach-Object { [string]$_ } | Where-Object { $_ -ne 'live_chat' })
		$key = $names | Where-Object { $_ -ieq $wanted } | Select-Object -First 1
		if (-not $key) { $key = $names | Where-Object { $_ -like "$wanted-*" } | Select-Object -First 1 }
		if ($key) { $source = $manual }
	}

	if (-not $key -and $automatic -is [System.Collections.IDictionary]) {
		$names = @($automatic.Keys | ForEach-Object { [string]$_ })
		$original = [string]$Info['language']
		$originalBase = ($original -split '-')[0]

		# The "-orig" track first: beside it, the plain code can be the site's translation of a
		# regional original (en from en-US), which is slower to fetch and often refused.
		$key = $names | Where-Object { $_ -ieq "$wanted-orig" } | Select-Object -First 1
		if (-not $key) { $key = $names | Where-Object { $_ -ieq "$wantedBase-orig" } | Select-Object -First 1 }

		if (-not $key -and $original -and $originalBase -ieq $wantedBase) {
			$key = $names | Where-Object { $_ -ieq $original } | Select-Object -First 1
			if (-not $key) { $key = $names | Where-Object { $_ -ieq $wanted } | Select-Object -First 1 }
		}
		if ($key) { $source = $automatic }
	}

	if (-not $key) { return $null }

	$formats = @($source[$key] | ForEach-Object { if ($_ -is [System.Collections.IDictionary]) { [string]$_['ext'] } })

	return @{
		Key       = [string]$key
		Automatic = [object]::ReferenceEquals($source, $automatic)
		HasJson3  = $formats -contains 'json3'
	}
}
