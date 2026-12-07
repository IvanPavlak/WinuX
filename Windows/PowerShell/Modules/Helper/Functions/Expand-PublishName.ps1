function Expand-PublishName {
	<#
	.SYNOPSIS
		Expands the {Token} placeholders of a Publish-Project name or command template.

	.DESCRIPTION
		Pure helper of Publish-Project: replaces every {Token} in -Template with its value from
		-Values ({Profile}, {Project}, {Part}, {Date} and the path tokens Get-PublishPathTokens
		returns, such as {Desktop} and {Dev}). Token names match case-insensitively.

		An unknown token, or a known one without a value, is an error: the function throws
		instead of leaving the literal "{Token}" in a file or folder name.

		-NameTransform applies to the {Profile} value only, never to the other tokens:
		- None  : the profile name as-is
		- Kebab : "My Client Test" and "MyClientTest" both become "my-client-test"
		- Lower : the profile name in lower case
		Callers expanding a command or a file pattern that must match the real profile (the
		dotnet publish profile, the npm --mode, appsettings.<Profile>.json) pass None.

	.PARAMETER Template
		The template text, for example "{Profile}-package". An empty template returns "".

	.PARAMETER Values
		Hashtable of token name -> value.

	.PARAMETER NameTransform
		None (default), Kebab or Lower; applied to the Profile value only.

	.EXAMPLE
		Expand-PublishName -Template "{Profile}-api" -Values @{ Profile = "My Client Test" } -NameTransform Kebab
		Returns "my-client-test-api".

	.EXAMPLE
		Expand-PublishName -Template "{Desktop}\{Nope}" -Values @{ Desktop = "C:\Users\You\Desktop" }
		Throws: the token {Nope} is unknown.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$Template,

		[Parameter(Mandatory = $true, Position = 1)]
		[hashtable]$Values,

		[Parameter()]
		[ValidateSet("None", "Kebab", "Lower")]
		[string]$NameTransform = "None"
	)

	if ([string]::IsNullOrEmpty($Template)) {
		return ""
	}

	# A case-insensitive copy, so {profile} and {Profile} read the same value.
	$lookup = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($key in $Values.Keys) {
		$lookup[[string]$key] = $Values[$key]
	}

	if ($lookup.ContainsKey("Profile") -and $null -ne $lookup["Profile"]) {
		$profileName = [string]$lookup["Profile"]
		switch ($NameTransform) {
			"Kebab" {
				# Split camelCase and acronym boundaries, then turn separators into single hyphens.
				$kebab = [regex]::Replace($profileName, '([a-z0-9])([A-Z])', '$1-$2')
				$kebab = [regex]::Replace($kebab, '([A-Z]+)([A-Z][a-z])', '$1-$2')
				$kebab = [regex]::Replace($kebab, '[\s_.]+', '-')
				$kebab = [regex]::Replace($kebab, '-{2,}', '-')
				$profileName = $kebab.Trim('-').ToLowerInvariant()
			}
			"Lower" {
				$profileName = $profileName.ToLowerInvariant()
			}
		}
		$lookup["Profile"] = $profileName
	}

	$unknown = [System.Collections.Generic.List[string]]::new()
	foreach ($match in [regex]::Matches($Template, '\{([^{}]+)\}')) {
		$name = $match.Groups[1].Value
		if (-not $lookup.ContainsKey($name) -or $null -eq $lookup[$name]) {
			if (-not $unknown.Contains($name)) { $unknown.Add($name) }
		}
	}

	if ($unknown.Count -gt 0) {
		$tokens = ($unknown | ForEach-Object { "{$_}" }) -join ", "
		throw "Unknown or empty token(s) $tokens in [$Template]. Known tokens: $((@($lookup.Keys | Sort-Object) | ForEach-Object { "{$_}" }) -join ', ')."
	}

	return [regex]::Replace($Template, '\{([^{}]+)\}', {
			param($m)
			[string]$lookup[$m.Groups[1].Value]
		})
}
