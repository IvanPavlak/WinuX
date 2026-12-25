function Format-WorkspaceInvocation {
	<#
	.SYNOPSIS
		Writes an Open-Workspace call as the command line that repeats it.

	.DESCRIPTION
		Used wherever Open-Workspace has to be run again in another shell: the window an
		-Alongside open or the next workspace of a list opens in (Start-AlongsideWorkspace), and
		the rerun after a failed layout (Set-WorkspaceRerunCommand).

		Names and values are single-quoted, with a quote inside doubled, so they arrive as they
		were. Extra arguments keep their order: a string that starts with "-" is a parameter name,
		a boolean becomes $true or $false, and a list is written comma-separated.

	.PARAMETER Workspace
		The workspaces to open, in order. Without any the command shows the menu.

	.PARAMETER Project
		The projects to pass on.

	.PARAMETER Alongside
		Adds -Alongside.

	.PARAMETER ExtraArgs
		The remaining arguments, as Open-Workspace received them.

	.OUTPUTS
		[string]

	.EXAMPLE
		Format-WorkspaceInvocation -Workspace 'MyProject', 'MyRepo' -Alongside -ExtraArgs '-Repository', 'OtherGroup'
		Returns: Open-Workspace -Workspace 'MyProject', 'MyRepo' -Alongside -Repository 'OtherGroup'
	#>
	[CmdletBinding()]
	[OutputType([string])]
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
		[switch]$Alongside,

		[Parameter()]
		[AllowNull()]
		[AllowEmptyCollection()]
		[object[]]$ExtraArgs
	)

	$quote = { param($value) "'" + ([string]$value -replace "'", "''") + "'" }

	$tokens = @('Open-Workspace')
	if ($Workspace) {
		$tokens += '-Workspace'
		$tokens += (@($Workspace) | ForEach-Object { & $quote $_ }) -join ', '
	}
	if ($Project) {
		$tokens += '-Project'
		$tokens += (@($Project) | ForEach-Object { & $quote $_ }) -join ', '
	}
	if ($Alongside) { $tokens += '-Alongside' }

	foreach ($extraArg in $ExtraArgs) {
		if ($extraArg -is [string] -and $extraArg.StartsWith('-')) {
			$tokens += $extraArg
		}
		elseif ($extraArg -is [bool]) {
			$tokens += '$' + $extraArg.ToString().ToLower()
		}
		elseif ($extraArg -is [array]) {
			$tokens += (@($extraArg) | ForEach-Object { & $quote $_ }) -join ', '
		}
		else {
			$tokens += & $quote $extraArg
		}
	}

	return $tokens -join ' '
}
