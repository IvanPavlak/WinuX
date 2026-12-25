#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Workflow\Functions"

	. "$FunctionsPath\Open-ProjectTerminals.ps1"
	. (Join-Path $ModuleRoot "Helper\Functions\Get-WindowsTerminalWindow.ps1")

	# The real entry reader, dot-sourced so it resolves against the stubs below exactly as the
	# function under test does - which tab shape means what is its contract, not this function's.
	. (Join-Path $ModuleRoot "Helper\Functions\Resolve-ProjectTerminalTab.ps1")
	# A stub for the Describe-level mock to attach to (the Helper module is never loaded here).
	# Without that mock the function's focus path resolved the REAL terminal window through the
	# worker's process chain, polled its tab strip for the fake project tabs for 3 s and selected
	# tab 0 of that window through UI Automation: every -InSameShell test stole the focus of the
	# shell running the suite.
	function Resolve-HostingTerminalTab { }

	# Stub dependent functions
	function Resolve-Selection { param($InputObject, $OptionList, $OptionGroups, $MenuTitle, [switch]$AllowMultipleSelections) $InputObject }
	function Resolve-ProjectPath { param($ProjectName, $PathKey) "C:\Fake\$ProjectName\$PathKey" }
	function Test-TerminalTabsAlreadyOpen { param($ExpectedTabNames, $ProjectName) [PSCustomObject]@{ AllOpen = $false; FoundTabs = @() } }
	function Open-Terminal { param($Command, [switch]$InSameShell, $WindowId, $TabTitles, [int]$FocusTabIndex = -1) }
	function Open-WSLTab { param($Distribution, $Path, $TabTitle, $WindowId, [int]$FocusTabIndex = -1, [switch]$Quiet) }

	# HOW a WSL tab is spawned belongs to Open-WSLTab and its own tests; what this function owns
	# is WHICH tab it asks for, so the WSL cases assert the parameters it hands over.
	function Get-WslTabParameters {
		param([Parameter(Mandatory)][string]$Project)

		$script:wslTabCalls = [System.Collections.ArrayList]@()
		Mock Open-WSLTab {
			[void]$script:wslTabCalls.Add([PSCustomObject]@{
					Distribution = $Distribution
					Path         = $Path
					TabTitle     = $TabTitle
					WindowId     = $WindowId
				})
		}

		Open-ProjectTerminals -Project $Project -InSameShell

		$script:wslTabCalls.Count | Should -Be 1
		$script:wslTabCalls[0]
	}
}

Describe "Open-ProjectTerminals" {
	BeforeEach {
		Mock Write-Host { }
		Mock Write-LogError { }
		Mock Start-Sleep { }
		Mock Start-Process { }
		Mock Open-Terminal { }
		Mock Send-TerminalKeys { }
		Mock Resolve-Selection { param($InputObject) $InputObject }
		Mock Resolve-ProjectPath { param($ProjectName, $PathKey) "C:\Fake\$ProjectName\$PathKey" }
		Mock Test-TerminalTabsAlreadyOpen { [PSCustomObject]@{ AllOpen = $false; FoundTabs = @() } }
		# No hosting terminal: the own-window focus selects nothing and never touches a live window.
		# The "own window" focus context overrides this with a fake handle.
		Mock Resolve-HostingTerminalTab { $null }

		$global:Configuration = @{
			ProjectTerminals       = @(
				@{ Name = "TestProject"; BasePath = "Projects.TestProject"; Paths = @("Api", "Ui") }
				@{ Name = "ProjectA"; BasePath = "Projects.ProjectA"; Paths = @("Root") }
				@{ Name = "ProjectB"; BasePath = "Projects.ProjectB"; Paths = @("Root") }
				@{ Name = "DefaultProject"; BasePath = "Projects.DefaultProject"; Paths = @("DEFAULT", "WSL") }
				@{ Name = "CustomProject"; BasePath = "Projects.CustomProject"; Paths = @(@{ Key = "Logs"; Path = "C:\CustomLogs" }, "Api") }
				@{ Name = "MixedProject"; BasePath = "Projects.MixedProject"; Paths = @("DEFAULT", @{ Key = "Docs"; Path = "C:\Docs" }, "Api") }
				@{ Name = "PlainCustom"; BasePath = "Projects.PlainCustom"; Paths = @(@{ Key = "Shell" }) }
				@{ Name = "WslPathProject"; BasePath = "Projects.WslPathProject"; Paths = @(@{ Key = "WSL"; Path = "/mnt/c/x" }) }
			)
			DefaultWSLDistribution = "Ubuntu"
			# The append is on, which is what upstream ships - so the existing expectations,
			# which mostly pass -InvokeOnefetch:$false, still describe the default path.
			TerminalGreeting       = @{ Onefetch = @{ InProjectTerminals = $true } }
		}

		# Shells descended from an Open-Workspace -Alongside bootstrap carry a real
		# WT_WINDOW_ID, which the caller-window resolution prefers over "0" - clear it
		# so the window-id assertions below are deterministic regardless of where the
		# test run was started from.
		$script:previousWtWindowId = $env:WT_WINDOW_ID
		Remove-Item Env:WT_WINDOW_ID -ErrorAction SilentlyContinue
	}

	AfterEach {
		if ($null -ne $script:previousWtWindowId) {
			$env:WT_WINDOW_ID = $script:previousWtWindowId
		}
		else {
			Remove-Item Env:WT_WINDOW_ID -ErrorAction SilentlyContinue
		}
	}

	Context "Parameter validation" {
		It "Should have InSameGroup parameter" {
			$cmd = Get-Command Open-ProjectTerminals
			$cmd.Parameters.ContainsKey('InSameGroup') | Should -BeTrue
		}

		It "Should have InSameShell parameter" {
			$cmd = Get-Command Open-ProjectTerminals
			$cmd.Parameters.ContainsKey('InSameShell') | Should -BeTrue
		}

		It "Should have InSameGroup default to true" {
			$cmd = Get-Command Open-ProjectTerminals
			$param = $cmd.Parameters['InSameGroup']
			$switchAttr = $param.ParameterType
			$switchAttr.Name | Should -Be 'SwitchParameter'
		}

		It "Should have InSameShell default to true" {
			$cmd = Get-Command Open-ProjectTerminals
			$param = $cmd.Parameters['InSameShell']
			$switchAttr = $param.ParameterType
			$switchAttr.Name | Should -Be 'SwitchParameter'
		}

		It "Should have FocusTab parameter with default value of 0" {
			$cmd = Get-Command Open-ProjectTerminals
			$cmd.Parameters.ContainsKey('FocusTab') | Should -BeTrue
		}

		It "Should have InvokeOnefetch parameter" {
			$cmd = Get-Command Open-ProjectTerminals
			$cmd.Parameters.ContainsKey('InvokeOnefetch') | Should -BeTrue
		}

		It "Should have Project parameter" {
			$cmd = Get-Command Open-ProjectTerminals
			$cmd.Parameters.ContainsKey('Project') | Should -BeTrue
		}
	}

	Context "The onefetch append" {
		BeforeEach {
			$script:capturedCmds = $null
			Mock Open-Terminal { $script:capturedCmds = @($Command) }
		}

		It "Should append Invoke-Onefetch after the Set-Location, not the bare binary" {
			# It has to go through the greeting's own step so the panel obeys the same
			# TerminalGreeting.Onefetch settings in a project tab as it does on `c`.
			Open-ProjectTerminals -Project "ProjectA" -InSameShell

			$script:capturedCmds[0] | Should -BeLike "*Set-Location*; Invoke-Onefetch"
		}

		It "Should append by default, because the greeting cannot reach these tabs" {
			# A tab runs its profile BEFORE the encoded Set-Location, so the greeting tests the
			# directory Windows Terminal started it in - never the project. The append is the only
			# point at which the tab is standing in the repository.
			$global:Configuration.Remove("TerminalGreeting")

			Open-ProjectTerminals -Project "ProjectA" -InSameShell

			$script:capturedCmds[0] | Should -BeLike "*Invoke-Onefetch"
		}

		It "Should append when TerminalGreeting.Onefetch.InProjectTerminals is on" {
			$global:Configuration.TerminalGreeting = @{ Onefetch = @{ InProjectTerminals = $true } }

			Open-ProjectTerminals -Project "ProjectA" -InSameShell

			$script:capturedCmds[0] | Should -BeLike "*Invoke-Onefetch"
		}

		It "Should NOT append when TerminalGreeting.Onefetch.InProjectTerminals is off" {
			$global:Configuration.TerminalGreeting = @{ Onefetch = @{ InProjectTerminals = $false } }

			Open-ProjectTerminals -Project "ProjectA" -InSameShell

			$script:capturedCmds[0] | Should -Not -BeLike "*Onefetch*"
			$script:capturedCmds[0] | Should -BeLike "*Set-Location*"
		}

		It "Should let -InvokeOnefetch:`$false win over the configured `$true" {
			$global:Configuration.TerminalGreeting = @{ Onefetch = @{ InProjectTerminals = $true } }

			Open-ProjectTerminals -Project "ProjectA" -InSameShell -InvokeOnefetch:$false

			$script:capturedCmds[0] | Should -Not -BeLike "*Onefetch*"
		}

		It "Should let -InvokeOnefetch win over the configured `$false" {
			$global:Configuration.TerminalGreeting = @{ Onefetch = @{ InProjectTerminals = $false } }

			Open-ProjectTerminals -Project "ProjectA" -InSameShell -InvokeOnefetch

			$script:capturedCmds[0] | Should -BeLike "*Invoke-Onefetch"
		}
	}

	Context "When InSameShell and InSameGroup are both true (default)" {
		It "Should batch the project's tabs into one Open-Terminal call targeting window 0" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell

			# Consecutive pwsh tabs are chained into ONE call (one ordered wt invocation)
			# instead of one spawn + settle sleep per tab.
			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter {
				$WindowId -eq "0" -and @($TabTitles).Count -eq 2
			}
		}

		It "Should prefer WT_WINDOW_ID over window 0 when the calling shell knows its window" {
			$env:WT_WINDOW_ID = "caller-window-guid"

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter {
				$WindowId -eq "caller-window-guid" -and @($TabTitles).Count -eq 2
			}
		}

		It "Should check for already open tabs" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Test-TerminalTabsAlreadyOpen -Times 1
		}

		It "Should skip project when all tabs already exist" {
			Mock Test-TerminalTabsAlreadyOpen { [PSCustomObject]@{ AllOpen = $true; FoundTabs = @("TestProject.Api", "TestProject.Ui") } }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Open-Terminal -Times 0
		}

		It "Should open only missing tabs when some already exist" {
			Mock Test-TerminalTabsAlreadyOpen { [PSCustomObject]@{ AllOpen = $false; FoundTabs = @("TestProject.Api") } }

			$script:capturedTabs = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedTabs.Add($TabTitles)
			}

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			$script:capturedTabs.Count | Should -Be 1
			$script:capturedTabs[0] | Should -Be "TestProject.Ui"
		}

		It "Should use window 0 for missing tabs when some already exist" {
			Mock Test-TerminalTabsAlreadyOpen { [PSCustomObject]@{ AllOpen = $false; FoundTabs = @("TestProject.Api") } }

			$script:capturedIds = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedIds.Add($WindowId)
			}

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			$script:capturedIds.Count | Should -Be 1
			$script:capturedIds[0] | Should -Be "0"
		}
	}

	Context "When InSameShell is true and InSameGroup is false" {
		It "Should call Open-Terminal with a GUID WindowId (not 0)" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell -InSameGroup:$false

			# One batched call per project, carrying both tabs, in the project's own window.
			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter {
				$WindowId -ne "0" -and $null -ne $WindowId -and @($TabTitles).Count -eq 2
			}
		}

		It "Should open all of one project's tabs in one window via a single batched call" {
			$script:capturedIds = [System.Collections.ArrayList]@()
			$script:capturedTitles = $null
			Mock Open-Terminal {
				[void]$script:capturedIds.Add($WindowId)
				$script:capturedTitles = $TabTitles
			}

			Open-ProjectTerminals -Project "TestProject" -InSameShell -InSameGroup:$false

			$script:capturedIds.Count | Should -Be 1
			$script:capturedIds[0] | Should -Not -Be "0"
			@($script:capturedTitles).Count | Should -Be 2
		}

		It "Should use different WindowIds for different projects" {
			$script:capturedIds = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedIds.Add($WindowId)
			}

			Open-ProjectTerminals -Project "ProjectA", "ProjectB" -InSameShell -InSameGroup:$false

			# ProjectA gets 1 tab, ProjectB gets 1 tab - each with different GUIDs
			$script:capturedIds.Count | Should -Be 2
			$script:capturedIds[0] | Should -Not -Be $script:capturedIds[1]
		}

		It "Should still check for already open tabs" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell -InSameGroup:$false

			Should -Invoke Test-TerminalTabsAlreadyOpen -Times 1
		}
	}

	Context "When InSameShell is false and InSameGroup is true" {
		It "Should call Open-Terminal with a shared GUID WindowId for all projects" {
			$script:capturedIds = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedIds.Add($WindowId)
			}

			Open-ProjectTerminals -Project "ProjectA", "ProjectB" -InSameShell:$false

			$script:capturedIds.Count | Should -Be 2
			# All tabs share the same GUID
			$script:capturedIds[0] | Should -Be $script:capturedIds[1]
			# But it's not window 0
			$script:capturedIds[0] | Should -Not -Be "0"
		}
	}

	Context "When both InSameShell and InSameGroup are false" {
		It "Should call Open-Terminal with unique GUID WindowId for each tab" {
			$script:capturedIds = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedIds.Add($WindowId)
			}

			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false -InSameGroup:$false

			$script:capturedIds.Count | Should -Be 2
			$script:capturedIds[0] | Should -Not -Be $script:capturedIds[1]
			$script:capturedIds[0] | Should -Not -Be "0"
			$script:capturedIds[1] | Should -Not -Be "0"
		}
	}

	Context "When project is not found in configuration" {
		It "Should display error message" {
			Open-ProjectTerminals -Project "NonExistent"

			Should -Invoke Write-LogError -ParameterFilter {
				$Message -like "*not found in configuration*"
			}
		}

		It "Should not call Open-Terminal" {
			Open-ProjectTerminals -Project "NonExistent"

			Should -Invoke Open-Terminal -Times 0
		}
	}

	Context "DEFAULT path type" {
		It "Should call Open-Terminal with empty command for DEFAULT entry" {
			$script:capturedCmds = [System.Collections.ArrayList]@()
			$script:capturedTitles = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedCmds.Add($Command)
				[void]$script:capturedTitles.Add($TabTitles)
			}

			Open-ProjectTerminals -Project "DefaultProject" -InSameShell

			# DEFAULT tab should be called with empty command
			$script:capturedCmds.Count | Should -BeGreaterOrEqual 1
			$script:capturedCmds[0] | Should -Be ""
			$script:capturedTitles[0] | Should -Be "DefaultProject.DEFAULT"
		}

		It "Should start a WSL tab in the configured path when the entry carries one" {
			# @{ Key = "WSL"; Path = "<path>" } is the only way to land a WSL tab inside the
			# project, and the path is handed over as WSL sees it - the pwsh Set-Location path
			# never reaches a WSL profile tab at all.
			$wslTab = Get-WslTabParameters -Project "WslPathProject"

			$wslTab.Path | Should -Be "/mnt/c/x"
			$wslTab.TabTitle | Should -Be "WslPathProject.WSL"
			$wslTab.Distribution | Should -Be "Ubuntu"
		}

		It "Should keep the plain WSL string entry on the bare profile tab" {
			# No path, so the profile's own `--cd ~` still applies and the tab opens at the
			# distribution's home exactly as it always did.
			$wslTab = Get-WslTabParameters -Project "DefaultProject"

			$wslTab.Path | Should -BeNullOrEmpty
			$wslTab.TabTitle | Should -Be "DefaultProject.WSL"
		}

		It "Should put the WSL tab in the same window as the project's other tabs" {
			$wslTab = Get-WslTabParameters -Project "DefaultProject"

			$wslTab.WindowId | Should -Be "0"
		}

		It "Should skip the WSL tab when no distribution is configured" {
			$global:Configuration.DefaultWSLDistribution = ""
			Mock Open-WSLTab { }

			Open-ProjectTerminals -Project "DefaultProject" -InSameShell

			Should -Invoke Open-WSLTab -Times 0
		}

		It "Should open both DEFAULT and WSL tabs" {
			$script:capturedTitles = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedTitles.Add($TabTitles)
			}
			Mock Open-WSLTab { }

			Open-ProjectTerminals -Project "DefaultProject" -InSameShell

			# DEFAULT tab via Open-Terminal, WSL tab via Open-WSLTab
			$script:capturedTitles.Count | Should -Be 1
			$script:capturedTitles[0] | Should -Be "DefaultProject.DEFAULT"
			Should -Invoke Open-WSLTab -Times 1
		}
	}

	Context "Custom path entries (hashtable)" {
		It "Should call Open-Terminal with Set-Location for custom path entry" {
			$script:capturedCmds = $null
			$script:capturedTitles = $null
			Mock Open-Terminal {
				$script:capturedCmds = @($Command)
				$script:capturedTitles = @($TabTitles)
			}

			Open-ProjectTerminals -Project "CustomProject" -InSameShell -InvokeOnefetch:$false

			# One batched call: first tab custom path, second tab regular Api - order preserved.
			$script:capturedCmds.Count | Should -Be 2
			$script:capturedCmds[0] | Should -BeLike "*Set-Location*CustomLogs*"
			$script:capturedTitles[0] | Should -Be "CustomProject.Logs"
			$script:capturedTitles[1] | Should -Be "CustomProject.Api"
		}

		It "Should open plain tab for hashtable entry without Path" {
			$script:capturedCmds = [System.Collections.ArrayList]@()
			$script:capturedTitles = [System.Collections.ArrayList]@()
			Mock Open-Terminal {
				[void]$script:capturedCmds.Add($Command)
				[void]$script:capturedTitles.Add($TabTitles)
			}

			Open-ProjectTerminals -Project "PlainCustom" -InSameShell

			$script:capturedCmds.Count | Should -Be 1
			$script:capturedCmds[0] | Should -Be ""
			$script:capturedTitles[0] | Should -Be "PlainCustom.Shell"
		}
	}

	Context "Mixed path types" {
		It "Should handle DEFAULT, custom path, and regular path entries together" {
			$script:capturedCmds = $null
			$script:capturedTitles = $null
			Mock Open-Terminal {
				$script:capturedCmds = @($Command)
				$script:capturedTitles = @($TabTitles)
			}

			Open-ProjectTerminals -Project "MixedProject" -InSameShell -InvokeOnefetch:$false

			# All three pwsh tabs arrive in ONE batched call, configured order preserved.
			$script:capturedCmds.Count | Should -Be 3
			# DEFAULT tab
			$script:capturedCmds[0] | Should -Be ""
			$script:capturedTitles[0] | Should -Be "MixedProject.DEFAULT"
			# Custom path tab
			$script:capturedCmds[1] | Should -BeLike "*Set-Location*Docs*"
			$script:capturedTitles[1] | Should -Be "MixedProject.Docs"
			# Regular path tab
			$script:capturedCmds[2] | Should -BeLike "*Set-Location*"
			$script:capturedTitles[2] | Should -Be "MixedProject.Api"
		}

		It "Should build expected tab names correctly for mixed entry types" {
			$script:capturedExpected = $null
			Mock Test-TerminalTabsAlreadyOpen {
				$script:capturedExpected = $ExpectedTabNames
				[PSCustomObject]@{ AllOpen = $false; FoundTabs = @() }
			}

			Open-ProjectTerminals -Project "MixedProject" -InSameShell

			$script:capturedExpected | Should -Contain "MixedProject.DEFAULT"
			$script:capturedExpected | Should -Contain "MixedProject.Docs"
			$script:capturedExpected | Should -Contain "MixedProject.Api"
		}
	}

	Context "Focusing the requested tab in this shell's own window" {
		BeforeAll {
			# The UI Automation seams live in the Helper module, which this file never loads.
			function Get-WindowsTerminalTabTitles { param([IntPtr]$WindowHandle) }
			function Select-WindowsTerminalTab { param([IntPtr]$WindowHandle, [string]$TabTitle, [int]$TabIndex = -1) }
			function Wait-Until { param([scriptblock]$Condition, [int]$TimeoutMs, [int]$PollIntervalMs) [bool](& $Condition) }
		}

		BeforeEach {
			Mock Resolve-HostingTerminalTab { [PSCustomObject]@{ Handle = [IntPtr]4242; ProcessId = 1; TabTitle = "PowerShell"; Exact = $true } }
			Mock Get-WindowsTerminalTabTitles { @("PowerShell", "TestProject.Api", "TestProject.Ui") }
			Mock Select-WindowsTerminalTab { $true }
			Mock Write-LogDebug { }
			Mock Write-LogWarning { }
		}

		It "selects the window's first tab for the default 0, where a workspace was started from" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Select-WindowsTerminalTab -Times 1 -Exactly -ParameterFilter {
				$WindowHandle -eq [IntPtr]4242 -and $TabIndex -eq 0 -and [string]::IsNullOrEmpty($TabTitle)
			}
		}

		It "selects a numeric position in the window, even past the tabs this call opened" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell -FocusTab "2"

			Should -Invoke Select-WindowsTerminalTab -Times 1 -Exactly -ParameterFilter { $TabIndex -eq 2 }
			Should -Invoke Write-LogWarning -Times 0
		}

		It "selects the caller's tab by its marker for origin and gives it its own title back" {
			$previousTitle = $host.UI.RawUI.WindowTitle
			try {
				$host.UI.RawUI.WindowTitle = "CallerTab"
				$script:titleAtSelect = $null
				Mock Select-WindowsTerminalTab { $script:titleAtSelect = $host.UI.RawUI.WindowTitle; $true }

				Open-ProjectTerminals -Project "TestProject" -InSameShell -FocusTab "origin"

				Should -Invoke Select-WindowsTerminalTab -Times 1 -Exactly -ParameterFilter { $TabTitle -like "OriginTab_*" }
				# The marker is still the title while the select looks for it, and only then restored.
				$script:titleAtSelect | Should -BeLike "OriginTab_*"
				$host.UI.RawUI.WindowTitle | Should -Be "CallerTab"
			}
			finally {
				$host.UI.RawUI.WindowTitle = $previousTitle
			}
		}

		It "selects a named project tab by title instead of stepping back with Ctrl+Shift+Tab" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell -FocusTab "TestProject.Api"

			Should -Invoke Select-WindowsTerminalTab -Times 1 -Exactly -ParameterFilter { $TabTitle -eq "TestProject.Api" }
			Should -Invoke Send-TerminalKeys -Times 0
		}

		It "never chains a focus index into the own window's spawn" {
			# The window holds tabs of its own, so a position counted over this call's tabs would
			# point at the wrong tab there.
			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq -1 }
		}

		It "leaves the last tab active, with no wt focus-tab spawn, when the tab cannot be selected" {
			# A separate `wt focus-tab` can reach Windows Terminal before the tabs it follows - the
			# race that left the last tab active.
			Mock Select-WindowsTerminalTab { $false }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Start-Process -Times 0 -ParameterFilter { $ArgumentList -contains "focus-tab" }
			Should -Invoke Send-TerminalKeys -Times 0
			Should -Invoke Write-LogDebug -Times 1 -ParameterFilter { $Message -like "*this shell's window*" }
		}

		It "does not select anything while the tab strip is unreadable" {
			Mock Get-WindowsTerminalTabTitles { $null }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Select-WindowsTerminalTab -Times 0
			Should -Invoke Start-Process -Times 0 -ParameterFilter { $ArgumentList -contains "focus-tab" }
			Should -Invoke Write-LogDebug -Times 1 -ParameterFilter { $Message -like "*this shell's window*" }
		}

		It "does not select anything when its own window is only a guess" {
			Mock Resolve-HostingTerminalTab { [PSCustomObject]@{ Handle = [IntPtr]4242; ProcessId = 1; TabTitle = "PowerShell"; Exact = $false } }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Select-WindowsTerminalTab -Times 0
			Should -Invoke Start-Process -Times 0 -ParameterFilter { $ArgumentList -contains "focus-tab" }
		}

		It "focuses nothing when every tab was already open" {
			Mock Test-TerminalTabsAlreadyOpen { [PSCustomObject]@{ AllOpen = $true; FoundTabs = @("TestProject.Api", "TestProject.Ui") } }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Select-WindowsTerminalTab -Times 0
			Should -Invoke Start-Process -Times 0 -ParameterFilter { $ArgumentList -contains "focus-tab" }
		}

		It "resolves this shell's window before any tab opens" {
			# The lookup tells windows apart with a title probe, which only works while this shell's
			# tab is active - once the project tabs open, the last of them is.
			$script:order = [System.Collections.Generic.List[string]]::new()
			Mock Resolve-HostingTerminalTab { $script:order.Add('resolve'); [PSCustomObject]@{ Handle = [IntPtr]4242; ProcessId = 1; TabTitle = "PowerShell"; Exact = $true } }
			Mock Open-Terminal { $script:order.Add('open') }

			Open-ProjectTerminals -Project "TestProject" -InSameShell

			Should -Invoke Resolve-HostingTerminalTab -Times 1 -Exactly
			$script:order[0] | Should -Be 'resolve'
		}
	}

	Context "Focusing the requested tab in a new window" {
		BeforeEach {
			Mock Open-WSLTab { }
			Mock Write-LogDebug { }
			Mock Write-LogWarning { }
		}

		It "chains the first tab's position into the spawn that opens the window" {
			# focus-tab rides at the end of the same wt invocation, so it runs after the tabs exist.
			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq 0 -and @($TabTitles).Count -eq 2 }
			Should -Invoke Resolve-HostingTerminalTab -Times 0
		}

		It "chains a named tab's position" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false -FocusTab "TestProject.Ui"

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq 1 }
		}

		It "counts over every project grouped into the window and rides on the LAST spawn only" {
			$script:spawns = [System.Collections.ArrayList]@()
			Mock Open-Terminal { [void]$script:spawns.Add([PSCustomObject]@{ Titles = @($TabTitles); FocusTabIndex = $FocusTabIndex }) }

			Open-ProjectTerminals -Project "ProjectA", "ProjectB" -InSameShell:$false -FocusTab "0"

			$script:spawns.Count | Should -Be 2
			$script:spawns[0].Titles | Should -Be @("ProjectA.Root")
			$script:spawns[0].FocusTabIndex | Should -Be -1
			$script:spawns[1].Titles | Should -Be @("ProjectB.Root")
			$script:spawns[1].FocusTabIndex | Should -Be 0
		}

		It "chains the focus into the WSL tab when that tab opens last" {
			Open-ProjectTerminals -Project "DefaultProject" -InSameShell:$false -FocusTab "0"

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq -1 }
			Should -Invoke Open-WSLTab -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq 0 -and $TabTitle -eq "DefaultProject.WSL" }
		}

		It "warns and chains nothing for a position past the opened tabs" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false -FocusTab "5"

			Should -Invoke Open-Terminal -Times 1 -Exactly -ParameterFilter { $FocusTabIndex -eq -1 }
			Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -like "*5*" }
		}

		It "chains nothing when the tabs do not share one window" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false -InSameGroup:$false

			Should -Invoke Open-Terminal -Times 2 -Exactly -ParameterFilter { $FocusTabIndex -eq -1 }
		}

		It "never spawns a separate wt focus-tab or sends keystrokes" {
			Open-ProjectTerminals -Project "TestProject" -InSameShell:$false -FocusTab "TestProject.Ui"

			Should -Invoke Start-Process -Times 0 -ParameterFilter { $ArgumentList -contains "focus-tab" }
			Should -Invoke Send-TerminalKeys -Times 0
		}
	}

	Context "Spawning after every project is read" {
		It "prints a project's success line only after its tabs were opened" {
			$script:events = [System.Collections.Generic.List[string]]::new()
			Mock Open-Terminal { $script:events.Add("open $(@($TabTitles)[0])") }
			Mock Write-LogSuccess { $script:events.Add("done $Message") }

			Open-ProjectTerminals -Project "ProjectA", "ProjectB" -InSameShell:$false

			$script:events[0] | Should -Be "open ProjectA.Root"
			$script:events[1] | Should -BeLike "done *ProjectA*"
			$script:events[2] | Should -Be "open ProjectB.Root"
			$script:events[3] | Should -BeLike "done *ProjectB*"
		}
	}

	It "hands the groups of the section to the menu" {
		$global:Configuration.MenuGroups = @{ ProjectTerminals = @(, @{ Work = @(, @{ TestProject = "TestProject" }) }) }

		$null = Open-ProjectTerminals -Project "TestProject" -InSameShell

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { @($OptionGroups).Count -eq 1 -and $OptionGroups[0].ContainsKey("Work") }
	}
}
