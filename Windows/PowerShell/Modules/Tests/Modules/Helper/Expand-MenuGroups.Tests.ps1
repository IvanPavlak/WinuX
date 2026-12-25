#Requires -Modules Pester

BeforeAll {
	$FunctionsPath = Join-Path (Get-RepositoryPath).Modules "Helper\Functions"

	foreach ($name in 'Get-OrderedNames', 'Get-OrderedEntry', 'Get-ConfigSetting', 'Split-MenuSection', 'Expand-MenuGroups', 'Resolve-WorkspaceTemplate', 'Expand-WorkspaceTemplates') {
		. "$FunctionsPath\$name.ps1"
	}
}

Describe "Expand-MenuGroups" {
	BeforeEach {
		Mock Write-LogError { }

		$script:Configuration = @{
			WorkspaceTemplates = @{ Project = @{ Actions = @(@{ Action = 'Open-Project'; Parameters = @{ Project = '{Workspace}' } }) } }
			WorkspaceActions   = @(
				@{ Zulu = @(@{ Action = 'Open-Rider' }) }
				@{ Work = @(
						@{ MyProject = @{ Template = 'Project' } }
						@{ MyOrg = @(@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = '{Workspace}' } }) }
					)
				}
			)
		}
	}

	It "replaces a section that has groups with its entries, and keeps the groups for the menu" {
		Expand-MenuGroups -Configuration $script:Configuration

		Get-OrderedNames $script:Configuration.WorkspaceActions | Should -Be @('Zulu', 'MyProject', 'MyOrg')
		$tree = @(Get-ConfigSetting -Path 'MenuGroups.WorkspaceActions' -Default @() -Configuration $script:Configuration)
		$tree.Count | Should -Be 2
		$tree[0].Zulu | Should -BeExactly 'Zulu'
		@($tree[1].Work | ForEach-Object { @($_.Keys)[0] }) | Should -Be @('MyProject', 'MyOrg')
		$script:Configuration.MenuGroupErrors.Count | Should -Be 0
	}

	It "leaves the templates and {Workspace} of grouped workspaces to Expand-WorkspaceTemplates" {
		Expand-MenuGroups -Configuration $script:Configuration
		$null = Expand-WorkspaceTemplates -Configuration $script:Configuration

		@(Get-OrderedEntry $script:Configuration.WorkspaceActions 'MyProject')[0].Parameters.Project | Should -Be 'MyProject'
		@(Get-OrderedEntry $script:Configuration.WorkspaceActions 'MyOrg')[0].Parameters.WorkspaceName | Should -Be 'MyOrg'
		$script:Configuration.WorkspaceTemplateEntries.Contains('MyProject') | Should -BeTrue
	}

	It "does not touch a section without groups" {
		$flat = @(@{ Zulu = @(@{ Action = 'Open-Rider' }) }, @{ Alpha = @{ Template = 'Project' } })
		$configuration = @{ WorkspaceActions = $flat }

		Expand-MenuGroups -Configuration $configuration

		[object]::ReferenceEquals($configuration.WorkspaceActions, $flat) | Should -BeTrue
		$configuration.MenuGroups.Count | Should -Be 0
		$configuration.MenuGroupErrors.Count | Should -Be 0
	}

	It "keeps what it recorded when it runs again" {
		$script:Configuration.WorkspaceActions += @{ Work = @(@{ Action = 'Open-Discord' }) }
		Expand-MenuGroups -Configuration $script:Configuration
		$groups = $script:Configuration.MenuGroups

		Expand-MenuGroups -Configuration $script:Configuration

		[object]::ReferenceEquals($script:Configuration.MenuGroups, $groups) | Should -BeTrue
		$script:Configuration.MenuGroupErrors.Count | Should -Be 1
	}

	It "reports a name used by <Case>, and drops nothing" -ForEach @(
		@{ Case = 'two workspaces of a flat section'; Section = @(@{ MyOrg = @() }, @{ myorg = @() }); Name = 'MyOrg'; Entries = 2 }
		@{ Case = 'workspaces of two groups'; Section = @(@{ One = @(@{ MyOrg = @() }) }, @{ Two = @(@{ MyOrg = @() }) }); Name = 'MyOrg'; Entries = 2 }
		@{ Case = 'a workspace and a group'; Section = @(@{ Work = @() }, @{ Work = @(@{ MyOrg = @() }) }); Name = 'Work'; Entries = 2 }
		@{ Case = 'two groups'; Section = @(@{ Work = @(@{ One = @() }) }, @{ Work = @(@{ Two = @() }) }); Name = 'Work'; Entries = 2 }
	) {
		$configuration = @{ WorkspaceActions = $Section }

		Expand-MenuGroups -Configuration $configuration

		$configuration.MenuGroupErrors.Count | Should -Be 1
		$configuration.MenuGroupErrors[0] | Should -BeLike "WorkspaceActions has the name ``[$Name``] 2 times*"
		@($configuration.WorkspaceActions).Count | Should -Be $Entries
	}

	It "reports a group with an action list row in it" {
		$configuration = @{ WorkspaceActions = @(, @{ Work = @(@{ MyOrg = @() }, @{ Action = 'Open-Discord' }) }) }

		Expand-MenuGroups -Configuration $configuration

		$configuration.MenuGroupErrors.Count | Should -Be 1
		$configuration.MenuGroupErrors[0] | Should -BeLike 'WorkspaceActions.Work looks like a group but holds something else as well*'
		Get-OrderedNames $configuration.WorkspaceActions | Should -Be @('Work')
	}

	It "flattens the ordered section <_>" -ForEach @(
		'ProjectActions', 'AcrobatPdfGroups', 'WakeOnLanConfig', 'Locales', 'KeyboardLayoutSets', 'NerdFonts'
	) {
		$configuration = @{ $_ = @(@{ Work = @(@{ One = @('a') }, @{ Two = @{ Code = 'b' } }) }, @{ Three = @('c') }) }

		Expand-MenuGroups -Configuration $configuration

		Get-OrderedNames $configuration.$_ | Should -Be @('One', 'Two', 'Three')
		@($configuration.MenuGroups.$_)[0].Work.Count | Should -Be 2
		$configuration.MenuGroupErrors.Count | Should -Be 0
	}

	It "flattens the record section <_>" -ForEach @(
		'VSCodeProjects', 'VisualStudioSolutions', 'ProjectTerminals', 'RunnableProjectMappings', 'DockerCleanupActions'
	) {
		$configuration = @{ $_ = @(@{ Work = @(@{ Name = 'One' }, @{ Name = 'Two'; Paths = @('Api') }) }, @{ Name = 'Three' }) }

		Expand-MenuGroups -Configuration $configuration

		$configuration.$_.Name | Should -Be @('One', 'Two', 'Three')
		@($configuration.MenuGroups.$_)[0].Work.Count | Should -Be 2
		$configuration.MenuGroupErrors.Count | Should -Be 0
	}

	It "compares the names of records" {
		$configuration = @{ VSCodeProjects = @(@{ Name = 'MyRepo'; Path = 'a' }, @{ Work = @(@{ Name = 'MyRepo'; Path = 'b' }, @{ Name = 'MyOrg'; Path = 'c' }) }) }

		Expand-MenuGroups -Configuration $configuration

		$configuration.MenuGroupErrors | Should -Be @('VSCodeProjects has the name [MyRepo] 2 times - names are unique within a section, groups included')
	}

	It "changes nothing but the groups in the shipped configuration, and finds no mistake in it" {
		$path = Join-Path (Get-RepositoryPath).PowerShell 'Configuration.psd1'
		$shipped = Import-PowerShellDataFile $path -SkipLimitCheck
		$flattened = Import-PowerShellDataFile $path -SkipLimitCheck

		Expand-MenuGroups -Configuration $flattened

		$flattened.MenuGroupErrors.Count | Should -Be 0
		foreach ($section in $shipped.Keys | Where-Object { -not $flattened.MenuGroups.Contains($_) }) {
			ConvertTo-Json $flattened[$section] -Depth 30 -Compress | Should -BeExactly (ConvertTo-Json $shipped[$section] -Depth 30 -Compress) -Because $section
		}
	}

	It "skips a missing section, a plain hashtable and a missing configuration" {
		$legacy = @{ Zulu = @(@{ Action = 'Open-Rider' }) }
		$configuration = @{ WorkspaceActions = $legacy }
		Expand-MenuGroups -Configuration $configuration
		[object]::ReferenceEquals($configuration.WorkspaceActions, $legacy) | Should -BeTrue

		$empty = @{}
		Expand-MenuGroups -Configuration $empty
		$empty.ContainsKey('WorkspaceActions') | Should -BeFalse
		$empty.MenuGroups.Count | Should -Be 0

		{ Expand-MenuGroups -Configuration $null } | Should -Not -Throw
	}
}
