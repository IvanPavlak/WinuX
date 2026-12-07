function Find-NpmBuildCandidates {
	<#
	.SYNOPSIS
		Finds the npm projects under a folder that hold a given build script.

	.DESCRIPTION
		Pure helper of Publish-Project's UI discovery. Walks -Root (the git root of the current
		folder, or the configured Projects.<Name>.Ui folder) for package.json files whose
		"scripts" hold a script matching -ScriptPattern. It never descends into node_modules or
		a folder whose name starts with a dot (.git, tool worktrees), nor into a folder named in -Exclude (by default e2e and docs - any
		depth).

		Returns the folders holding a matching package.json, sorted by path, -Root first when it
		is one.

	.PARAMETER Root
		The folder to search from.

	.PARAMETER ScriptPattern
		Wildcard for the script UiBuild runs ("build", "build:*"). Defaults to "build*".

	.PARAMETER Exclude
		Folder names never searched (UiExclude).

	.PARAMETER MaxDepth
		How many folder levels below -Root to search. Defaults to 6.

	.EXAMPLE
		Find-NpmBuildCandidates -Root "C:\Repos\MyProject" -ScriptPattern "build" -Exclude e2e, docs
		Returns, for example, "C:\Repos\MyProject\src\ui".
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Root,

		[Parameter()]
		[string]$ScriptPattern = "build*",

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Exclude = @(),

		[Parameter()]
		[int]$MaxDepth = 6
	)

	if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
		return @()
	}

	if ([string]::IsNullOrWhiteSpace($ScriptPattern)) { $ScriptPattern = "build*" }

	$skip = @("node_modules", ".git") + @($Exclude)
	$found = [System.Collections.Generic.List[string]]::new()

	$queue = [System.Collections.Generic.Queue[object]]::new()
	$queue.Enqueue(@{ Directory = (Get-Item -LiteralPath $Root); Depth = 0 })
	while ($queue.Count -gt 0) {
		$current = $queue.Dequeue()
		$packageJson = Join-Path -Path $current.Directory.FullName -ChildPath "package.json"
		if (Test-Path -LiteralPath $packageJson -PathType Leaf) {
			if (@(Get-NpmBuildScripts -Path $packageJson -Pattern $ScriptPattern).Count -gt 0) {
				$found.Add($current.Directory.FullName)
			}
		}
		if ($current.Depth -ge $MaxDepth) { continue }
		foreach ($directory in @(Get-ChildItem -LiteralPath $current.Directory.FullName -Directory -ErrorAction SilentlyContinue)) {
			if ($skip -contains $directory.Name -or $directory.Name.StartsWith(".")) { continue }
			$queue.Enqueue(@{ Directory = $directory; Depth = $current.Depth + 1 })
		}
	}

	return @($found | Sort-Object { $_.Length -ne $Root.TrimEnd('\', '/').Length }, { $_ })
}
