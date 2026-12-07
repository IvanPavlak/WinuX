function Find-PublishApiProjects {
	<#
	.SYNOPSIS
		Finds the .NET projects under a folder that carry publish profiles.

	.DESCRIPTION
		Pure helper of Publish-Project. Walks -Path (never descending into bin, obj, node_modules
		or a folder whose name starts with a dot: .git, .vs, a tool's worktree copies) for *.csproj files and keeps the ones whose Properties\PublishProfiles folder
		holds at least one *.pubxml. The profile names are the .pubxml base names, used as-is
		(spaces included), sorted.

		Returns one [PSCustomObject] per project, sorted by path: Name (the .csproj base name),
		ProjectFile, Path (its folder) and Profiles (string[]). Nothing when no project has a
		profile.

	.PARAMETER Path
		The folder to search: the solution folder or the configured Projects.<Name>.Api folder.

	.PARAMETER MaxDepth
		How many folder levels below -Path to search. Defaults to 6.

	.EXAMPLE
		Find-PublishApiProjects -Path "C:\Repos\MyProject"
		Lists every project with its publish profile names.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Path,

		[Parameter()]
		[int]$MaxDepth = 6
	)

	if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
		return
	}

	$skip = @("bin", "obj", "node_modules", ".git", ".vs")
	$projectFiles = [System.Collections.Generic.List[System.IO.FileInfo]]::new()

	# Breadth-first walk so the skipped folders are never entered (node_modules can be huge).
	$queue = [System.Collections.Generic.Queue[object]]::new()
	$queue.Enqueue(@{ Directory = (Get-Item -LiteralPath $Path); Depth = 0 })
	while ($queue.Count -gt 0) {
		$current = $queue.Dequeue()
		foreach ($file in @(Get-ChildItem -LiteralPath $current.Directory.FullName -Filter "*.csproj" -File -ErrorAction SilentlyContinue)) {
			$projectFiles.Add($file)
		}
		if ($current.Depth -ge $MaxDepth) { continue }
		foreach ($directory in @(Get-ChildItem -LiteralPath $current.Directory.FullName -Directory -ErrorAction SilentlyContinue)) {
			# Dot-folders (.git, .vs, an agent's or a tool's worktrees) hold copies, not the project.
			if ($skip -contains $directory.Name -or $directory.Name.StartsWith(".")) { continue }
			$queue.Enqueue(@{ Directory = $directory; Depth = $current.Depth + 1 })
		}
	}

	foreach ($projectFile in ($projectFiles | Sort-Object FullName)) {
		$profilesPath = Join-Path -Path $projectFile.DirectoryName -ChildPath "Properties\PublishProfiles"
		if (-not (Test-Path -LiteralPath $profilesPath -PathType Container)) { continue }

		$profiles = @(Get-ChildItem -LiteralPath $profilesPath -Filter "*.pubxml" -File -ErrorAction SilentlyContinue |
				ForEach-Object { $_.BaseName } |
				Sort-Object)

		if ($profiles.Count -eq 0) { continue }

		[pscustomobject]@{
			Name        = $projectFile.BaseName
			ProjectFile = $projectFile.FullName
			Path        = $projectFile.DirectoryName
			Profiles    = $profiles
		}
	}
}
