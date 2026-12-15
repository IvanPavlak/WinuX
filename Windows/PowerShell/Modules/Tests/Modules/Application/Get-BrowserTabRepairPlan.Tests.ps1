#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Find-BrowserTabForUrl.ps1"
	. "$ModuleRoot\Application\Functions\Get-BrowserTabAssignment.ps1"
	. "$ModuleRoot\Application\Functions\Get-BrowserTabRepairPlan.ps1"

	function New-TestWindow {
		param([int]$Handle, [string[]]$TabNames)
		$index = 0
		[PSCustomObject]@{
			Handle = [IntPtr]$Handle
			Tabs   = @($TabNames | ForEach-Object { [PSCustomObject]@{ Index = $index++; Name = $_; IsSelected = $false; InTabGroup = $false } })
		}
	}
}

Describe "Get-BrowserTabRepairPlan" {
	BeforeEach {
		# A tab holds a URL when its name is the URL's last path segment, or one of the names that
		# segment lists after '=' (a loose match on several tabs): enough to drive the plan. With
		# -SiteOnly, a tab named "Another page..." is another page of every URL's site.
		Mock Find-BrowserTabForUrl {
			if ($SiteOnly) {
				$indexes = @(for ($i = 0; $i -lt $TabName.Count; $i++) { if ($TabName[$i] -like 'Another page*') { $i } })
				if ($All) { return , [int[]]$indexes }
				if ($indexes.Count -gt 0) { return $indexes[0] }
				return -1
			}
			$wanted = ($Url -split '/')[-1]
			$accepted = if ($wanted -match '=') { ($wanted -split '=')[1] -split ',' } else { @($wanted) }
			$indexes = @(for ($i = 0; $i -lt $TabName.Count; $i++) {
					if ($SkipIndex -notcontains $i -and $accepted -contains $TabName[$i]) { $i }
				})
			if ($All) { return , [int[]]$indexes }
			if ($indexes.Count -gt 0) { return $indexes[0] }
			return -1
		}

		$script:Specs = @(
			[PSCustomObject]@{ Url = 'https://example.com/One' }
			[PSCustomObject]@{ Url = 'https://example.com/Two' }
			[PSCustomObject]@{ Url = 'https://example.com/Three' }
		)
	}

	It "reports a URL unconfirmed, not missing, when its window holds only another page of its site" {
		# A path URL beside another page of its site: that page may be it under another title.
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Another page')) -Specs @($script:Specs[0])

		$plan.Status | Should -Be 'Complete'
		$plan.WindowHandle | Should -Be ([IntPtr]1)
		$plan.Assignment | Should -Be @(-1)
		$plan.Missing.Count | Should -Be 0
		$plan.Unconfirmed | Should -Be @(0)
	}

	It "looks for other pages of a site only for a URL left without a tab" {
		Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'Two', 'Three')) -Specs $script:Specs | Out-Null

		Should -Invoke Find-BrowserTabForUrl -Times 0 -ParameterFilter { $SiteOnly }
	}

	It "does not take a window where only one URL of the group has another page of its site" {
		# A video window beside a group of the video site's subscriptions, a tracker and a wiki.
		Mock Find-BrowserTabForUrl {
			if ($SiteOnly -and $Url -like '*/One') { return , [int[]]@(0) }
			return , [int[]]@()
		}

		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Another page', 'Weather')) -Specs $script:Specs

		$plan.Status | Should -Be 'NotOpen'
	}

	It "does not take a window where one other page of a site would have to serve two URLs" {
		# Two questions of one site against a window of one unrelated question and a weather page.
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Another page', 'Weather')) -Specs @($script:Specs[0], $script:Specs[1])

		$plan.Status | Should -Be 'NotOpen'
	}

	It "counts each other page of a site for one URL only" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'Another page')) -Specs $script:Specs

		$plan.Unconfirmed | Should -Be @(1)
		$plan.Missing | Should -Be @(2)
		$plan.Status | Should -Be 'NeedsRepair'
	}

	It "reports a closed repository URL missing even beside an unrecognized tab of its host" {
		# Another repository of the same owner is unrecognized, but owner/repo titles are exact:
		# it is never this repository, so the same-host rule must not hold the URL back.
		Mock Get-ConfigSetting { @{ 'example.com' = @{ ReservedOwners = @('settings') } } } -ParameterFilter { $Path -eq 'BrowserGroupMatching.TabAware.RepositoryHosts' }
		$specs = @(
			[PSCustomObject]@{ Url = 'https://example.com/MyOrg/One' }
			[PSCustomObject]@{ Url = 'https://example.com/MyOrg/Two' }
		)

		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'MyOrg/Other')) -Specs $specs

		$plan.Missing | Should -Be @(1)
		$plan.Unconfirmed.Count | Should -Be 0
	}

	It "reports Complete when the group is the window's first tabs in config order" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'Two', 'Three', 'Extra')) -Specs $script:Specs

		$plan.Status | Should -Be 'Complete'
		$plan.WindowHandle | Should -Be ([IntPtr]1)
		$plan.Missing.Count | Should -Be 0
	}

	It "reports the missing URL when only two of three are open" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'Three')) -Specs $script:Specs

		$plan.Status | Should -Be 'NeedsRepair'
		$plan.Missing | Should -Be @(1)
		$plan.Assignment | Should -Be @(0, -1, 1)
	}

	It "reports a misordered group" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Two', 'One', 'Three')) -Specs $script:Specs

		$plan.Status | Should -Be 'NeedsRepair'
		$plan.Missing.Count | Should -Be 0
		$plan.Assignment | Should -Be @(1, 0, 2)
	}

	It "reports NotOpen when no window holds any URL of the group" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Inbox', 'Calendar')) -Specs $script:Specs

		$plan.Status | Should -Be 'NotOpen'
		$plan.WindowHandle | Should -BeNullOrEmpty
	}

	It "picks the window holding the most URLs of the group" {
		$windows = @(
			New-TestWindow 1 @('One')
			New-TestWindow 2 @('Two', 'Three')
		)

		(Get-BrowserTabRepairPlan -Windows $windows -Specs $script:Specs).WindowHandle | Should -Be ([IntPtr]2)
	}

	It "breaks a tie for the window whose first tab is the group's first URL" {
		$windows = @(
			New-TestWindow 1 @('Two', 'Three')
			New-TestWindow 2 @('One', 'Two')
		)

		(Get-BrowserTabRepairPlan -Windows $windows -Specs $script:Specs).WindowHandle | Should -Be ([IntPtr]2)
	}

	It "breaks a remaining tie for the window listed first" {
		$windows = @(
			New-TestWindow 1 @('Two', 'Three')
			New-TestWindow 2 @('Three', 'Two')
		)

		(Get-BrowserTabRepairPlan -Windows $windows -Specs $script:Specs).WindowHandle | Should -Be ([IntPtr]1)
	}

	It "never takes a window led by a tab outside the group" {
		# A group tab inside another window (another group's, or tabs opened by hand) must not
		# pull that window to this group: moving the tab to the front would take the window away
		# from what it shows now.
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Chat', 'One')) -Specs $script:Specs

		$plan.Status | Should -Be 'NotOpen'
	}

	It "takes a window led by a duplicate group tab the assignment gives to no URL" {
		# The last URL's nearest tab is its copy at the end, so the copy leading the window goes
		# to no URL; it is still a group tab, so the window is the group's.
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Three', 'One', 'Two', 'Three')) -Specs $script:Specs

		$plan.Status | Should -Be 'NeedsRepair'
		$plan.WindowHandle | Should -Be ([IntPtr]1)
		$plan.Assignment | Should -Be @(1, 2, 3)
	}

	It "maps duplicates of one URL to a single tab and leaves the others alone" {
		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('One', 'One', 'Two', 'Three')) -Specs $script:Specs

		$plan.Assignment | Should -Be @(0, 2, 3)
		$plan.Status | Should -Be 'NeedsRepair'
	}

	It "does not let a loosely matching URL take the only tab another URL matches" {
		# The first URL matches both tabs, the second only the first: in config order, first match
		# first, the second URL would be reported missing.
		$specs = @(
			[PSCustomObject]@{ Url = 'https://example.com/a=Mail,Inbox' }
			[PSCustomObject]@{ Url = 'https://example.com/b=Mail' }
		)

		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Mail', 'Inbox')) -Specs $specs

		$plan.Assignment | Should -Be @(1, 0)
		$plan.Missing.Count | Should -Be 0
		$plan.Status | Should -Be 'NeedsRepair'
	}

	It "keeps a URL on the tab at its own position when several tabs match it" {
		$specs = @(
			[PSCustomObject]@{ Url = 'https://example.com/a=Mail' }
			[PSCustomObject]@{ Url = 'https://example.com/b=Mail' }
		)

		$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Mail', 'Mail')) -Specs $specs

		$plan.Assignment | Should -Be @(0, 1)
		$plan.Status | Should -Be 'Complete'
	}

	Context "Two URLs of one site" {
		# Two accounts of one mail service: their tabs share keywords, and a tab showing a message
		# instead of the inbox matches neither.
		BeforeEach {
			$script:MailSpecs = @(
				[PSCustomObject]@{ Url = 'https://mail.example.com/u/0=Inbox' }
				[PSCustomObject]@{ Url = 'https://mail.example.com/u/1=Inbox' }
			)
		}

		It "does not open the second again while an unrecognized tab may be it" {
			$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Inbox', 'A message')) -Specs $script:MailSpecs

			$plan.Missing.Count | Should -Be 0
			$plan.Unconfirmed | Should -Be @(1)
			$plan.Status | Should -Be 'Complete'
		}

		It "still reports it missing when the window has no unrecognized tab" {
			$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Inbox')) -Specs $script:MailSpecs

			$plan.Missing | Should -Be @(1)
			$plan.Unconfirmed.Count | Should -Be 0
		}

		It "counts each unrecognized tab for one URL only" {
			$specs = @($script:MailSpecs) + [PSCustomObject]@{ Url = 'https://mail.example.com/u/2=Inbox' }

			$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Inbox', 'A message')) -Specs $specs

			$plan.Unconfirmed | Should -Be @(1)
			$plan.Missing | Should -Be @(2)
		}

		It "reports a URL of another site missing even with an unrecognized tab" {
			$specs = @($script:MailSpecs[0], [PSCustomObject]@{ Url = 'https://calendar.example.com/Week' })

			$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Inbox', 'A message')) -Specs $specs

			$plan.Missing | Should -Be @(1)
		}
	}

	Context "Exact matches before keywords" {
		BeforeEach {
			# Ground has an exact match (its site name); Bbc and Pbs only generic keywords, and
			# Bbc's keyword also turns up in the Ground News tab.
			Mock Find-BrowserTabForUrl {
				$exactNames = @{ Ground = @('Ground News') }
				$keywordNames = @{ Bbc = @('BBC', 'Ground News'); Pbs = @('BBC'); Ground = @('Ground News') }
				$names = if ($Exact) { $exactNames[($Url -split '/')[-1]] } else { $keywordNames[($Url -split '/')[-1]] }
				$indexes = @(for ($i = 0; $i -lt $TabName.Count; $i++) {
						if ($SkipIndex -notcontains $i -and @($names) -contains $TabName[$i]) { $i }
					})
				, [int[]]$indexes
			}
			$script:NewsSpecs = @(
				[PSCustomObject]@{ Url = 'https://example.com/Bbc' }
				[PSCustomObject]@{ Url = 'https://example.com/Pbs' }
				[PSCustomObject]@{ Url = 'https://example.com/Ground' }
			)
		}

		It "never lets a keyword take a tab an exact match gives to another URL" {
			$plan = Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Ground News', 'BBC')) -Specs $script:NewsSpecs

			$plan.Assignment | Should -Be @(1, -1, 0)
			$plan.Missing | Should -Be @(1)
		}

		It "asks the keyword matching to skip the tabs exact matches claimed" {
			[void](Get-BrowserTabRepairPlan -Windows @(New-TestWindow 1 @('Ground News', 'BBC')) -Specs $script:NewsSpecs)

			Should -Invoke Find-BrowserTabForUrl -ParameterFilter { -not $Exact -and $Url -like '*/Bbc' -and $SkipIndex -contains 0 }
		}
	}
}
