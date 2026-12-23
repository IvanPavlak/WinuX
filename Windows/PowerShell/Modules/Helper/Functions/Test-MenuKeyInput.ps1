function Test-MenuKeyInput {
	<#
	.SYNOPSIS
		Tells whether a menu can be driven with single key presses in this session.

	.DESCRIPTION
		Returns $true when somebody sits at a console that can read keys one at a time and
		repaint its own lines: input and output are not redirected, the process was not started
		with -NonInteractive, the host understands virtual terminal sequences, and the window
		is at least 20 columns by 8 rows. Resolve-Selection asks before it offers the arrow
		keys, and prompts for a typed answer on $false.

	.OUTPUTS
		[bool]

	.EXAMPLE
		if (Test-MenuKeyInput) { "Up and Down work here" }
		Checks before offering a menu that is driven by keys.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param()

	try {
		if ([Console]::IsOutputRedirected -or -not (Test-InteractiveSession)) {
			return $false
		}

		# PowerShell exposes -NonInteractive nowhere else, and takes any abbreviation from -noni on.
		if (@([Environment]::GetCommandLineArgs()) -match '^[-/]{1,2}noni') {
			return $false
		}

		if (-not $Host.UI.SupportsVirtualTerminal) {
			return $false
		}

		# Throws in a host without a console window.
		[void][Console]::KeyAvailable

		return [Console]::WindowWidth -ge 20 -and [Console]::WindowHeight -ge 8
	}
	catch {
		return $false
	}
}
