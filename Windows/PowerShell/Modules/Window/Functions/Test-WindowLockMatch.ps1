function Test-WindowLockMatch {
	<#
	.SYNOPSIS
		Tells whether a window matches a text given to Lock-Windows or Unlock-Windows.

	.DESCRIPTION
		The matching of Kill-All -Exclude (Test-WindowTitleMatch), plus the text exactly as typed.
		There, a text is read as a regular expression first, so "Song (Live)" would not match the title
		it was copied from.

	.PARAMETER Window
		The window: an object with ProcessName and Title.

	.PARAMETER Pattern
		The typed text.

	.OUTPUTS
		[bool] $true when the window matches.

	.EXAMPLE
		Get-LockableWindow | Where-Object { Test-WindowLockMatch -Window $_ -Pattern "YouTube" }
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true)]
		[object]$Window,

		[Parameter(Mandatory = $true)]
		[string]$Pattern
	)

	return Test-WindowTitleMatch -ProcessName $Window.ProcessName -WindowTitle $Window.Title -Patterns $Pattern, ([regex]::Escape($Pattern))
}
