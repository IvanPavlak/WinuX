function Resolve-OhMyPoshTheme {
	<#
	.SYNOPSIS
		Returns the Oh My Posh theme to use, also on a machine whose theme link has not moved yet.

	.DESCRIPTION
		The theme is `Universal.OhMyPoshThemeFile`. When that file does not exist and one of the
		same name lies in the themes folder of the old per-user MSI install
		(%LOCALAPPDATA%\Programs\oh-my-posh\themes), that one is returned instead: WinuX kept the
		theme there before Oh My Posh became an MSIX package, so a machine keeps its prompt until
		its theme link is made again. No other folder is searched.

		Anything else comes back as configured, a theme name or a URL included, since Oh My Posh
		takes those as well. An empty key returns nothing.

		The profile dot-sources this file together with Initialize-OhMyPosh, so the System module
		is not imported before the first prompt.

	.OUTPUTS
		[string] The theme file, name or URL; nothing when none is configured.

	.EXAMPLE
		Resolve-OhMyPoshTheme
		Returns for example C:\Users\You\.config\oh-my-posh\WinuX.omp.json.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param()

	$theme = Get-ConfigSetting -Path 'Universal.OhMyPoshThemeFile'
	if (-not $theme) { return }

	# A theme name or a URL is no missing file, even when the old folder has one of that name.
	if ([System.IO.Path]::IsPathRooted($theme) -and -not (Test-Path -LiteralPath $theme)) {
		$oldTheme = Join-Path $env:LOCALAPPDATA "Programs\oh-my-posh\themes\$([System.IO.Path]::GetFileName($theme))"
		if (Test-Path -LiteralPath $oldTheme -PathType Leaf) { return $oldTheme }
	}

	$theme
}
