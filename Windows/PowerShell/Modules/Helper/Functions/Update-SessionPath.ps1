function Update-SessionPath {
	<#
	.SYNOPSIS
		Adds the PATH entries the registry holds and the running session lacks.

	.DESCRIPTION
		A program installed while a shell is open is not found by that shell: the installer
		writes its folder to the Machine or User PATH in the registry, and the session keeps
		the PATH it started with. This reads both registry values and appends every entry the
		session does not have yet, Machine entries first, so the program is found without
		opening a new terminal.

		Nothing is removed or reordered: an entry the session added for itself (an activated
		environment, a folder the profile prepended) stays where it is. Entries compare
		case-insensitively and without a trailing backslash; empty entries are dropped.

	.OUTPUTS
		[string[]] The entries that were added, in the order they were appended. Empty when
		the session already had every one.

	.EXAMPLE
		Update-SessionPath
		Appends what an installer just wrote to PATH and returns those folders.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param()

	$current = @("$env:Path" -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
	$known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($entry in $current) { $known.Add($entry.Trim().TrimEnd('\')) | Out-Null }

	$added = [System.Collections.Generic.List[string]]::new()

	foreach ($scope in @('Machine', 'User')) {
		$value = [System.Environment]::GetEnvironmentVariable('Path', $scope)

		foreach ($entry in @("$value" -split ';')) {
			if ([string]::IsNullOrWhiteSpace($entry)) { continue }

			$entry = $entry.Trim()
			if ($known.Add($entry.TrimEnd('\'))) { $added.Add($entry) }
		}
	}

	if ($added.Count -gt 0) {
		$env:Path = (@($current) + @($added)) -join ';'
		Write-LogDebug "[Update-SessionPath] added => $($added -join '; ')"
	}

	return [string[]]$added.ToArray()
}
