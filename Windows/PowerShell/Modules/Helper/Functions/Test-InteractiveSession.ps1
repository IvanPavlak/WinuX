function Test-InteractiveSession {
	<#
	.SYNOPSIS
		Tells whether a question can be put to the person at the keyboard.

	.DESCRIPTION
		Returns $true when standard input is not redirected and the host is not the
		"Default Host" a script runs under without a console (a scheduled task, a background
		job, a pipeline that feeds the input). A function that would ask a Yes/No question
		calls this first and takes its non-interactive path on $false instead of waiting for
		an answer nobody can give.

	.OUTPUTS
		[bool]

	.EXAMPLE
		if (-not (Test-InteractiveSession)) { return }
		Leaves before a prompt when nobody could answer it.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param()

	return (-not [System.Console]::IsInputRedirected) -and $Host.Name -ne 'Default Host'
}
