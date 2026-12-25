function Expand-MenuGroups {
	<#
	.SYNOPSIS
		Flattens the groups of every menu section of a configuration, and keeps them for the menus.

	.DESCRIPTION
		Runs once per configuration load, right after Configuration.local.psd1 is merged and
		before Expand-WorkspaceTemplates (Load-PathConfiguration). Entries of a section that a menu
		is built from may be written inside groups (Split-MenuSection has the rule). A section that
		has some is replaced by its entries as one flat list, so that everything that reads the
		section - Get-OrderedEntry, Get-OrderedNames, Open-Workspace, Expand-WorkspaceTemplates -
		needs to know nothing about groups. Only the menus show them.

		Two runtime keys are written, by this function only; they are not settings:
			MenuGroups      - for every section with groups its names, still grouped, which the
			                  menu hands to Resolve-Selection as -OptionGroups. Empty when no
			                  section has any
			MenuGroupErrors - the problems found, which Test-ConfigurationSchema reports

		Every name of a section has to be unique, group names included, because an entry is opened
		by its name alone. Nothing is dropped when one is not: the first entry of that name is the
		one that opens, and an entry goes before a group.

		A section without groups is left as it is. So is a configuration this function has
		already flattened: what was recorded the first time stays, the errors included.

		Sections that may have groups:
			- ordered sections: WorkspaceActions, ProjectActions, AcrobatPdfGroups,
			  WakeOnLanConfig, Locales, KeyboardLayoutSets, NerdFonts
			- lists of records with a Name: VSCodeProjects, VisualStudioSolutions,
			  ProjectTerminals, RunnableProjectMappings, DockerCleanupActions

	.PARAMETER Configuration
		The configuration hashtable to change in place. Defaults to $global:Configuration.

	.EXAMPLE
		Expand-MenuGroups -Configuration $global:Configuration
		$global:Configuration.WorkspaceActions now holds the workspaces without their groups.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0)]
		[AllowNull()]
		[hashtable]$Configuration = $global:Configuration
	)

	if ($null -eq $Configuration) { return }

	$orderedSections = @('WorkspaceActions', 'ProjectActions', 'AcrobatPdfGroups', 'WakeOnLanConfig', 'Locales', 'KeyboardLayoutSets', 'NerdFonts')
	$recordSections = @('VSCodeProjects', 'VisualStudioSolutions', 'ProjectTerminals', 'RunnableProjectMappings', 'DockerCleanupActions')

	$menuGroups = @{}
	$errors = [System.Collections.Generic.List[string]]::new()

	foreach ($section in $orderedSections + $recordSections) {
		$value = $Configuration[$section]
		if ($null -eq $value -or $value -is [System.Collections.IDictionary]) { continue }

		$isRecordSection = $recordSections -contains $section
		$split = Split-MenuSection -Section $value -Record:$isRecordSection
		$names = if ($isRecordSection) { @($split.Entries | ForEach-Object { $_.Name }) } else { @(Get-OrderedNames $split.Entries) }

		foreach ($name in $split.Mixed) {
			$form = if ($isRecordSection) { '@{ Name = "<name>"; ... }' } else { '@{ <name> = @(...) } or @{ <name> = @{...} }' }
			$errors.Add("$section.$name looks like a group but holds something else as well, so it is read as one entry - a group holds only entries, $form, and other groups")
		}
		foreach ($repeated in @(@($names) + $split.Groups | Where-Object { $_ } | Group-Object | Where-Object { $_.Count -gt 1 })) {
			$errors.Add("$section has the name [$($repeated.Name)] $($repeated.Count) times - names are unique within a section, groups included$(if (-not $isRecordSection) { ', and only the first entry of a name opens' })")
		}

		if ($split.Groups.Count -gt 0) {
			$Configuration[$section] = $split.Entries
			$menuGroups[$section] = $split.Tree
		}
	}

	# Flattened before: there are no groups left to find, and what was recorded then still holds
	if ($menuGroups.Count -eq 0 -and $Configuration['MenuGroups'] -is [System.Collections.IDictionary]) { return }

	$Configuration['MenuGroups'] = $menuGroups
	$Configuration['MenuGroupErrors'] = $errors.ToArray()
}
