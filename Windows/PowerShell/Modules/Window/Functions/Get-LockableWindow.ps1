function Get-LockableWindow {
	<#
	.SYNOPSIS
		Lists the open windows Lock-Windows can lock, one object per window.

	.DESCRIPTION
		The windows Get-VisibleWindowProcess finds, which are the ones Kill-All goes by, without the
		Windows Terminal windows. Terminals are closed tab by tab in a step of their own, so a lock on
		one would promise something Kill-All does not do.

	.OUTPUTS
		One object per window: Handle, ProcessId, ProcessName, Title.

	.EXAMPLE
		Get-LockableWindow | Format-Table ProcessName, Title
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param()

	foreach ($process in @(Get-VisibleWindowProcess)) {
		if ($process.ProcessName -eq 'WindowsTerminal') { continue }

		foreach ($window in @($process.Windows)) {
			[PSCustomObject]@{
				Handle      = [int64]$window.Handle
				ProcessId   = [int]$process.Id
				ProcessName = [string]$process.ProcessName
				Title       = [string]$window.Title
			}
		}
	}
}
