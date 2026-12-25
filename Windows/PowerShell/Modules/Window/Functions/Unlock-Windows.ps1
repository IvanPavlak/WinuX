function Unlock-Windows {
	<#
	.SYNOPSIS
		Releases windows that Lock-Windows keeps open.

	.DESCRIPTION
		Without a name it shows the current locks and releases the picked ones. With a name it releases
		every lock that was made with that text or that covers a matching window, by the matching of
		Lock-Windows. Nothing is closed: the next Kill-All or Close-Workspace treats the windows like any
		other.

	.PARAMETER Windows
		The locked texts, or titles, patterns or process names of the locked windows. Omit it to pick
		from a menu.

	.PARAMETER All
		Releases every lock without asking.

	.EXAMPLE
		Unlock-Windows
		Shows the current locks and releases the ones you pick.

	.EXAMPLE
		Unlock-Windows "YouTube"

	.EXAMPLE
		Unlock-Windows -All
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0)]
		[string[]]$Windows,

		[Parameter()]
		[switch]$All
	)

	$locks = @(Get-WindowLock)
	if ($locks.Count -eq 0) {
		Write-LogWarning "No windows are locked!"
		return
	}

	$patterns = @($Windows | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim() })
	$released = [System.Collections.Generic.HashSet[int]]::new()

	if ($All) {
		foreach ($index in 0..($locks.Count - 1)) { [void]$released.Add($index) }
	}
	elseif ($patterns.Count -gt 0) {
		foreach ($pattern in $patterns) {
			$found = $false
			for ($index = 0; $index -lt $locks.Count; $index++) {
				# The name as it was locked, and the windows with the titles they have by now
				$candidates = @([PSCustomObject]@{ ProcessName = ''; Title = $locks[$index].Name }) + @(Get-LockedWindow -Lock $locks[$index])
				if (@($candidates | Where-Object { Test-WindowLockMatch -Window $_ -Pattern $pattern }).Count -gt 0) {
					$found = $true
					[void]$released.Add($index)
				}
			}
			if (-not $found) { Write-LogWarning "No lock matches [$pattern]!" }
		}
	}
	else {
		$labels = @(Get-UniqueLabel -Label @($locks | ForEach-Object {
					"$($_.Name) ($(if ($_.Until -eq 'Session') { 'until its shell closes' } else { 'until you sign out' }))"
				}))
		$resolveParams = @{
			OptionList               = $labels
			MenuTitle                = "[Locked windows]"
			PromptMessage            = "Enter window(s) to unlock or press [Enter] to cancel"
			AllowEmptyPromptResponse = $true
			AllowMultipleSelections  = $true
		}
		$picked = @(Resolve-Selection @resolveParams | Where-Object { $_ })
		for ($index = 0; $index -lt $labels.Count; $index++) {
			if ($labels[$index] -in $picked) { [void]$released.Add($index) }
		}
		if ($released.Count -eq 0) { Write-LogWarning "No windows selected to unlock!" }
	}

	if ($released.Count -eq 0) { return }

	$remaining = @()
	$releasedNames = @()
	for ($index = 0; $index -lt $locks.Count; $index++) {
		if ($released.Contains($index)) { $releasedNames += $locks[$index].Name } else { $remaining += $locks[$index] }
	}

	try {
		Save-WindowLock -Lock $remaining
	}
	catch {
		Write-LogError "Nothing was unlocked, the locks could not be saved => $($_.Exception.Message)" -Exception $_
		return
	}

	Write-LogSuccess "Unlocked:"
	Write-LogList -Items $releasedNames
}
