function Get-PublishUiProfiles {
	<#
	.SYNOPSIS
		Lists the UI build profiles a front-end folder defines through its env files.

	.DESCRIPTION
		Pure helper of Publish-Project. Matches each UiProfiles glob (default "env\.env.*" and
		".env.*") inside -UiPath and turns every file name ".env.<Profile>" into <Profile>. The
		local and development files are never profiles: .env, .env.development, .env.local and
		any ".env.*.local" are left out. Returns the unique profile names, sorted; nothing when
		the UI has no env files (a script-per-environment UI).

	.PARAMETER UiPath
		The UI folder (the one holding package.json).

	.PARAMETER Patterns
		The UiProfiles globs, relative to -UiPath.

	.EXAMPLE
		Get-PublishUiProfiles -UiPath "C:\Repos\MyProject-UI" -Patterns "env\.env.*", ".env.*"
		Returns, for example, "my-client-prod", "my-client-test".
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$UiPath,

		[Parameter(Position = 1)]
		[AllowEmptyCollection()]
		[string[]]$Patterns = @("env\.env.*", ".env.*")
	)

	if (-not (Test-Path -LiteralPath $UiPath -PathType Container)) {
		return @()
	}

	$excluded = @(".env", ".env.development", ".env.local")
	$profiles = [System.Collections.Generic.List[string]]::new()

	foreach ($pattern in $Patterns) {
		if ([string]::IsNullOrWhiteSpace($pattern)) { continue }
		$files = @(Get-ChildItem -Path (Join-Path -Path ([WildcardPattern]::Escape($UiPath)) -ChildPath $pattern) -File -Force -ErrorAction SilentlyContinue)
		foreach ($file in $files) {
			$name = $file.Name
			if ($excluded -contains $name) { continue }
			if ($name -like "*.local") { continue }
			if ($name -notlike ".env.*") { continue }

			$profileName = $name.Substring(5)
			if ([string]::IsNullOrWhiteSpace($profileName)) { continue }
			if (-not ($profiles -contains $profileName)) { $profiles.Add($profileName) }
		}
	}

	return @($profiles | Sort-Object)
}
