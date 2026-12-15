function Send-KeyStroke {
	<#
	.SYNOPSIS
		Sends a keystroke to the foreground window and waits until it is processed.

	.DESCRIPTION
		Loads System.Windows.Forms (Ensure-WindowsFormsLoaded) and sends the keys with
		`SendKeys.SendWait`, which returns once the foreground window has processed them. The key
		goes to whatever window has focus. With `-WindowHandle` it confirms that window is in front
		first (Confirm-WindowForeground) and sends nothing when it is not; without it, the caller
		confirms the target.

		A function of its own so that callers which send keys, such as Move-BrowserTab, can be
		tested with the keystroke mocked.

	.PARAMETER KeySequence
		The keys in SendKeys notation, for example `^+{PGUP}` for Ctrl+Shift+PgUp.

	.PARAMETER WindowHandle
		The window the key is meant for. When given, the key is sent only once that window is
		confirmed in front, and the function returns whether it was sent.

	.OUTPUTS
		Boolean when `-WindowHandle` is given: $true when the key was sent, $false when the window
		could not be brought to the front. Nothing otherwise.

	.EXAMPLE
		if (-not (Send-KeyStroke -KeySequence '^+r' -WindowHandle $handle)) { return }
		Hard-refreshes the active tab of a window, or stops when the window lost focus.

	.EXAMPLE
		if (Confirm-WindowForeground -WindowHandle $handle) { Send-KeyStroke -KeySequence '^+{PGUP}' }
		Moves the selected browser tab one position to the left.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[string]$KeySequence,

		[IntPtr]$WindowHandle = [IntPtr]::Zero
	)

	$confirmFocus = $PSBoundParameters.ContainsKey('WindowHandle')
	if ($confirmFocus -and -not (Confirm-WindowForeground -WindowHandle $WindowHandle)) {
		Write-LogDebug "  [Send-KeyStroke] Window [$WindowHandle] is not in front - [$KeySequence] not sent" -Style Warning
		return $false
	}

	Ensure-WindowsFormsLoaded
	[System.Windows.Forms.SendKeys]::SendWait($KeySequence)
	if ($confirmFocus) {
		return $true
	}
}
