function Open-Terminal {
	<#
	.SYNOPSIS
		Opens Windows Terminal with optional command execution and custom tab titles.

	.DESCRIPTION
		Opens Windows Terminal in a new window or in the current shell with support for:
		- Running multiple commands in separate tabs
		- Custom tab titles for better organization
		- Administrator privileges when needed
		- Multiple tabs in the same window or new windows

		All tabs of one call are chained into a single wt invocation
		("new-tab ... ; new-tab ..."): Windows Terminal processes the subcommands of one
		command line strictly in order, which guarantees tab ordering without per-tab
		process spawns and settle sleeps. Batches are split defensively near the Windows
		command-line length limit; follow-up batches target the same window ID.

	.PARAMETER Command
		Array of commands to execute in separate tabs. Each command opens in its own tab.
		Commands are base64-encoded to ensure proper execution.

	.PARAMETER Administrator
		Opens Windows Terminal with administrator privileges.

	.PARAMETER InSameShell
		Opens all tabs in the current Windows Terminal window instead of creating a new window.
		Default: $false (creates a new window)
		The current window is targeted via $env:WT_WINDOW_ID when the calling shell knows its
		own window ID (set by Open-Workspace's -Alongside bootstrap). Without it, window ID 0
		is used. "wt -w 0" targets the MOST RECENTLY USED window, which with multiple Windows
		Terminal windows open is not necessarily the caller's window, so before spawning the
		tabs this shell's own window (Resolve-HostingTerminalTab) is activated, which makes it
		the most recently used one. A window that cannot be identified is left alone. The same
		applies to an explicit -WindowId of 0.

	.PARAMETER WindowId
		Specifies an explicit Windows Terminal window ID to open tabs in.
		When provided, this takes precedence over the InSameShell parameter.
		Useful for grouping tabs from different calls into the same window.

	.PARAMETER TabTitles
		Array of custom titles for each tab. Should match the number of commands.
		Tab titles help identify and organize multiple project tabs.
		Tabs left without a title are named after the shell ("PowerShell"), exactly like a tab
		opened by hand from the default profile, instead of the pwsh.exe command line Windows
		Terminal would otherwise fall back to.

	.PARAMETER FocusTabIndex
		0-based position of the tab to focus once the tabs are open, counted over the whole target
		window. It is sent as `focus-tab -t <n>` at the end of the same wt invocation that opens the
		tabs, so Windows Terminal runs it after every one of them exists. A separate `wt focus-tab`
		call cannot promise that: it can reach Windows Terminal before the tabs it follows, and each
		new tab then activates itself, leaving the last one active. -1 (default) focuses nothing.
		Ignored when no -Command is given.

	.EXAMPLE
		Open-Terminal

	.EXAMPLE
		Open-Terminal -Administrator

	.EXAMPLE
		Open-Terminal -Command "git status", "npm run dev"

	.EXAMPLE
		Open-Terminal -Command "Set-Location C:\Projects\API", "Set-Location C:\Projects\UI" -TabTitles "API", "UI" -InSameShell

	.EXAMPLE
		Open-Terminal -Command "docker ps", "kubectl get pods" -TabTitles "Docker", "K8s" -Administrator

	.EXAMPLE
		Open-Terminal -Command "Set-Location C:\Projects\API", "Set-Location C:\Projects\UI" -TabTitles "API", "UI" -WindowId "my-window" -FocusTabIndex 0
		Opens both tabs in a new window and leaves the first one active.
	#>
	[CmdletBinding()]
	param(
		[Parameter()]
		[string[]]$Command,

		[Parameter()]
		[switch]$Administrator,

		[Parameter()]
		[switch]$InSameShell,

		[Parameter()]
		[string]$WindowId,

		[Parameter()]
		[string[]]$TabTitles,

		[Parameter()]
		[int]$FocusTabIndex = -1
	)

	try {
		$PwshPath = Join-Path -Path $PSHOME -ChildPath "pwsh.exe"

		# Handed to every tab that has no entry in -TabTitles. Windows Terminal names such a
		# tab after the command line it was given ("C:\Program Files\PowerShell\7\pwsh.exe")
		# and passes that same string to the shell as its console title. Since every tab below
		# runs $PwshPath, name it after the shell instead - what a tab opened by hand from the
		# default profile shows.
		$defaultTabTitle = "PowerShell"

		if ($Command.Count -gt 0) {
			# InSameShell prefers the exact window ID when the calling shell knows it
			# (WT_WINDOW_ID, set by Open-Workspace's -Alongside bootstrap): "wt -w 0"
			# targets the MOST RECENTLY USED window, so with multiple Windows Terminal
			# windows open it can land tabs in a different window than the caller's.
			$resolvedWindowId = if ($PSBoundParameters.ContainsKey('WindowId')) {
				$WindowId
			}
			elseif ($InSameShell) {
				if ($env:WT_WINDOW_ID) { $env:WT_WINDOW_ID } else { 0 }
			}
			else {
				[guid]::NewGuid().ToString()
			}

			# "wt -w 0" is the window Windows Terminal saw activated MOST RECENTLY, not the window
			# this shell runs in. With two terminal windows open, anything that brought the other
			# one forward during the command sends the tabs there - Test-TerminalTabsAlreadyOpen's
			# keyboard fallback, for one, activates every terminal window it reads and leaves the
			# last one in front. Activating this shell's own window right before the spawn makes it
			# the most recent one again. Only an identified window is activated: a guess could pick
			# the other window and cause the very misplacement this prevents. SetForegroundWindow,
			# not Confirm-WindowForeground, because the latter restores the window and would
			# un-maximize a maximized terminal; the shell's process was started by Windows Terminal,
			# the foreground process, so the plain request is allowed.
			if ([string]$resolvedWindowId -eq '0' -and -not $Administrator -and
				(Get-Command Resolve-HostingTerminalTab -ErrorAction SilentlyContinue) -and
				(Get-Command Set-WindowForeground -ErrorAction SilentlyContinue)) {
				$hostingTerminal = Resolve-HostingTerminalTab
				if ($hostingTerminal -and $hostingTerminal.Exact) {
					if (-not (Set-WindowForeground -Handle $hostingTerminal.Handle)) {
						Write-LogDebug "Could not activate this shell's window [$($hostingTerminal.Handle)] - the tabs go to the most recently used terminal window" -Style Warning
					}
				}
				elseif ($hostingTerminal) {
					Write-LogDebug "Could not tell which terminal window hosts this shell - the tabs go to the most recently used one" -Style Warning
				}
			}

			# Chain every tab into ONE wt invocation ("new-tab ... ; new-tab ..."): Windows
			# Terminal processes subcommands of a single command line strictly in order, so
			# this guarantees tab ordering without the old one-spawn-per-tab + 25ms-sleep
			# pattern (which also raced "wt -w 0" window resolution between spawns).
			# Batches are split defensively when the command line would approach the Windows
			# limit; follow-up batches target the same window ID so they join the same window.
			$maxArgsLength = 24000
			$batchArgs = [System.Collections.Generic.List[string]]::new()
			$batchLength = 0

			$spawnBatch = {
				param([string[]]$ArgsToRun)

				if ($Administrator) {
					Start-Process wt -ArgumentList $ArgsToRun -Verb RunAs
				}
				else {
					Start-Process wt -ArgumentList $ArgsToRun
				}
			}

			for ($i = 0; $i -lt $Command.Count; $i++) {
				$cmd = $Command[$i]

				# If a tab title is specified, set an env var marker for identification and
				# wrap the command in try/finally so the title is restored after Ctrl+C.
				# Long-running commands (e.g., npm run dev) block the trailing title set,
				# but the finally block ensures the title is restored when the process is interrupted.
				if ($TabTitles -and $i -lt $TabTitles.Count) {
					$title = $TabTitles[$i]
					$cmd = "`$env:WT_PROJECT_TAB = '$title'; `$host.UI.RawUI.WindowTitle = '$title'; try { " + $cmd + " } finally { `$host.UI.RawUI.WindowTitle = '$title' }; `$host.UI.RawUI.WindowTitle = '$title'"
				}

				$bytes = [System.Text.Encoding]::Unicode.GetBytes($cmd)
				$encodedCommand = [Convert]::ToBase64String($bytes)

				$tabArgs = [System.Collections.Generic.List[string]]::new()
				$tabArgs.Add("new-tab")

				if ($TabTitles -and $i -lt $TabTitles.Count) {
					$tabArgs.Add("--title")
					$tabArgs.Add($TabTitles[$i])
					$tabArgs.Add("--suppressApplicationTitle")
				}
				else {
					# Only a STARTING title - deliberately without --suppressApplicationTitle, so
					# the shell can still retitle its own tab. Open-Workspace's -Alongside window
					# probe and Terminate-WindowsTerminalTabs' tab marker both identify their own
					# window by writing $Host.UI.RawUI.WindowTitle and reading it back.
					$tabArgs.Add("--title")
					$tabArgs.Add($defaultTabTitle)
				}

				# -NoProfileLoadTime: never show the "Loading personal and system profiles took
				# NNNms" banner in spawned tabs (slower machines/VMs routinely exceed the 500ms
				# threshold that triggers it).
				$tabArgs.Add("`"$PwshPath`"")
				$tabArgs.Add("-NoExit")
				$tabArgs.Add("-NoProfileLoadTime")
				$tabArgs.Add("-EncodedCommand")
				$tabArgs.Add($encodedCommand)

				$tabLength = ($tabArgs | Measure-Object -Property Length -Sum).Sum + $tabArgs.Count + 2

				if ($batchArgs.Count -gt 0 -and ($batchLength + $tabLength) -gt $maxArgsLength) {
					& $spawnBatch $batchArgs.ToArray()
					$batchArgs = [System.Collections.Generic.List[string]]::new()
					$batchLength = 0
				}

				if ($batchArgs.Count -eq 0) {
					$batchArgs.Add("-w")
					$batchArgs.Add([string]$resolvedWindowId)
					$batchLength = 32
				}
				else {
					# Standalone ";" separates subcommands within one wt command line.
					$batchArgs.Add(";")
				}

				$batchArgs.AddRange($tabArgs)
				$batchLength += $tabLength
			}

			if ($batchArgs.Count -gt 0) {
				# The focus rides on the LAST batch, after its tabs: subcommands of one wt command line
				# run in order, so it cannot overtake them. Its few characters stay well inside the
				# defensive margin below the Windows command-line limit.
				if ($FocusTabIndex -ge 0) {
					$batchArgs.AddRange([string[]]@(";", "focus-tab", "-t", [string]$FocusTabIndex))
				}

				& $spawnBatch $batchArgs.ToArray()
			}
		}
		else {
			if ($Administrator) {
				Start-Process wt -Verb RunAs
			}
			else {
				Start-Process wt
			}
		}
	}
	catch {
		Write-LogError "Error: [$($_.Exception.Message)]"
	}
}
