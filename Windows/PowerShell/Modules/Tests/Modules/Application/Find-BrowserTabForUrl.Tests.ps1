#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Test-WindowTitleMatch.ps1"
	. "$ModuleRoot\Application\Functions\Test-BrowserGroupAlreadyOpen.ps1"
	. "$ModuleRoot\Application\Functions\Find-BrowserTabForUrl.ps1"
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Find-BrowserTabForUrl" {
	BeforeEach {
		$global:Configuration = @{
			BrowserGroupMatching = @{
				TabAware = @{
					RepositoryHosts = @{
						'github.com' = @{ ReservedOwners = @('orgs', 'settings') }
					}
				}
			}
		}
		Mock Test-BrowserGroupAlreadyOpen { 0 }
	}

	Context "Repository URLs" {
		It "finds the tab whose title holds owner/repo" {
			$tabs = @('MyOrg/OtherRepo: Another repository', 'MyOrg/MyRepo: A sample repository')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyOrg/MyRepo' | Should -Be 1
		}

		It "never takes another repository of the same owner for this one" {
			# The owner alone used to count as a keyword: a tab of a sibling repository read as open.
			$tabs = @('MyOrg/OtherRepo: Windows, but nicer', 'MyOrg/ThirdRepo: Something else')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyOrg/MyRepo' | Should -Be -1
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		}

		It "never takes a page that only mentions the owner word for the repository" {
			$tabs = @('myorg (Channel) - myorg - Chat')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/my-org/MyOrg.Service' | Should -Be -1
		}

		It "matches a sub-page of the repository and a spaced slash" {
			Find-BrowserTabForUrl -TabName @('Issues - MyOrg/MyRepo') -Url 'https://github.com/MyOrg/MyRepo/issues' | Should -Be 0
			Find-BrowserTabForUrl -TabName @('MyOrg / MyRepo - Pull requests') -Url 'https://github.com/MyOrg/MyRepo' | Should -Be 0
		}

		It "does not take a longer repository name that starts with this one" {
			$tabs = @('MyOrg/MyRepo.Api: The API', 'MyOrg/MyRepo: The app')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyOrg/MyRepo' | Should -Be 1
		}

		It "does not take a longer owner name that ends with this one" {
			Find-BrowserTabForUrl -TabName @('GitHub - notMyOrg/MyRepo: Another', 'GitHub - MyOrg/MyRepo: The repository') -Url 'https://github.com/MyOrg/MyRepo' | Should -Be 1
		}

		It "matches a repository URL ending in .git, in another case" {
			Find-BrowserTabForUrl -TabName @('GitHub - MyOrg/MyRepo: The repository') -Url 'https://github.com/myorg/myrepo.git' | Should -Be 0
		}

		It "matches owner/repo at the end of a sentence" {
			Find-BrowserTabForUrl -TabName @('Fix the build in MyOrg/MyRepo.') -Url 'https://github.com/MyOrg/MyRepo' | Should -Be 0
		}

		It "never takes a repository tab for a site page of a repository host by the host's name" {
			Mock Test-BrowserGroupAlreadyOpen { 0 }

			Find-BrowserTabForUrl -TabName @('GitHub - MyOrg/MyRepo: The repository') -Url 'https://github.com/notifications' -Exact | Should -Be -1
			Find-BrowserTabForUrl -TabName @('GitHub - MyOrg/MyRepo: The repository') -Url 'https://github.com/' | Should -Be -1
		}

		It "skips tabs other URLs of the group already took" {
			$tabs = @('MyOrg/MyRepo: first', 'MyOrg/MyRepo: duplicate')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyOrg/MyRepo' -SkipIndex 0 | Should -Be 1
		}

		It "matches an owner URL only to the owner's own page, never to one of its repositories" {
			# The owner word used to take a repository tab for the profile page, so the group read
			# as open while the layout, which wants the profile title, found no such window.
			$tabs = @('MyUser/MyRepo: Windows, but nicer', 'MyUser / OtherRepo', 'MyUser (My Name)')

			Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyUser' | Should -Be 2
			Find-BrowserTabForUrl -TabName $tabs[0..1] -Url 'https://github.com/MyUser' | Should -Be -1
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		}

		It "matches an organization page by its display name" {
			Find-BrowserTabForUrl -TabName @("My Org $([char]0xB7) GitHub") -Url 'https://github.com/my-org' | Should -Be 0
		}

		It "does not take a page that only starts with part of the owner name" {
			Find-BrowserTabForUrl -TabName @('my (Channel) - my-org - Chat') -Url 'https://github.com/my-org' | Should -Be -1
		}

		It "never takes a title head holding a slash for the owner page" {
			Find-BrowserTabForUrl -TabName @('My/Org: notes') -Url 'https://github.com/MyOrg' | Should -Be -1
		}

		It "ships GitHub's own one-segment pages as reserved first segments" {
			$base = Import-PowerShellDataFile -Path (Join-Path (Get-RepositoryPath).PowerShell 'Configuration.psd1')
			$reserved = $base.BrowserGroupMatching.TabAware.RepositoryHosts['github.com'].ReservedOwners

			foreach ($page in 'notifications', 'pulls', 'issues', 'new', 'settings') {
				$reserved | Should -Contain $page
			}
		}

		It "leaves a reserved first segment to the keyword matching" {
			Mock Test-BrowserGroupAlreadyOpen { 1 }

			Find-BrowserTabForUrl -TabName @('MyOrg settings') -Url 'https://github.com/settings/profile' | Should -Be 0
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 2 -Exactly
		}
	}

	Context "Site name written with a space" {
		It "finds a tab whose title writes the site's name apart" {
			Mock Test-BrowserGroupAlreadyOpen { 0 }

			Find-BrowserTabForUrl -TabName @('Inbox', 'Breaking News, Latest Headlines | Example News') -Url 'https://www.examplenews.com/' | Should -Be 1
		}

		It "never finds a site name shorter than four characters inside another word" {
			Mock Test-BrowserGroupAlreadyOpen { 0 }

			Find-BrowserTabForUrl -TabName @('Fabcon schedule', 'Unprocessed photos - Album') -Url 'https://abc.com/' | Should -Be -1
			Find-BrowserTabForUrl -TabName @('Unprocessed photos - Album') -Url 'https://www.npr.org/' | Should -Be -1
		}

		It "finds a site name shorter than four characters as a whole word, with -Exact" {
			Find-BrowserTabForUrl -TabName @('Ground News - Compare news coverage', 'Home - BBC News') -Url 'https://www.bbc.com/news' -Exact | Should -Be 1
		}

		It "never takes a short site name from the first segment of a title" {
			Find-BrowserTabForUrl -TabName @('how to go home - Example Search', 'Go') -Url 'https://go.dev/' -Exact | Should -Be -1
			Find-BrowserTabForUrl -TabName @('how to go home - Example Search', 'Standard library - Go Packages') -Url 'https://go.dev/' -Exact | Should -Be 1
		}

		It "takes a short site name only from the start of the last segment" {
			Find-BrowserTabForUrl -TabName @('Example - MyOrg/go: The Go language', 'News - Go ahead for aid - Example Paper') -Url 'https://go.dev/' -Exact | Should -Be -1
		}

		It "leaves a title whose last segment does not start with the short site name to the keyword matching" {
			# Accepted limit: go.dev's own pages end in "The Go Programming Language".
			Find-BrowserTabForUrl -TabName @('Effective Go - The Go Programming Language') -Url 'https://go.dev/' -Exact | Should -Be -1
		}

		It "finds a short site name before Edge's memory note" {
			Find-BrowserTabForUrl -TabName @('Home - BBC News - Memory usage - 120 MB') -Url 'https://www.bbc.com/news' -Exact | Should -Be 0
		}
	}

	Context "Exact rules only" {
		It "skips the keyword matching with -Exact" {
			Mock Test-BrowserGroupAlreadyOpen { 1 }

			Find-BrowserTabForUrl -TabName @('Example World Report') -Url 'https://www.xyz.org/world' -Exact | Should -Be -1
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		}

		It "still finds a tab by the site's name with -Exact" {
			Find-BrowserTabForUrl -TabName @('Inbox', 'Top Stories | Example News') -Url 'https://www.examplenews.com/' -Exact | Should -Be 1
		}

		It "still finds a repository tab with -Exact" {
			Find-BrowserTabForUrl -TabName @('Inbox', 'MyOrg/MyRepo: A sample repository') -Url 'https://github.com/MyOrg/MyRepo' -Exact | Should -Be 1
		}
	}

	Context "Every match" {
		It "returns every matching tab with -All, as one array" {
			$tabs = @('MyOrg/MyRepo: first', 'Inbox', 'MyOrg/MyRepo: second')

			$found = Find-BrowserTabForUrl -TabName $tabs -Url 'https://github.com/MyOrg/MyRepo' -All

			, $found | Should -BeOfType [int[]]
			$found | Should -Be @(0, 2)
		}

		It "returns an empty array with -All when nothing matches" {
			$found = Find-BrowserTabForUrl -TabName @('Inbox') -Url 'https://github.com/MyOrg/MyRepo' -All

			$found.Count | Should -Be 0
		}

		It "returns every keyword match with -All" {
			Mock Test-BrowserGroupAlreadyOpen { @($CachedBrowserWindows | Where-Object { $_.Title -like '*Example*' }).Count }

			$found = Find-BrowserTabForUrl -TabName @('Example Domain', 'Inbox', 'Example Domain') -Url 'https://example.com/' -All

			$found | Should -Be @(0, 2)
		}
	}

	Context "Keyword matching" {
		It "rules a window out with one call over all its tab names" {
			Find-BrowserTabForUrl -TabName @('One', 'Two', 'Three') -Url 'https://example.com/' | Should -Be -1

			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly -ParameterFilter { @($CachedBrowserWindows).Count -eq 3 -and $ReturnCount }
		}

		It "returns the first tab the keyword matching accepts" {
			Mock Test-BrowserGroupAlreadyOpen {
				@($CachedBrowserWindows | Where-Object { $_.Title -like '*Example*' }).Count
			}

			Find-BrowserTabForUrl -TabName @('Inbox', 'Example Domain', 'Example Domain') -Url 'https://example.com/' | Should -Be 1
		}

		It "returns -1 for a window without tabs" {
			Find-BrowserTabForUrl -TabName @() -Url 'https://example.com/' | Should -Be -1
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		}
	}
}
