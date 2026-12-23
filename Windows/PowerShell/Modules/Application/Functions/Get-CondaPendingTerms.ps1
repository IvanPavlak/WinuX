function Get-CondaPendingTerms {
	<#
	.SYNOPSIS
		Returns the conda channels whose Terms of Service are not accepted yet.

	.DESCRIPTION
		Asks conda itself (`conda tos --json`), which answers for the default channels and the
		ones of .condarc. conda refuses to search or install from a channel in this list. A channel
		whose terms were updated after they were accepted is in it too. One that conda does not use
		any more is not, whatever was answered for it. It only reads: nothing is accepted.

		Returns nothing when every channel is accepted, and also when conda cannot say: a conda
		without the Terms of Service plugin has nothing to accept, and any other failure shows
		up in the command that runs next, with conda's own message.

	.PARAMETER CondaExe
		The full path of conda.exe.

	.OUTPUTS
		[string[]] The URL of each channel that still has to be accepted.

	.EXAMPLE
		Get-CondaPendingTerms -CondaExe "$env:Conda\Scripts\conda.exe"
		Lists the channels conda would refuse to use.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$CondaExe
	)

	try {
		$channels = & $CondaExe tos --json 2>$null | Out-String | ConvertFrom-Json -AsHashtable -ErrorAction Stop
	}
	catch {
		Write-LogDebug "conda tos printed no JSON => $($_.Exception.Message)"
		return
	}
	if ($channels -isnot [System.Collections.IDictionary]) { return }

	# A failure is JSON as well, with text values instead of one object per channel URL.
	$pending = @(foreach ($channel in $channels.Keys) {
			$terms = $channels[$channel]
			if ($channel -match '^https?://' -and $terms -is [System.Collections.IDictionary] -and ($terms['tos_accepted'] -ne $true -or $terms['outdated'] -eq $true)) { $channel }
		})
	if ($pending.Count -eq 0) { return }

	# The list also holds earlier answers for channels conda does not use now. The channels in use
	# come as <channel>/<platform>. When conda does not name them, every pending one counts.
	$active = @()
	try {
		$condaInfo = & $CondaExe info --json 2>$null | Out-String | ConvertFrom-Json -AsHashtable -ErrorAction Stop
		$active = @($condaInfo.channels | Where-Object { $_ } | ForEach-Object { $_ -replace '/[^/]+/?$', '' })
	}
	catch {
		Write-LogDebug "conda info printed no JSON => $($_.Exception.Message)"
	}
	if ($active.Count -eq 0) { return $pending }
	return $pending | Where-Object { $active -contains $_.TrimEnd('/') }
}
