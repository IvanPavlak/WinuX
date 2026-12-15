#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$ModuleRoot = (Get-RepositoryPath).Modules
	$AppFunctionsPath = Join-Path $ModuleRoot "Application\Functions"

	# The unconfigured-section guards warn through Confirm-ConfigValue (Helper);
	# dot-source it (and its Test-ConfigValue dependency) so the Write-LogWarning
	# mocks in these tests apply to the guard's warning.
	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Confirm-ConfigValue.ps1"

	# Instance counting and the cold-start gate lean on these two.
	. "$ModuleRoot\System\Functions\Get-BrowserTitlePattern.ps1"
	. "$AppFunctionsPath\Wait-BrowserWindowReady.ps1"

	. "$AppFunctionsPath\Open-Browser.ps1"
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Open-Browser" {
	BeforeEach {
		$global:Configuration = @{
			Universal     = @{
				DefaultBrowser = 'Chrome'
				Browsers       = @{
					Chrome = @{
						Exe          = 'C:\\Tools\\chrome.exe'
						PrivateArg   = '--incognito'
						NewWindowArg = '--new-window'
					}
				}
			}
			BrowserGroups = @(
				@{
					Work = @(
						'https://github.com'
					)
				}
			)
		}

		Mock Write-Host { }
		Mock Resolve-Selection {
			@(
				[PSCustomObject]@{
					PathNames = @('Work')
					IsParent  = $false
				}
			)
		}
		Mock Get-WindowHandle { @() }
		Mock Test-BrowserGroupAlreadyOpen { $false }
		Mock Start-Process { }
		Mock Wait-BrowserWindowReady { $true }
	}

	It "resolves configured group and opens URL with browser new-window argument" {
		Open-Browser -Groups Work -Browser Chrome

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter {
			$GroupsConfig.Count -eq 1 -and $InputObject -contains 'Work'
		}
		Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly
		Should -Invoke Start-Process -Times 1 -Exactly
		Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
			$ArgumentList -contains '--new-window' -and $ArgumentList -contains 'https://github.com'
		}
	}

	It "skips launching a group when Test-BrowserGroupAlreadyOpen reports it is already open" {
		Mock Test-BrowserGroupAlreadyOpen { $true }

		Open-Browser -Groups Work -Browser Chrome

		Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly
		Should -Invoke Start-Process -Times 0
	}

	It "opens only missing instances in group Instances mode" {
		Mock Test-BrowserGroupAlreadyOpen { 1 }

		Open-Browser -Groups Work -Browser Chrome -Instances 3

		Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly -ParameterFilter {
			$ReturnCount -eq $true
		}
		Should -Invoke Start-Process -Times 2 -Exactly -ParameterFilter {
			$ArgumentList[0] -eq '--new-window' -and $ArgumentList[1] -eq 'https://github.com'
		}
	}

	It "opens the full group instance count in alongside mode, ignoring already-open windows" {
		# An alongside layout refuses every window that existed before the workspace opened,
		# so counting those toward the target leaves that many zones unfillable.
		Mock Test-BrowserGroupAlreadyOpen { 1 }

		Open-Browser -Groups Work -Browser Chrome -Instances 3 -Alongside

		Should -Invoke Start-Process -Times 3 -Exactly -ParameterFilter {
			$ArgumentList[0] -eq '--new-window' -and $ArgumentList[1] -eq 'https://github.com'
		}
	}

	It "bypasses already-open checks when Override is set" {
		Mock Test-BrowserGroupAlreadyOpen { $true }

		Open-Browser -Groups Work -Browser Chrome -Override

		Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		Should -Invoke Start-Process -Times 1 -Exactly
	}

	Context "When selection resolves to nothing" {
		BeforeEach {
			Mock Resolve-Selection { $null }
		}

		It "opens nothing when the named groups are invalid" {
			Open-Browser -Groups Nope -Browser Chrome

			Should -Invoke Start-Process -Times 0
		}

		It "opens a bare browser on an empty answer at the menu" {
			Open-Browser -Browser Chrome

			Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
				$FilePath -eq 'C:\\Tools\\chrome.exe' -and -not $ArgumentList
			}
		}
	}

	Context "NoMenu Instances mode" {
		It "opens each missing instance with the browser new-window argument" {
			# A bare launch only opens a window on some browsers (Brave routes it
			# into the existing session as a tab), so every instance launch must
			# carry NewWindowArg.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' })
			}

			Open-Browser -NoMenu -Browser Chrome -Instances 3

			Should -Invoke Start-Process -Times 2 -Exactly -ParameterFilter {
				$ArgumentList -contains '--new-window'
			}
		}

		It "waits for the first window before bursting the rest on a cold start" {
			Mock Get-WindowHandle { @() }

			Open-Browser -NoMenu -Browser Chrome -Instances 3

			Should -Invoke Start-Process -Times 3 -Exactly
			Should -Invoke Wait-BrowserWindowReady -Times 1 -Exactly
		}

		It "does not count firefox.exe windows whose title is not a Firefox window" {
			$global:Configuration.Universal.Browsers['Firefox'] = @{
				Exe          = 'C:\\Tools\\firefox.exe'
				PrivateArg   = '-private-window'
				NewWindowArg = '-new-window'
			}

			# A firefox.exe window without the Firefox title suffix (here the
			# Picture-in-Picture player) must not count as an existing Firefox instance.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]11; Title = 'Picture-in-Picture' })
			}

			Open-Browser -NoMenu -Browser Firefox -Instances 2

			Should -Invoke Start-Process -Times 2 -Exactly
		}

		It "opens nothing when the instance target is already met" {
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' },
					[PSCustomObject]@{ Handle = [IntPtr]22; Title = 'Docs - Google Chrome' }
				)
			}
			Mock Write-LogWarning { }

			Open-Browser -NoMenu -Browser Chrome -Instances 2

			Should -Invoke Start-Process -Times 0
		}

		It "opens the full instance count in alongside mode even when the target is already met" {
			# The pre-existing windows belong to whichever workspace is already running - an
			# alongside layout is only allowed to place windows THIS open created, so all N
			# must be launched fresh or the layout is starved by exactly N-existing entries.
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' },
					[PSCustomObject]@{ Handle = [IntPtr]22; Title = 'Docs - Google Chrome' }
				)
			}

			Open-Browser -NoMenu -Browser Chrome -Instances 2 -Alongside

			Should -Invoke Start-Process -Times 2 -Exactly -ParameterFilter {
				$ArgumentList -contains '--new-window'
			}
		}

		It "skips the cold-start gate in alongside mode when the browser is already warm" {
			# Pre-existing windows do not count toward the target, but they still prove the
			# browser is running - no need to wait for the first window before bursting.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' })
			}

			Open-Browser -NoMenu -Browser Chrome -Instances 3 -Alongside

			Should -Invoke Start-Process -Times 3 -Exactly
			Should -Invoke Wait-BrowserWindowReady -Times 0
		}
	}

	Context "ProtectedWindowHandles (preserving alongside workspaces on a plain open)" {
		# A preserved alongside workspace's browser window is refused by the plain open's layout
		# pass, so counting it toward any already-open target starves the layout by exactly one
		# window per preserved window. Counts only: the cold-start/warm gates keep seeing the
		# window, because it genuinely proves the browser is warm.
		BeforeAll {
			function New-ProtectedHandleSet {
				param([int[]]$Handle)
				$set = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
				foreach ($item in $Handle) { [void]$set.Add([IntPtr]$item) }
				$set
			}
		}

		It "does not count protected windows toward the NoMenu instance target" {
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' },
					[PSCustomObject]@{ Handle = [IntPtr]60; Title = 'YouTube - Google Chrome' }
				)
			}

			Open-Browser -NoMenu -Browser Chrome -Instances 2 -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			# One countable window exists (11), so exactly one more is launched.
			Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
				$ArgumentList -contains '--new-window'
			}
		}

		It "hands the group check a cache with the protected windows removed" {
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]11; Title = 'New Tab - Google Chrome' },
					[PSCustomObject]@{ Handle = [IntPtr]60; Title = 'GitHub - Google Chrome' }
				)
			}

			Open-Browser -Groups Work -Browser Chrome -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			# The preserved window showing this group's URLs must not read as "already open".
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly -ParameterFilter {
				@($CachedBrowserWindows).Count -eq 1 -and
				-not (@($CachedBrowserWindows) | Where-Object { $_.Handle -eq [IntPtr]60 })
			}
		}

		It "treats an entirely protected window set as no windows instead of re-enumerating" {
			# Test-BrowserGroupAlreadyOpen re-enumerates when handed nothing, which would count
			# the very windows the filter removed - the empty cache is the answer.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]60; Title = 'GitHub - Google Chrome' })
			}
			Mock Test-BrowserGroupAlreadyOpen { $true }

			Open-Browser -Groups Work -Browser Chrome -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
			Should -Invoke Start-Process -Times 1 -Exactly
		}

		It "keeps the cold-start gate on the unfiltered enumeration" {
			# A protected window still proves the browser process is warm and accepting
			# new-window hand-offs - waiting for a "first window" that already exists would
			# stall every burst.
			Mock Get-WindowHandle {
				@([PSCustomObject]@{ Handle = [IntPtr]60; Title = 'New Tab - Google Chrome' })
			}

			Open-Browser -NoMenu -Browser Chrome -Instances 3 -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Start-Process -Times 3 -Exactly
			Should -Invoke Wait-BrowserWindowReady -Times 0
		}
	}

	It "warns and launches nothing when no browser is given and DefaultBrowser is blank (empty base)" {
		$global:Configuration.Universal.DefaultBrowser = ''
		Mock Write-LogWarning { }

		Open-Browser -Groups Work

		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -match "DefaultBrowser is not configured" }
		Should -Invoke Start-Process -Times 0
	}

	Context "Tab-aware browser" {
		BeforeAll {
			# Dot-sourced only so the mock is built from its parameter block: it reads real tabs.
			. "$AppFunctionsPath\Repair-BrowserGroupTab.ps1"
		}

		BeforeEach {
			$global:Configuration.Universal.Browsers.Chrome.TabAware = $true
			$global:Configuration.BrowserGroups = @(
				@{
					Work = @(
						@{ Name = 'MyApp'; Url = 'http://localhost:5173/' }
						@{ Name = 'MyRepo'; Url = 'https://github.com/MyOrg/MyRepo' }
					)
				}
			)
			Mock Resolve-Selection { @([PSCustomObject]@{ PathNames = @('Work'); IsParent = $true }) }
			Mock Write-LogWarning { }
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Complete'; Opened = 0; Moved = 0; OrderComplete = $true; Message = $null } }
		}

		It "checks the group by its tabs, its URLs in group order, and opens nothing when it is complete" {
			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Repair-BrowserGroupTab -Times 1 -Exactly -ParameterFilter {
				$Browser -eq 'Chrome' -and @($Specs).Count -eq 2 -and
				$Specs[0].Url -eq 'http://localhost:5173/' -and
				$Specs[1].Url -eq 'https://github.com/MyOrg/MyRepo'
			}
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
			Should -Invoke Start-Process -Times 0
		}

		It "shares one tab cache across the groups of a call" {
			$global:Configuration.BrowserGroups += @{ Docs = @('https://example.com/docs') }
			Mock Resolve-Selection {
				@(
					[PSCustomObject]@{ PathNames = @('Work'); IsParent = $true }
					[PSCustomObject]@{ PathNames = @('Docs'); IsParent = $false }
				)
			}
			$script:Caches = [System.Collections.Generic.List[object]]::new()
			Mock Repair-BrowserGroupTab {
				$script:Caches.Add($TabCache)
				[PSCustomObject]@{ Status = 'Complete'; Opened = 0; Moved = 0; OrderComplete = $true; Message = $null }
			}

			Open-Browser -Groups Work, Docs -Browser Chrome

			$script:Caches.Count | Should -Be 2
			$script:Caches[0] -is [hashtable] | Should -BeTrue
			[object]::ReferenceEquals($script:Caches[0], $script:Caches[1]) | Should -BeTrue
		}

		It "never opens a group again whose repair failed: a window holds it" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Failed'; Opened = 1; Moved = 0; OrderComplete = $true; Message = 'the group''s window no longer holds every URL of the group' } }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Start-Process -Times 0
			Should -Invoke Write-LogWarning -ParameterFilter { $Message -like '*already opened*not opened again*' }
		}

		It "waits for a newly opened group's window before the next group is checked" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'NotOpen'; Opened = 0; Moved = 0; OrderComplete = $true; Message = $null } }
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]7; ProcessName = 'chrome'; Title = 'Inbox - Google Chrome' }) }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Wait-BrowserWindowReady -Times 1 -Exactly -ParameterFilter { @($ExcludeHandles) -contains [IntPtr]7 }
		}

		It "does not wait for a new window when the browser is not tab-aware" {
			$global:Configuration.Universal.Browsers.Chrome.TabAware = $false
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]7; ProcessName = 'chrome'; Title = 'Inbox - Google Chrome' }) }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Wait-BrowserWindowReady -Times 0 -ParameterFilter { $null -ne $ExcludeHandles }
		}

		It "passes on what the repair left unchecked, even with the order complete" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Complete'; Opened = 0; Moved = 0; OrderComplete = $true; Message = 'no tab recognized as [x]' } }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Write-LogWarning -ParameterFilter { $Message -like '*no tab recognized*' }
		}

		It "warns when a group was found by a window title alone" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Complete'; Opened = 0; Moved = 0; OrderComplete = $false; Message = 'tabs of its window could not be read' } }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Write-LogWarning -ParameterFilter { $Message -like '*could not be read*' }
			Should -Invoke Start-Process -Times 0
		}

		It "skips a group it repaired in place" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Repaired'; Opened = 1; Moved = 1; OrderComplete = $true; Message = $null } }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Start-Process -Times 0
		}

		It "opens the group as a new window when no window holds it, without the title check" {
			# The title check is what reported a group open on a keyword of an unrelated tab.
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'NotOpen'; Opened = 0; Moved = 0; OrderComplete = $true; Message = $null } }
			Mock Test-BrowserGroupAlreadyOpen { $true }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
			Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
				$ArgumentList -contains '--new-window'
			}
		}

		It "does not open a group again whose window could not be focused" {
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Failed'; Opened = 0; Moved = 0; OrderComplete = $true; Message = 'could not focus the group''s window' } }

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Start-Process -Times 0
		}

		It "falls back to the title check for the rest of the call when the tab strip is unreadable" {
			$global:Configuration.BrowserGroups += @{ Docs = @('https://example.com/docs') }
			Mock Resolve-Selection {
				@(
					[PSCustomObject]@{ PathNames = @('Work'); IsParent = $true }
					[PSCustomObject]@{ PathNames = @('Docs'); IsParent = $false }
				)
			}
			Mock Repair-BrowserGroupTab { [PSCustomObject]@{ Status = 'Unreadable'; Opened = 0; Moved = 0; OrderComplete = $true; Message = $null } }
			Mock Test-BrowserGroupAlreadyOpen { $true }

			Open-Browser -Groups Work, Docs -Browser Chrome

			Should -Invoke Repair-BrowserGroupTab -Times 1 -Exactly
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 2 -Exactly
			Should -Invoke Start-Process -Times 0
		}

		It "leaves Override to open the group without any check" {
			Open-Browser -Groups Work -Browser Chrome -Override

			Should -Invoke Repair-BrowserGroupTab -Times 0
			Should -Invoke Start-Process -Times 1 -Exactly
		}

		It "leaves Instances mode to its window count" {
			Mock Test-BrowserGroupAlreadyOpen { 0 }

			Open-Browser -Groups Work -Browser Chrome -Instances 2

			Should -Invoke Repair-BrowserGroupTab -Times 0
			Should -Invoke Start-Process -Times 2 -Exactly
		}

		It "never checks tabs for a browser that is not tab-aware" {
			$global:Configuration.Universal.Browsers.Chrome.TabAware = $false

			Open-Browser -Groups Work -Browser Chrome

			Should -Invoke Repair-BrowserGroupTab -Times 0
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 1 -Exactly
		}
	}
}
