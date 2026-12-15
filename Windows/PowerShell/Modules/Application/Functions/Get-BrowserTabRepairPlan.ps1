function Get-BrowserTabRepairPlan {
	<#
	.SYNOPSIS
		Works out which window holds a browser group and what it lacks, from tab lists alone.

	.DESCRIPTION
		Decides, without touching any window, how a browser group's URLs map onto the tabs of the
		browser's windows. Repair-BrowserGroupTab reads the tabs (Get-BrowserTab), asks this
		function for the plan, and carries it out.

		Each window's tabs are matched to the group's URLs (Find-BrowserTabForUrl `-All` lists
		every tab a URL matches) so that as many URLs as possible get a tab of their own, each URL
		preferring the tab nearest its own position (Get-BrowserTabAssignment). One URL taking a
		tab another URL needed, while a tab of its own was free, cannot leave that URL missing.
		Only a window whose first tab is one of the group's tabs can be the group's window:
		a window led by any other tab belongs to something else and is never rearranged for this
		group. The group's window is the one holding the most of the group's URLs; on a tie, the
		window whose first tab holds the group's first URL wins, then the window listed first (the
		caller lists windows in z-order, most recently active first). Tabs of the group in other
		windows are left alone.

		A URL with no tab is `Missing`, to be opened, unless it may be one of the window's
		unrecognized tabs: when a URL of the same host (another account of the same mail service)
		matched in that window and the window holds an unrecognized
		tab not yet counted for another such URL, the URL is `Unconfirmed` instead. A page whose
		title moved away from its URL's keywords (an opened message instead of the inbox) is
		then never opened a second time; a tab that was closed still is. A repository or owner
		URL (a host of `BrowserGroupMatching.TabAware.RepositoryHosts`) is exempt: its title is
		exact, so an unrecognized tab of its host is another repository. A URL with no tab is also
		`Unconfirmed` while the window holds another page of its site that no URL took
		(Find-BrowserTabForUrl -SiteOnly), each such page counted for one URL only: it may be the
		URL's own page under a title that does not show its path. Such a page also leads a window
		for the group; a window holding no URL of the group qualifies only when every URL has one of
		its own there.

		The result's `Status` is `NotOpen` when no qualifying window holds any URL of the group, `Complete`
		when nothing is missing and every URL with a tab has it at its own position (the group's
		first tabs, in config order), and `NeedsRepair` otherwise. `Assignment` holds, per URL in
		config order, the index of its tab in the group's window (-1 when it has none); `Missing`
		and `Unconfirmed` hold the indexes of the URLs described above.

	.PARAMETER Windows
		Candidate windows, in z-order: objects with `Handle` and `Tabs` (Get-BrowserTab output).

	.PARAMETER Specs
		The group's URLs in config order: objects with `Url`, built by Open-Browser.

	.PARAMETER Browser
		Browser name, passed through to Find-BrowserTabForUrl.

	.OUTPUTS
		PSCustomObject: Status, WindowHandle, Assignment (int[]), Missing (int[]), Unconfirmed (int[]).

	.EXAMPLE
		Get-BrowserTabRepairPlan -Windows $windows -Specs $specs -Browser Firefox
		Returns the plan for the group described by $specs.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[AllowEmptyCollection()]
		[object[]]$Windows,

		[Parameter(Mandatory)]
		[object[]]$Specs,

		[Parameter()]
		[string]$Browser = 'Firefox'
	)

	$best = $null
	foreach ($window in $Windows) {
		$tabNames = [string[]]@(@($window.Tabs) | ForEach-Object { [string]$_.Name })

		# A tab an exact rule (repository, owner page, site name) gives to a URL is that URL's: a
		# generic keyword of another URL ("news", "world") never takes it. A URL with no exact
		# match falls back to the keyword matching over the tabs no exact match claimed.
		$exactTabs = @(for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
				# Assigned first: -All returns one int[], which piping then enumerates.
				$exactMatches = Find-BrowserTabForUrl -TabName $tabNames -Url ([string]$Specs[$specIndex].Url) -Browser $Browser -All -Exact
				, [int[]]@($exactMatches)
			})
		$claimedTabs = [int[]]@($exactTabs | ForEach-Object { $_ } | Select-Object -Unique)

		# Every tab each URL matches, nearest to the URL's own position first.
		$candidates = @(for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
				$matchingTabs = $exactTabs[$specIndex]
				if ($matchingTabs.Count -eq 0) {
					$matchingTabs = Find-BrowserTabForUrl -TabName $tabNames -Url ([string]$Specs[$specIndex].Url) -Browser $Browser -All -SkipIndex $claimedTabs
				}
				$position = $specIndex
				, [int[]]@($matchingTabs | Sort-Object { [Math]::Abs([int]$_ - $position) }, { [int]$_ })
			})

		$assignment = Get-BrowserTabAssignment -Candidates $candidates -TabCount $tabNames.Count
		$matchedCount = @($assignment | Where-Object { $_ -ge 0 }).Count

		# Other pages of a URL's site (its name or host in the title, no word of its path): any of
		# them may be the URL's page under another title, so such a URL is unconfirmed, not missing.
		# Only a URL left without a tab needs them; a whole group asks for none.
		$siteOnlyTabs = @(for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
				$siteMatches = if ($assignment[$specIndex] -lt 0) {
					Find-BrowserTabForUrl -TabName $tabNames -Url ([string]$Specs[$specIndex].Url) -Browser $Browser -All -SiteOnly
				}
				, [int[]]@($siteMatches)
			})
		# With no URL matched, other pages of a site make the window the group's only when every URL
		# has one of its own there (each page counted for one URL): nothing is then opened into it.
		# A window holding one such page among unrelated tabs (a video beside a group of a video
		# site's subscriptions, or one question beside a group of two) is not the group's window.
		$usedSiteOnlyTabs = [System.Collections.Generic.HashSet[int]]::new()
		$everyUrlHasSiteOnlyTab = $true
		foreach ($tabsOfUrl in $siteOnlyTabs) {
			$freeTab = @(@($tabsOfUrl) | Where-Object { -not $usedSiteOnlyTabs.Contains([int]$_) }) | Select-Object -First 1
			if ($null -eq $freeTab) {
				$everyUrlHasSiteOnlyTab = $false
				break
			}
			[void]$usedSiteOnlyTabs.Add([int]$freeTab)
		}

		# A window whose first tab is not one of the group's belongs to something else (another
		# group, or tabs opened by hand); moving the group's tabs to its front would take the
		# window away from whatever it shows now. Only windows led by a group tab qualify, also
		# when that tab is a duplicate the assignment gave to no URL.
		$ledByGroupTab = @(@($candidates) + @($siteOnlyTabs) | Where-Object { @($_) -contains 0 }).Count -gt 0
		if (($matchedCount -eq 0 -and -not $everyUrlHasSiteOnlyTab) -or -not $ledByGroupTab) {
			continue
		}

		$firstTabIsFirstUrl = ($assignment[0] -eq 0)
		$isBetter = (-not $best) -or
			($matchedCount -gt $best.MatchedCount) -or
			($matchedCount -eq $best.MatchedCount -and $firstTabIsFirstUrl -and -not $best.FirstTabIsFirstUrl)
		if ($isBetter) {
			$best = [PSCustomObject]@{
				Handle             = $window.Handle
				Assignment         = $assignment
				MatchedCount       = $matchedCount
				FirstTabIsFirstUrl = $firstTabIsFirstUrl
				TabCount           = $tabNames.Count
				SiteOnlyTabs       = $siteOnlyTabs
			}
		}
	}

	if (-not $best) {
		return [PSCustomObject]@{
			Status       = 'NotOpen'
			WindowHandle = $null
			Assignment   = @()
			Missing      = @()
			Unconfirmed  = @()
		}
	}

	# A URL is missing only when it cannot be one of the window's unrecognized tabs. Two URLs of
	# one site (two accounts of a mail service) share their keywords, and a page whose title moved
	# away from them (an opened message instead of the inbox) matches neither: while another URL
	# of the same site matched in this window and an unrecognized tab is left, that tab may be
	# this URL, so it is reported as unconfirmed instead of opened again on every run.
	$matchedHosts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
		$uri = $null
		if ($best.Assignment[$specIndex] -ge 0 -and [System.Uri]::TryCreate([string]$Specs[$specIndex].Url, [System.UriKind]::Absolute, [ref]$uri)) {
			[void]$matchedHosts.Add(($uri.Host -replace '^www\.', ''))
		}
	}
	# A repository or owner URL is matched by its exact `owner/repo` (or owner) title, so an
	# unrecognized tab of its host is another repository, never this one: the rule above skips it.
	$repositoryHosts = Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware.RepositoryHosts' -Default @{}
	$unrecognizedTabs = $best.TabCount - $best.MatchedCount
	$missing = [System.Collections.Generic.List[int]]::new()
	$unconfirmed = [System.Collections.Generic.List[int]]::new()
	$assignedTabs = [System.Collections.Generic.HashSet[int]]::new()
	foreach ($tabIndex in $best.Assignment) { if ($tabIndex -ge 0) { [void]$assignedTabs.Add([int]$tabIndex) } }
	$countedSiteOnlyTabs = [System.Collections.Generic.HashSet[int]]::new()
	for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
		if ($best.Assignment[$specIndex] -ge 0) { continue }
		# Another page of the URL's site that no URL took: it may be this URL's page.
		$freeSiteOnlyTab = @($best.SiteOnlyTabs[$specIndex] | Where-Object { -not $assignedTabs.Contains($_) -and -not $countedSiteOnlyTabs.Contains($_) }) | Select-Object -First 1
		if ($null -ne $freeSiteOnlyTab) {
			[void]$countedSiteOnlyTabs.Add([int]$freeSiteOnlyTab)
			$unconfirmed.Add($specIndex)
			continue
		}
		$uri = $null
		$sameSiteMatched = [System.Uri]::TryCreate([string]$Specs[$specIndex].Url, [System.UriKind]::Absolute, [ref]$uri) -and $matchedHosts.Contains(($uri.Host -replace '^www\.', ''))
		if ($sameSiteMatched -and $repositoryHosts) {
			$hostName = $uri.Host.ToLowerInvariant() -replace '^www\.', ''
			$firstSegment = @($uri.AbsolutePath.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries)) | Select-Object -First 1
			if ($repositoryHosts.ContainsKey($hostName) -and $firstSegment -and @($repositoryHosts[$hostName].ReservedOwners) -notcontains $firstSegment) {
				$sameSiteMatched = $false
			}
		}
		if ($sameSiteMatched -and $unrecognizedTabs -gt $unconfirmed.Count) {
			$unconfirmed.Add($specIndex)
		}
		else {
			$missing.Add($specIndex)
		}
	}

	# In order when every URL with a known tab sits at its own position.
	$inOrder = $true
	for ($specIndex = 0; $specIndex -lt $Specs.Count; $specIndex++) {
		if ($best.Assignment[$specIndex] -ge 0 -and $best.Assignment[$specIndex] -ne $specIndex) {
			$inOrder = $false
			break
		}
	}

	return [PSCustomObject]@{
		Status       = if ($missing.Count -eq 0 -and $inOrder) { 'Complete' } else { 'NeedsRepair' }
		WindowHandle = $best.Handle
		Assignment   = $best.Assignment
		Missing      = [int[]]$missing.ToArray()
		Unconfirmed  = [int[]]$unconfirmed.ToArray()
	}
}
