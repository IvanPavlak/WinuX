function Find-BrowserTabForUrl {
	<#
	.SYNOPSIS
		Finds the browser tab, by the title it shows, that holds a configured URL.

	.DESCRIPTION
		Used by the tab-aware browser group check (Get-BrowserTabRepairPlan) to find which tab of
		a window holds which URL of a group. A tab exposes its page title, never its URL, so the
		match is made on the title, in two ways, first that applies wins:

		1. A repository URL (`owner/repo[/...]`) on a host listed in
		   `BrowserGroupMatching.TabAware.RepositoryHosts`, whose first path segment is not one of
		   that host's `ReservedOwners`: the tab name must contain `owner/repo` (spaces around the
		   slash allowed, case ignored, no longer name continuing either side). The owner alone or
		   the host's own name never counts, so a tab of another repository of the same owner, or
		   any page mentioning the owner, is never taken for this one.
		   An owner URL (`owner` alone) on such a host matches only the owner's own page: the tab
		   name, up to its first ` - `, ` | `, ` · `, `(` or `: `, must be the owner, compared
		   without case, spaces or punctuation ("MyOrg (My Name)", "My Org"), and holds no `/`.
		   An owner page whose display name differs from the login is not recognized.
		2. Otherwise the keyword matching of Test-BrowserGroupAlreadyOpen, applied to each tab name
		   on its own. One call over all the names first rules out a window that holds no match.
		   A tab name that holds the site's name also matches, compared without spaces,
		   punctuation or case: the host without `www.` and its last label ("apnews" for
		   apnews.com finds "... | AP News"), when that name has at least four characters. A
		   shorter name (two or three characters) counts only as the first word of the tab
		   name's last segment, after its last ` - `, ` | `, ` · ` or dash separator, where a
		   site puts its name ("Home - BBC News" for bbc.com), once Edge's memory note is taken
		   off: never inside another word, and never in the page's own words or a search query
		   before it. A title that leads with the site's name ("BBC News - Home") is left to the
		   keyword matching. A URL on a repository host that neither rule above covers (a
		   reserved first segment, the bare host) never matches by the host's own name, which
		   every page of that host carries. A URL with words in its path or fragment (as the
		   keyword matching extracts them) names one page of its site: a tab these two rules
		   find counts only when its name shows one of those words.
		3. Before either, a URL that starts with a prefix listed in
		   `BrowserGroupMatching.TabAware.TitleHints` matches only a tab whose name holds that
		   prefix's text as a whole word (the longest prefix wins). Two pages of one site that
		   differ only in a number the title never shows, such as two mail accounts
		   (`/mail/u/0/`, `/mail/u/1/`), are told apart by the account address their titles show.

	.PARAMETER TabName
		The tab names of one window, in tab strip order (Get-BrowserTab `Name`).

	.PARAMETER Url
		The configured URL.

	.PARAMETER SkipIndex
		Indexes of tabs already taken by other URLs of the group; never returned.

	.PARAMETER Browser
		Browser name, passed through to Test-BrowserGroupAlreadyOpen. Default Firefox.

	.PARAMETER All
		Return every matching tab's index instead of the first.

	.PARAMETER Exact
		Only the exact rules: the repository and owner rules, and the site's name. The keyword
		matching is skipped, so a generic word ("news", "world") never counts.

	.PARAMETER SiteOnly
		Return instead the tabs that match the URL's site (its name, or the keyword matching on
		its host) but show no word of the URL's path: other pages of the same site, any of which
		may be this URL's page under another title. Get-BrowserTabRepairPlan reports a URL with
		such a tab as unconfirmed instead of missing. A URL without path words has none.

	.OUTPUTS
		Int. The zero-based index of the first matching tab, or -1. With `-All`, int[] of every
		matching index (empty when none).

	.EXAMPLE
		Find-BrowserTabForUrl -TabName "MyOrg/MyRepo: A sample repository", "Inbox" -Url "https://github.com/MyOrg/MyRepo"
		Returns 0.
	#>
	[CmdletBinding()]
	[OutputType([int])]
	param(
		[Parameter(Mandatory)]
		[AllowEmptyCollection()]
		[AllowEmptyString()]
		[string[]]$TabName,

		[Parameter(Mandatory)]
		[string]$Url,

		[Parameter()]
		[int[]]$SkipIndex = @(),

		[Parameter()]
		[string]$Browser = 'Firefox',

		[Parameter()]
		[switch]$All,

		[Parameter()]
		[switch]$Exact,

		[Parameter()]
		[switch]$SiteOnly
	)

	$found = [System.Collections.Generic.List[int]]::new()
	$candidateIndexes = @(for ($index = 0; $index -lt $TabName.Count; $index++) {
			if ($SkipIndex -notcontains $index -and -not [string]::IsNullOrWhiteSpace($TabName[$index])) { $index }
		})
	if ($candidateIndexes.Count -eq 0) {
		if ($All) { return , [int[]]@() }
		return -1
	}

	# The rule that decides a single tab name; $null leaves the name to the keyword matching.
	$nameMatches = $null
	$isRepositoryHost = $false
	$uri = $null
	if ([System.Uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$uri)) {
		$repositoryHosts = Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware.RepositoryHosts' -Default @{}
		$hostName = $uri.Host.ToLowerInvariant() -replace '^www\.', ''
		if ($repositoryHosts -and $repositoryHosts.ContainsKey($hostName)) {
			$isRepositoryHost = $true
			$reservedOwners = @($repositoryHosts[$hostName].ReservedOwners)
			$segments = @($uri.AbsolutePath.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries))
			if ($segments.Count -eq 1 -and $reservedOwners -notcontains $segments[0]) {
				# An owner's own page: its title leads with the owner, as the login ("MyOrg (My
				# Name)") or as the display name ("My Org"), and never with "owner/repo".
				$ownerKey = ([System.Uri]::UnescapeDataString($segments[0]) -replace '[^\p{L}\p{N}]', '').ToLowerInvariant()
				$nameMatches = {
					param($name)
					$head = ($name -split '\s+[-|\u00B7]\s+|\s*\(|:\s', 2)[0].Trim()
					$head -notmatch '/' -and ($head -replace '[^\p{L}\p{N}]', '').ToLowerInvariant() -eq $ownerKey
				}
			}
			elseif ($segments.Count -ge 2 -and $reservedOwners -notcontains $segments[0]) {
				$owner = [System.Uri]::UnescapeDataString($segments[0])
				$repository = [System.Uri]::UnescapeDataString($segments[1]) -replace '\.git$', ''
				$pattern = "(?i)(?<![\w.-])$([regex]::Escape($owner))\s*/\s*$([regex]::Escape($repository))(?![\w-]|\.[\w-])"
				$nameMatches = { param($name) $name -match $pattern }
			}
		}
	}

	# A title hint (BrowserGroupMatching.TabAware.TitleHints): the URL's tab is the one whose title
	# holds the text configured for the longest URL prefix that starts the URL, such as an account
	# address that tells two mail accounts of one site apart. Nothing else counts for such a URL.
	if (-not $nameMatches) {
		$titleHints = Get-ConfigSetting -Path 'BrowserGroupMatching.TabAware.TitleHints' -Default @{}
		$hintPrefix = @($titleHints.Keys | Where-Object { $_ -and $Url.StartsWith([string]$_, [System.StringComparison]::OrdinalIgnoreCase) } |
				Sort-Object { ([string]$_).Length } -Descending) | Select-Object -First 1
		if ($hintPrefix -and -not [string]::IsNullOrWhiteSpace([string]$titleHints[$hintPrefix])) {
			$hintPattern = "(?i)(?<![\w.@-])$([regex]::Escape(([string]$titleHints[$hintPrefix]).Trim()))(?![\w@-]|\.\w)"
			$nameMatches = { param($name) $name -match $hintPattern }
		}
	}

	# A repository or owner URL, or one with a title hint, is matched by its own name, never by
	# its site's.
	if ($SiteOnly -and $nameMatches) {
		if ($All) { return , [int[]]@() }
		return -1
	}

	if ($nameMatches) {
		foreach ($index in $candidateIndexes) {
			if (& $nameMatches $TabName[$index]) {
				$found.Add($index)
				if (-not $All) { break }
			}
		}
	}
	else {
		# The site's name, as a title writes it with a space or punctuation inside ("AP News" for
		# apnews.com): the host without www. and its last label, compared without spaces,
		# punctuation or case. A name shorter than four characters would turn up inside
		# unrelated words, and is often a common word (go.dev, dev.to), so it counts only as the
		# first word of the title's last segment, where a site puts its name ("Home - BBC News");
		# the page's own words or a search query before it never count. A repository host's own
		# name ("GitHub") is in every one of its titles, so its site pages (a reserved first
		# segment, the bare host) are left to the keyword matching.
		$siteKey = $null
		$siteWord = $null
		$siteUri = $null
		if (-not $isRepositoryHost -and [System.Uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$siteUri)) {
			$hostLabels = @(($siteUri.Host.ToLowerInvariant() -replace '^www\.', '').Split('.'))
			if ($hostLabels.Count -ge 2) {
				$siteKey = ($hostLabels[0..($hostLabels.Count - 2)] -join '') -replace '[^\p{L}\p{N}]', ''
				if ($siteKey.Length -lt 4) {
					if ($siteKey.Length -ge 2) { $siteWord = "(?i)^$([regex]::Escape($siteKey))(?![\p{L}\p{N}])" }
					$siteKey = $null
				}
			}
		}

		# The words of the URL's path and fragment, as the keyword matching extracts them. A URL
		# that has any names one page of its site, so a tab matched only by the site (its name or
		# its host keyword) is another page of that site unless its title shows one of them.
		$pathWordPatterns = @()
		if ($siteUri -or [System.Uri]::TryCreate($Url, [System.UriKind]::Absolute, [ref]$siteUri)) {
			$extraction = Get-ConfigSetting -Path 'BrowserGroupMatching.KeywordExtraction' -Default @{}
			$minimumLength = if ($extraction.MinimumKeywordLength) { [int]$extraction.MinimumKeywordLength } else { 4 }
			$genericWords = @($extraction.GenericWords)
			$ignoredSegments = @($extraction.IgnoredPathSegments)
			$parts = @($siteUri.AbsolutePath.Trim('/').Split('/') | Where-Object { $_ -and $ignoredSegments -notcontains $_.ToLowerInvariant() } | ForEach-Object { ([System.Uri]::UnescapeDataString($_) -split ':')[-1] })
			$parts += @($siteUri.Fragment.TrimStart('#').Split('/') | Where-Object { $_ })
			$pathWords = @(foreach ($part in $parts) {
					@($part -split '[_\-]') + @($part) | Where-Object { $_.Length -ge $minimumLength -and $genericWords -notcontains $_.ToLowerInvariant() }
				}) | Select-Object -Unique
			$pathWordPatterns = @($pathWords | ForEach-Object { "(?i)(?<![\p{L}\p{N}])$([regex]::Escape($_) -replace '[-_]', '[\s\-_]')(?![\p{L}\p{N}])" })
		}

		# Without path words there is no other page of the site to tell apart.
		if ($SiteOnly -and $pathWordPatterns.Count -eq 0) {
			if ($All) { return , [int[]]@() }
			return -1
		}

		$matchParams = @{
			Urls             = @($Url)
			Browser          = $Browser
			GroupDisplayName = $Url
			ReturnCount      = $true
		}

		# One call over every candidate name rules out a window that holds no keyword match.
		$allNames = @($candidateIndexes | ForEach-Object { [PSCustomObject]@{ Title = $TabName[$_]; Handle = [IntPtr]::Zero } })
		$anyKeywordMatch = (-not $Exact) -and [int](Test-BrowserGroupAlreadyOpen @matchParams -CachedBrowserWindows $allNames) -gt 0
		foreach ($index in $candidateIndexes) {
			$isMatch = ($siteKey -and ($TabName[$index] -replace '[^\p{L}\p{N}]', '').ToLowerInvariant().Contains($siteKey))
			if (-not $isMatch -and $siteWord) {
				# The site's own segment: the last one, once Edge's memory note is taken off; a
				# title with a single segment has none.
				$segments = @(($TabName[$index] -replace '\s+-\s+Memory usage\s+-\s+[\d.,]+\s*[KMG]B\s*$', '') -split '\s+[-|\u00B7\u2013\u2014]\s+')
				$isMatch = $segments.Count -ge 2 -and $segments[-1] -match $siteWord
			}
			if (-not $isMatch -and $anyKeywordMatch -and -not $Exact) {
				$oneName = @([PSCustomObject]@{ Title = $TabName[$index]; Handle = [IntPtr]::Zero })
				$isMatch = [int](Test-BrowserGroupAlreadyOpen @matchParams -CachedBrowserWindows $oneName) -gt 0
			}
			if ($isMatch -and $pathWordPatterns.Count -gt 0) {
				$candidateName = $TabName[$index]
				$showsPathWord = @($pathWordPatterns | Where-Object { $candidateName -match $_ }).Count -gt 0
				$isMatch = if ($SiteOnly) { -not $showsPathWord } else { $showsPathWord }
			}
			elseif ($SiteOnly) {
				$isMatch = $false
			}
			if ($isMatch) {
				$found.Add($index)
				if (-not $All) { break }
			}
		}
	}

	if ($All) { return , [int[]]$found.ToArray() }
	if ($found.Count -gt 0) { return $found[0] }
	return -1
}
