function Register-TerminalIconsLazyImport {
	<#
	.SYNOPSIS
		Points the listing aliases at a stand-in that imports Terminal-Icons on the first listing,
		so a new shell does not pay for the import before it accepts typing.

	.DESCRIPTION
		Importing Terminal-Icons was measured at 500-700 ms, and the icons are only needed once
		something is listed. Run from the profile, this function saves the current definition and
		options of each listing alias (ls, dir and gci by default) and points them at
		Invoke-TerminalIconsFirstListing. The first listing typed through one of them restores
		every alias exactly as it was, imports the module through Import-TerminalIcons (with its
		theme cache repair) and then lists, so that listing already shows the icons; every later
		one goes straight to Get-ChildItem again. Aliases defined on top of these (the profile's
		`l`, which points at `ls`) follow along.

		Only the aliases are redirected, never the Get-ChildItem command itself: module code and
		scripts that call Get-ChildItem by name are untouched and never trigger the import. The
		accepted difference: a listing typed as `Get-ChildItem` in full, before any alias was used,
		shows no icons yet.

		Nothing is registered when Terminal-Icons is already imported in this session, and an
		alias that already points at the stand-in (the profile reloaded before the first listing)
		is saved as Get-ChildItem, so restoring it can never leave the stand-in behind.

	.PARAMETER ImportFile
		The function files to dot-source before Import-TerminalIcons is called - Import-TerminalIcons
		itself and its helpers. Resolved by the caller so the stand-in never has to know where the
		module's files are.

	.PARAMETER AliasName
		The aliases to redirect. Default: ls, dir, gci.

	.OUTPUTS
		None. Sets $global:WinuXTerminalIconsLazy, which the stand-in consumes.

	.EXAMPLE
		Register-TerminalIconsLazyImport -ImportFile (Join-Path $functions "Import-TerminalIcons.ps1")
		The next `ls` imports Terminal-Icons, then lists with icons.
	#>
	[CmdletBinding()]
	param(
		[Parameter()]
		[string[]]$ImportFile = @(),

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string[]]$AliasName = @("ls", "dir", "gci")
	)

	if (Get-Module -Name Terminal-Icons) {
		Write-LogDebug "[Register-TerminalIconsLazyImport] Terminal-Icons is already imported - nothing to register"
		return
	}

	$saved = foreach ($name in $AliasName) {
		$alias = Get-Alias -Name $name -Scope Global -ErrorAction SilentlyContinue
		if (-not $alias) { continue }
		$definition = if ($alias.Definition -eq "Invoke-TerminalIconsFirstListing") { "Get-ChildItem" } else { $alias.Definition }
		[pscustomobject]@{
			Name       = $name
			Definition = $definition
			Options    = $alias.Options
		}
	}

	$global:WinuXTerminalIconsLazy = [pscustomobject]@{
		Aliases    = @($saved)
		ImportFile = @($ImportFile)
	}

	foreach ($entry in @($saved)) {
		Set-Alias -Name $entry.Name -Value "Invoke-TerminalIconsFirstListing" -Scope Global -Option $entry.Options -Force
	}
}
