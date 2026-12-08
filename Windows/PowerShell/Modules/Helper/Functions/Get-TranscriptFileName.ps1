function Get-TranscriptFileName {
	<#
	.SYNOPSIS
		Names the transcript file of a video: a name no file in the folder has yet.

	.DESCRIPTION
		Helper of Get-VideoTranscript. Returns the file name (no folder) the transcript of a
		video is written under: "<name>_<yyyyMMdd>_<HHmmss>.md", stamped with the local time
		of the call.

		<name> is -Title made safe for a file name: the characters \ / : * ? " < > | and
		control characters are dropped, whitespace is collapsed to single spaces, dots and
		spaces are trimmed from both ends and the result is cut to 120 characters. A title
		with nothing left is replaced by -Id, and by "transcript" when that is empty too.

		A name -Folder already holds is never returned: "_2", "_3" and so on is appended to
		the stamp until the name is free. A folder that does not exist holds no file. Nothing
		is created.

	.PARAMETER Title
		The title of the video.

	.PARAMETER Id
		The id of the video, the name when the title has no usable character.

	.PARAMETER Folder
		The folder the file is going to be written to.

	.EXAMPLE
		Get-TranscriptFileName -Title "My Video: Part 1/2?" -Id "VIDEO_ID" -Folder $outputFolder
		# My Video Part 12_20260102_030405.md
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter()]
		[AllowNull()]
		[AllowEmptyString()]
		[string]$Title,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyString()]
		[string]$Id,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$Folder
	)

	$name = ([string]$Title) -replace '[\\/:*?"<>|\p{Cc}]', '' -replace '\s+', ' '
	$name = $name.Trim(' ', '.')
	if ($name.Length -gt 120) { $name = $name.Substring(0, 120).Trim(' ', '.') }
	if (-not $name) { $name = [string]$Id }
	if (-not $name) { $name = "transcript" }

	$stem = "{0}_{1}" -f $name, (Get-Date -Format 'yyyyMMdd_HHmmss')
	$fileName = "$stem.md"
	$suffix = 2
	while (Test-Path -LiteralPath (Join-Path $Folder $fileName)) {
		$fileName = "${stem}_$suffix.md"
		$suffix++
	}

	return $fileName
}
