function Lock-Windows {
	<#
	.SYNOPSIS
		Keeps chosen windows open through Kill-All and Close-Workspace for a while.

	.DESCRIPTION
		For a window that has to stay this time, not always: a video that keeps playing while
		everything else closes. What should always stay belongs in Universal.VisibleWindowExclusions,
		and Kill-All -Exclude keeps a window for one run.

		Without a name it shows the open windows and locks the picked ones. A picked window is locked
		as itself, so it stays locked when its title changes.

		With a name it locks every open window that matches and every matching one opened later. The
		matching is that of Kill-All -Exclude: a part of the title, a wildcard or a regular expression,
		or the exact process name. Text such as "Song (Live)" also matches as it is written, but
		brackets and | keep their meaning in a regular expression, so "[draft]" matches almost every
		title. The title of a browser window is that of its front tab. A window that matched when it
		was locked stays locked when another tab comes to the front.

		An app that is stopped as a whole, such as VS Code, keeps all of its windows when one of them is
		locked. A browser closes its other windows. Windows Terminal windows cannot be locked.

		Locking the same name or window again replaces its lock, so it is also the way to change how
		long it holds. Unlock-Windows releases a lock before its end.

	.PARAMETER Windows
		Titles, patterns or process names of the windows to lock. Omit it to pick from a menu.

	.PARAMETER Until
		How long the lock holds:
		  Login   : until you sign out, shut down or restart (default)
		  Session : until the shell this is typed in closes

	.EXAMPLE
		Lock-Windows
		Shows the open windows and locks the ones you pick.

	.EXAMPLE
		Lock-Windows "YouTube"
		Kill-All now leaves the YouTube window open, until you sign out.

	.EXAMPLE
		Lock-Windows "YouTube", "Spotify" -Until Session
		Locks both until this shell closes.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0)]
		[string[]]$Windows,

		[Parameter()]
		[ValidateSet('Login', 'Session')]
		[string]$Until = 'Login'
	)

	$openWindows = @(Get-LockableWindow)
	$patterns = @($Windows | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim() } | Select-Object -Unique)

	# What to lock: a name, the text it goes by (none for a picked window) and its windows now.
	$chosen = @()
	if ($patterns.Count -gt 0) {
		foreach ($pattern in $patterns) {
			$chosen += @{
				Name    = $pattern
				Pattern = $pattern
				Windows = @($openWindows | Where-Object { Test-WindowLockMatch -Window $_ -Pattern $pattern })
			}
		}
	}
	else {
		if ($openWindows.Count -eq 0) {
			Write-LogWarning "There is no open window to lock!"
			return
		}

		$labels = @(Get-UniqueLabel -Label @($openWindows | ForEach-Object { "$($_.Title) ($($_.ProcessName))" }))
		$resolveParams = @{
			OptionList               = $labels
			MenuTitle                = "[Open windows]"
			PromptMessage            = "Enter window(s) to lock or press [Enter] to cancel"
			AllowEmptyPromptResponse = $true
			AllowMultipleSelections  = $true
		}
		$picked = @(Resolve-Selection @resolveParams | Where-Object { $_ })
		if ($picked.Count -eq 0) {
			Write-LogWarning "No windows selected to lock!"
			return
		}

		for ($index = 0; $index -lt $labels.Count; $index++) {
			if ($labels[$index] -in $picked) {
				$chosen += @{ Name = $openWindows[$index].Title; Pattern = ''; Windows = @($openWindows[$index]) }
			}
		}
	}

	$shell = Get-Process -Id $PID
	$newLocks = @($chosen | ForEach-Object {
			[PSCustomObject]@{
				Name          = $_.Name
				Pattern       = $_.Pattern
				Until         = $Until
				CreatedUtc    = [datetime]::UtcNow
				ShellId       = $PID
				ShellStartUtc = $shell.StartTime.ToUniversalTime()
				Windows       = @($_.Windows)
			}
		})

	# Locking the same thing again replaces its lock: the same text, or the same picked window.
	$newPatterns = @($newLocks | Where-Object { $_.Pattern } | ForEach-Object { $_.Pattern })
	$newHandles = @($newLocks | Where-Object { -not $_.Pattern } | ForEach-Object { $_.Windows[0].Handle })
	$keptLocks = @(Get-WindowLock | Where-Object {
			if ($_.Pattern) { $_.Pattern -notin $newPatterns } else { $_.Windows[0].Handle -notin $newHandles }
		})

	try {
		Save-WindowLock -Lock @($keptLocks + $newLocks)
	}
	catch {
		Write-LogError "Nothing was locked, the locks could not be saved => $($_.Exception.Message)" -Exception $_
		return
	}

	$end = if ($Until -eq 'Session') { 'this shell closes' } else { 'you sign out' }
	Write-LogSuccess "Locked until ${end}:"
	Write-LogList -Items @($newLocks | ForEach-Object {
			if (-not $_.Pattern) { $_.Name }
			elseif ($_.Windows.Count -gt 0) { "$($_.Name) => $(@($_.Windows | ForEach-Object { $_.Title }) -join ', ')" }
			else { "$($_.Name) => no open window matches yet" }
		})

	$unmatched = @($newLocks | Where-Object { $_.Windows.Count -eq 0 } | ForEach-Object { $_.Name })
	if ($unmatched.Count -gt 0) {
		Write-LogWarning "No open window matches [$($unmatched -join ', ')]. One that opens later is locked too. Windows Terminal windows cannot be locked."
	}
}
