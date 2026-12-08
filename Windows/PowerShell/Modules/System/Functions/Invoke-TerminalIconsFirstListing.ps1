function Invoke-TerminalIconsFirstListing {
	<#
	.SYNOPSIS
		The stand-in Register-TerminalIconsLazyImport points the listing aliases at: restores them,
		imports Terminal-Icons, then lists.

	.DESCRIPTION
		Called through ls, dir or gci (or an alias on top of them) on the first listing of a shell.
		It takes the state Register-TerminalIconsLazyImport left in $global:WinuXTerminalIconsLazy,
		clears it, points every alias back at its saved definition with its saved options,
		dot-sources the saved function files and calls Import-TerminalIcons. Then it passes its
		arguments and any pipeline input on to Get-ChildItem unchanged, so the listing itself
		behaves exactly as the alias would have - parameters, dynamic FileSystem parameters and
		pipeline input included - and already shows the icons.

		The aliases are restored before the import, so a failed import leaves the shell as it was
		without the stand-in: the failure is reported by Import-TerminalIcons, the listing still
		runs, and the next listing does not try again.

		Called with no saved state (a second call through a stale alias) it only lists.

	.PARAMETER args
		Everything typed after the alias, passed on to Get-ChildItem as it is.

	.OUTPUTS
		What Get-ChildItem outputs.

	.EXAMPLE
		ls -Force
		The first time in a shell: imports Terminal-Icons, then lists with -Force.
	#>

	$state = $global:WinuXTerminalIconsLazy
	if ($state) {
		$global:WinuXTerminalIconsLazy = $null
		foreach ($entry in @($state.Aliases)) {
			Set-Alias -Name $entry.Name -Value $entry.Definition -Scope Global -Option $entry.Options -Force
		}
		foreach ($file in @($state.ImportFile)) {
			. $file
		}
		$null = Import-TerminalIcons
	}

	if ($MyInvocation.ExpectingInput) {
		$input | Get-ChildItem @args
	}
	else {
		Get-ChildItem @args
	}
}
