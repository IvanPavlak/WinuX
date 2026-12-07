function Test-PublishUiRequire {
	<#
	.SYNOPSIS
		Returns the files a UI build needs that are missing from the UI folder.

	.DESCRIPTION
		Pure helper of Publish-Project. Expands every UiRequire template with
		Expand-PublishName ({Profile}, {Environment}, {Project}, {Date}; the real profile name,
		never NameTransform) and returns the expanded paths that do not exist as files. A
		relative path is taken from -UiPath; a rooted one is checked as-is.

		Publish-Project runs it for every selected profile before anything builds, so a UI
		whose build bakes values from an untracked file (for example
		"env\.env.{Profile}.local") is never packaged without them.

		Returns a string array, empty when nothing is missing. An unknown token throws.

	.PARAMETER UiPath
		The UI folder.

	.PARAMETER Patterns
		The UiRequire templates.

	.PARAMETER Values
		Hashtable of token name -> value for Expand-PublishName.

	.EXAMPLE
		Test-PublishUiRequire -UiPath "C:\Repos\MyProject\ui" -Patterns "env\.env.{Profile}.local" -Values @{ Profile = "my-client-test" }
		Returns "env\.env.my-client-test.local" when that file does not exist.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$UiPath,

		[Parameter()]
		[AllowEmptyCollection()]
		[AllowNull()]
		[string[]]$Patterns = @(),

		[Parameter(Mandatory = $true)]
		[hashtable]$Values
	)

	$missing = [System.Collections.Generic.List[string]]::new()

	foreach ($pattern in @($Patterns | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
		$relative = Expand-PublishName -Template $pattern -Values $Values
		$full = if ([System.IO.Path]::IsPathRooted($relative)) { $relative } else { Join-Path -Path $UiPath -ChildPath $relative }

		if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
			$missing.Add($relative)
		}
	}

	return $missing.ToArray()
}
