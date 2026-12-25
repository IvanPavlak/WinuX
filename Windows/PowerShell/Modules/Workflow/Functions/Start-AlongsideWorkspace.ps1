function Start-AlongsideWorkspace {
	<#
	.SYNOPSIS
		Runs Open-Workspace -Alongside in a new Windows Terminal window.

	.DESCRIPTION
		Internal function used by Open-Workspace: for an -Alongside open, which always runs in a
		shell of its own, and to open the next workspaces of a list once the first one is done.

		The window gets an ID chosen here, and the new shell receives it as WT_WINDOW_ID, so that
		every -InSameShell tab it opens goes to exactly this window: "wt -w 0" is the window used
		last, which need not be the new one. The command also
			- marks the shell (OPEN_WORKSPACE_ALONGSIDE_SHELL), so that it opens the workspace
			  there and then instead of starting yet another window,
			- hands the start time over (OPEN_WORKSPACE_START_UTC), so that the duration it
			  reports counts from the start,
			- clears WT_PROJECT_TAB, which it may inherit from a project tab and which would make
			  its first tab pass for one.

	.PARAMETER Workspace
		The workspaces to open, in order. Without any the new shell shows the menu.

	.PARAMETER Project
		The projects to pass on.

	.PARAMETER ExtraArgs
		The remaining arguments, as Open-Workspace received them.

	.PARAMETER StartUtc
		When the open began. Defaults to now.

	.PARAMETER TimeoutSeconds
		Wait up to this long until the new window is there. The caller needs it when its own shell
		is about to end: Windows Terminal starts the window, and it goes away together with its
		last tab. 0 (the default) does not wait.

	.OUTPUTS
		[bool] - $false when the window was waited for and did not come up, otherwise $true.

	.EXAMPLE
		Start-AlongsideWorkspace -Workspace 'Server'
		Opens the Server workspace in a new terminal window, on desktops to the right.

	.EXAMPLE
		if (-not (Start-AlongsideWorkspace -Workspace 'MyProject', 'MyRepo' -TimeoutSeconds 10)) { return }
		Goes on only once the window is there.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$Workspace,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$Project,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$ExtraArgs,

		[Parameter()]
		[DateTimeOffset]$StartUtc = [DateTimeOffset]::UtcNow,

		[Parameter()]
		[ValidateRange(0, 300)]
		[int]$TimeoutSeconds = 0
	)

	$invocation = Format-WorkspaceInvocation -Workspace $Workspace -Project $Project -Alongside -ExtraArgs $ExtraArgs
	$windowId = [guid]::NewGuid().ToString()
	$bootstrapCommand = "`$env:WT_PROJECT_TAB = `$null; " +
	"`$env:WT_WINDOW_ID = '$windowId'; " +
	"`$env:OPEN_WORKSPACE_START_UTC = '$($StartUtc.ToString('o'))'; " +
	"`$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'; " +
	$invocation

	Write-LogDebug " [Start-AlongsideWorkspace] Command => [$invocation]" -Style Success
	Write-LogDebug " [Start-AlongsideWorkspace] Window ID => [$windowId]" -Style Success

	$handlesBefore = @()
	if ($TimeoutSeconds -gt 0) {
		Clear-WindowCache
		$handlesBefore = @(Get-WindowsTerminalWindow | ForEach-Object { [int64]$_.Handle })
	}

	Open-Terminal -Command $bootstrapCommand -WindowId $windowId
	if ($TimeoutSeconds -eq 0) { return $true }

	$waited = [System.Diagnostics.Stopwatch]::StartNew()
	do {
		Start-Sleep -Milliseconds 100
		Clear-WindowCache
		$newWindows = @(Get-WindowsTerminalWindow | Where-Object { $handlesBefore -notcontains [int64]$_.Handle })
		if ($newWindows.Count -gt 0) { return $true }
	} while ($waited.Elapsed.TotalSeconds -lt $TimeoutSeconds)

	Write-LogError "The terminal window for the next workspace did not come up within $TimeoutSeconds seconds!"
	Write-LogWarning "   Open it with => $invocation" -NoLeadingNewline
	return $false
}
