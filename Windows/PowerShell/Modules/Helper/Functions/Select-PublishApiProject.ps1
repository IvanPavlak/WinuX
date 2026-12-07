function Select-PublishApiProject {
	<#
	.SYNOPSIS
		Finds the .NET project Publish-Project publishes, with a menu when there are several.

	.DESCRIPTION
		Config mode (-SearchPath given, the project's Projects.<Name>.Api folder): searches that
		folder with Find-PublishApiProjects. Filesystem fallback (no -SearchPath): finds the
		solution file (.sln or .slnx) around the current folder with Find-Item, as DotnetPublish always did, and
		searches the solution folder.

		One project with publish profiles is taken as-is; several give a menu. Returns the
		project record (Name, ProjectFile, Path, Profiles), or $null after logging why nothing
		was found or selected.

	.PARAMETER SearchPath
		The folder to search; omit for the solution-file fallback.

	.EXAMPLE
		$apiProject = Select-PublishApiProject
		Finds the solution around the current folder and picks its project with publish profiles.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Position = 0)]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$SearchPath
	)

	if (-not [string]::IsNullOrWhiteSpace($SearchPath)) {
		if (-not (Test-Path -LiteralPath $SearchPath -PathType Container)) {
			Write-LogError "The API folder [$SearchPath] does not exist!"
			return $null
		}
		$root = $SearchPath
	}
	else {
		# "*.sln?" takes MyProject.sln and the XML format MyProject.slnx alike.
		$solution = Find-Item -Pattern "*.sln?" -SearchTarget "File" -MaxDownwardDepth 5 -MaxUpwardDepth 5 -SearchMessage "[Searching for a solution file]" -SuccessMessage "Found solution file [{0}]"
		if (-not $solution) {
			Write-LogError "Please ensure this method is ran within a repository that contains a .NET solution!"
			return $null
		}
		$root = $solution.Path
	}

	$projects = @(Find-PublishApiProjects -Path $root)

	if ($projects.Count -eq 0) {
		Write-LogError "No projects with publish profiles found under [$root]!"
		return $null
	}

	if ($projects.Count -eq 1) {
		Write-LogSuccess "Found project with a publishing profile => [$($projects[0].Name)]"
		return $projects[0]
	}

	$options = @($projects | ForEach-Object {
			$count = $_.Profiles.Count
			"$($_.Name) ($count profile$(if ($count -ne 1) { 's' }))"
		})

	$selected = Resolve-Selection -OptionList $options -MenuTitle "[Available Projects with Publish Profiles]" -PromptMessage "Enter the number of the project to publish"
	if (-not $selected) {
		Write-LogError "No project selected. Exiting..."
		return $null
	}

	$index = [Array]::IndexOf($options, [string]@($selected)[0])
	if ($index -lt 0) {
		return $null
	}

	return $projects[$index]
}
