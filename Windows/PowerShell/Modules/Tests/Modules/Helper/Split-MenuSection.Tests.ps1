#Requires -Modules Pester

BeforeAll {
	$FunctionsPath = Join-Path (Get-RepositoryPath).Modules "Helper\Functions"

	. "$FunctionsPath\Get-OrderedNames.ps1"
	. "$FunctionsPath\Split-MenuSection.ps1"

	# The tree as text: Group(entry entry) entry
	function Format-Tree {
		param($Tree)
		@(foreach ($node in $Tree) {
				$name = @($node.Keys)[0]
				$value = @($node.Values)[0]
				if ($value -is [string]) { $value | Should -BeExactly $name; $name } else { "$name($(Format-Tree $value))" }
			}) -join ' '
	}
}

Describe "Split-MenuSection" {
	BeforeEach {
		$script:Plain = @{ Zulu = @(@{ Action = 'Open-Rider' }) }
		$script:Templated = @{ MyProject = @{ Template = 'Project' } }
		$script:NoActions = @{ Bare = @() }
	}

	It "returns a section without groups as it is" {
		$split = Split-MenuSection @($script:Plain, $script:Templated, $script:NoActions)

		$split.Entries.Count | Should -Be 3
		[object]::ReferenceEquals($split.Entries[0], $script:Plain) | Should -BeTrue
		[object]::ReferenceEquals($split.Entries[1], $script:Templated) | Should -BeTrue
		[object]::ReferenceEquals($split.Entries[2], $script:NoActions) | Should -BeTrue
		Format-Tree $split.Tree | Should -BeExactly 'Zulu MyProject Bare'
		$split.Groups.Count | Should -Be 0
		$split.Mixed.Count | Should -Be 0
	}

	It "takes the entries out of groups of any depth, in the order they are written" {
		$split = Split-MenuSection @(
			@{ Samples = @($script:Plain, @{ Deep = @($script:Templated, $script:NoActions) }) }
			@{ Alpha = @(@{ Action = 'Open-Discord' }) }
		)

		Get-OrderedNames $split.Entries | Should -Be @('Zulu', 'MyProject', 'Bare', 'Alpha')
		[object]::ReferenceEquals($split.Entries[1], $script:Templated) | Should -BeTrue
		Format-Tree $split.Tree | Should -BeExactly 'Samples(Zulu Deep(MyProject Bare)) Alpha'
		$split.Groups | Should -Be @('Samples', 'Deep')
	}

	It "recognises a group that holds a single entry, also inside another one" {
		# A list of one is easily unrolled on the way, and the group then looks like an entry
		$split = Split-MenuSection @(
			@{ Work = @($script:Templated) }
			@{ Outer = @(@{ Inner = @($script:Plain) }) }
		)

		Get-OrderedNames $split.Entries | Should -Be @('MyProject', 'Zulu')
		Format-Tree $split.Tree | Should -BeExactly 'Work(MyProject) Outer(Inner(Zulu))'
		$split.Groups | Should -Be @('Work', 'Outer', 'Inner')
	}

	It "does not take <Name> for a group" -ForEach @(
		@{ Name = 'an action list'; Value = @(@{ Action = 'Open-Discord' }, @{ Action = 'Open-Browser'; Parameters = @{ NoMenu = $true } }) }
		@{ Name = 'an action list of one'; Value = @(@{ Action = 'Open-Discord' }) }
		@{ Name = 'an empty list'; Value = @() }
		@{ Name = 'a templated entry'; Value = @{ Template = 'Project'; Add = @(@{ Action = 'Open-Discord' }) } }
		@{ Name = 'a hashtable of one hashtable'; Value = @{ Variables = @{ Repository = 'MyRepo' } } }
		@{ Name = 'a list of paths'; Value = @('{Dev}\One.pdf', '{Dev}\Two.pdf') }
		@{ Name = 'a string'; Value = 'text' }
	) {
		$split = Split-MenuSection @(, @{ MyEntry = $Value })

		$split.Groups.Count | Should -Be 0
		$split.Mixed.Count | Should -Be 0
		Format-Tree $split.Tree | Should -BeExactly 'MyEntry'
		$split.Entries.Count | Should -Be 1
	}

	It "keeps a list that mixes entries with actions as one entry and names it" {
		$split = Split-MenuSection @(@{ Outer = @(@{ Work = @($script:Templated, @{ Action = 'Open-Discord' }) }) })

		Get-OrderedNames $split.Entries | Should -Be @('Work')
		$split.Groups | Should -Be @('Outer')
		$split.Mixed | Should -Be @('Work')
	}

	It "names a list that is written like a group but holds no entries" {
		$split = Split-MenuSection @(, @{ Manuals = @(@{ One = 'a' }, @{ Two = 'b' }) })

		$split.Groups.Count | Should -Be 0
		$split.Mixed | Should -Be @('Manuals')
		Format-Tree $split.Tree | Should -BeExactly 'Manuals'
	}

	Context "a list of records" {
		It "returns a section without groups as it is" {
			$first = @{ Name = 'MyProject'; Path = 'a' }
			$split = Split-MenuSection @($first, @{ Name = 'MyRepo' }) -Record

			$split.Entries.Count | Should -Be 2
			[object]::ReferenceEquals($split.Entries[0], $first) | Should -BeTrue
			Format-Tree $split.Tree | Should -BeExactly 'MyProject MyRepo'
			$split.Groups.Count | Should -Be 0
			$split.Mixed.Count | Should -Be 0
		}

		It "takes the records out of groups of any depth, in the order they are written" {
			$split = Split-MenuSection -Record @(
				@{ Work = @(@{ Name = 'MyProject'; Paths = @('Api') }, @{ Deep = @(, @{ Name = 'MyRepo' }) }) }
				@{ Name = 'MyOrg'; Commands = @{ Api = 'dotnet run' } }
			)

			$split.Entries | ForEach-Object { $_.Name } | Should -Be @('MyProject', 'MyRepo', 'MyOrg')
			Format-Tree $split.Tree | Should -BeExactly 'Work(MyProject Deep(MyRepo)) MyOrg'
			$split.Groups | Should -Be @('Work', 'Deep')
			$split.Mixed.Count | Should -Be 0
		}

		It "names <Case> as a mistake and keeps it as it is" -ForEach @(
			@{ Case = 'a group with something else in it'; Value = @(@{ Name = 'MyProject' }, 'text') }
			@{ Case = 'a record inside that has no Name'; Value = @(@{ Name = 'MyProject' }, @{ Path = 'a'; Kind = 'b' }) }
			@{ Case = 'an empty group'; Value = @() }
		) {
			$split = Split-MenuSection @(@{ Work = $Value }, @{ Name = 'MyOrg' }) -Record

			$split.Mixed | Should -Be @('Work')
			$split.Groups.Count | Should -Be 0
			$split.Entries.Count | Should -Be 2
			Format-Tree $split.Tree | Should -BeExactly 'MyOrg'
		}
	}

	It "accepts a missing section, and gives a plain hashtable back" {
		(Split-MenuSection $null).Entries.Count | Should -Be 0
		(Split-MenuSection $null).Tree.Count | Should -Be 0

		# Enough names that the order of the hashtable, which differs between shells, is not the sorted one by chance
		$legacy = @{}
		foreach ($name in 'Zulu', 'Mike', 'Alpha', 'Tango', 'Echo', 'Kilo') { $legacy[$name] = @(@{ Action = 'Open-Rider' }) }
		$split = Split-MenuSection $legacy
		[object]::ReferenceEquals($split.Entries[0], $legacy) | Should -BeTrue
		Format-Tree $split.Tree | Should -BeExactly 'Alpha Echo Kilo Mike Tango Zulu'

		$single = @{ Work = @(, @{ MyProject = @(@{ Action = 'Open-Rider' }) }) }
		$split = Split-MenuSection $single
		[object]::ReferenceEquals($split.Entries[0], $single) | Should -BeTrue
		$split.Groups.Count | Should -Be 0
	}
}
