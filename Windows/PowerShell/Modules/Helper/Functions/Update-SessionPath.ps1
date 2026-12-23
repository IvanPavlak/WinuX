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

		With -RegistryOrder the session gets the PATH a new terminal would have: the Machine
		entries, then the User entries, then what only this session has. An appended entry comes
		last, so an older copy of a program in a folder the session already had would still be
		the one that runs; in registry order the same copy runs as in a new terminal. Bootstrap
		uses it after its installs. The registry itself is never written.

	.PARAMETER RegistryOrder
		Puts the registry entries first, in their own order, and the session's own entries last.

	.OUTPUTS
		[string[]] The entries that were added, in the order they were appended. Empty when
		the session already had every one.

	.EXAMPLE
		Update-SessionPath
		Appends what an installer just wrote to PATH and returns those folders.

	.EXAMPLE
		Update-SessionPath -RegistryOrder
		Gives the session the PATH of a new terminal, followed by the entries only it has.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter()]
		[switch]$RegistryOrder
	)

	$current = @("$env:Path" -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
	$known = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($entry in $current) { $known.Add($entry.Trim().TrimEnd('\')) | Out-Null }

	$added = [System.Collections.Generic.List[string]]::new()
	$registry = [System.Collections.Generic.List[string]]::new()
	$inRegistry = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

	foreach ($scope in @('Machine', 'User')) {
		$value = [System.Environment]::GetEnvironmentVariable('Path', $scope)

		foreach ($entry in @("$value" -split ';')) {
			if ([string]::IsNullOrWhiteSpace($entry)) { continue }

			$entry = $entry.Trim()
			if ($inRegistry.Add($entry.TrimEnd('\'))) { $registry.Add($entry) }
			if ($known.Add($entry.TrimEnd('\'))) { $added.Add($entry) }
		}
	}

	# An unreadable registry PATH leaves the session's order alone.
	if ($RegistryOrder -and $registry.Count -gt 0) {
		$sessionOnly = @($current | Where-Object { -not $inRegistry.Contains($_.Trim().TrimEnd('\')) })
		$env:Path = (@($registry) + $sessionOnly) -join ';'
	}
	elseif ($added.Count -gt 0) {
		$env:Path = (@($current) + @($added)) -join ';'
	}

	if ($added.Count -gt 0) {
		Write-LogDebug "[Update-SessionPath] added => $($added -join '; ')"
	}

	return [string[]]$added.ToArray()
}
