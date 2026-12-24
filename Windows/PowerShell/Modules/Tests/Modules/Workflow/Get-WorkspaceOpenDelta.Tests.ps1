#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. (Join-Path $ModuleRoot "Workflow\Functions\Get-WorkspaceOpenDelta.ps1")
	. (Join-Path $ModuleRoot "System\Functions\Resolve-VisibleWindowExclusions.ps1")

	function Get-WindowHandle { param($ProcessName, $WindowTitle) @() }
	function Get-TerminalTabSnapshot { param([switch]$EnsureVisible) @{} }

	function New-TestWindow {
		param($Handle, $ProcessId, $ProcessName, $Title)
		[PSCustomObject]@{
			Handle      = [IntPtr]$Handle
			ProcessId   = $ProcessId
			ProcessName = $ProcessName
			Title       = $Title
		}
	}

	function New-HandleSet {
		param([int[]]$Handle)
		$set = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
		foreach ($item in $Handle) { [void]$set.Add([IntPtr]$item) }
		$set
	}

	# Builds a tab snapshot with Int64 keys, which is what the real Get-TerminalTabSnapshot produces
	# (IntPtr.ToInt64). It matters because a hashtable lookup is TYPE-exact: an Int32 key never matches
	# an Int64 one, so a snapshot mocked with bare integer literals would not exercise the key type the
	# diff actually meets in production.
	function New-TabSnapshot {
		param([hashtable]$Window)
		$snapshot = @{}
		foreach ($key in $Window.Keys) { $snapshot[[int64]$key] = @($Window[$key]) }
		$snapshot
	}
}

Describe "Get-WorkspaceOpenDelta" {
	BeforeEach {
		Mock Get-TerminalTabSnapshot { param([switch]$EnsureVisible) @{} }

		# No exclusions unless a test opts in, so the adoption tests below start from "adopt
		# everything" and each exclusion assertion is visibly the thing that changed.
		$global:Configuration = @{ Universal = @{ VisibleWindowExclusions = @() } }
	}

	Context "Window ownership" {
		BeforeEach {
			Mock Get-WindowHandle {
				@(
					(New-TestWindow -Handle 1 -ProcessId 11 -ProcessName 'Obsidian' -Title 'Vault - Obsidian'),
					(New-TestWindow -Handle 2 -ProcessId 22 -ProcessName 'firefox' -Title 'GitHub'),
					(New-TestWindow -Handle 3 -ProcessId 33 -ProcessName 'Code' -Title 'Repo - VS Code')
				)
			}
		}

		It "records only the windows that appeared during the open" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1)

			@($delta.Windows).Count | Should -Be 2
			@($delta.Windows.Handle) | Should -Be @(2, 3)
		}

		It "leaves an already-running single-instance app out of the entry" {
			# The requirement this exists for: Obsidian was launched by an earlier workspace, so
			# this open created no window for it and closing this workspace must not close it.
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1)

			@($delta.Windows | Where-Object { $_.ProcessName -eq 'Obsidian' }) | Should -BeNullOrEmpty
		}

		It "records everything on screen when nothing existed before" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server'

			@($delta.Windows).Count | Should -Be 3
		}

		It "records nothing when the open created no window" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3)

			@($delta.Windows).Count | Should -Be 0
		}

		It "keeps the process fingerprint and title so a stale handle can be re-resolved later" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 3)

			$delta.Windows[0].Handle | Should -Be 2
			$delta.Windows[0].ProcessId | Should -Be 22
			$delta.Windows[0].ProcessName | Should -Be 'firefox'
			$delta.Windows[0].Title | Should -Be 'GitHub'
		}

		It "accepts the pre-open capture as window objects as well as as a handle set" {
			$asObjects = @((New-TestWindow -Handle 1), (New-TestWindow -Handle 2))

			@((Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles $asObjects).Windows).Count | Should -Be 1
		}

		It "claims everything on screen when adopting, including an app that was already running" {
			# The reported failure: Open-ClaudeDesktop reports "already running", creates no window,
			# so a pure diff records nothing and Close-Workspace can never touch it. Worse, that
			# state feeds itself - it survives one teardown and is already running at every open
			# after, so it is never recorded again.
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1) -AdoptUnclaimed

			@($delta.Windows).Count | Should -Be 3
			@($delta.Windows | Where-Object { $_.ProcessName -eq 'Obsidian' }) | Should -Not -BeNullOrEmpty
		}

		It "still claims only what it created when not adopting" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1)

			@($delta.Windows).Count | Should -Be 2
		}

		It "ignores windows with no usable handle" {
			Mock Get-WindowHandle {
				@(
					(New-TestWindow -Handle 0 -ProcessId 11 -ProcessName 'ghost' -Title 'no handle'),
					(New-TestWindow -Handle 2 -ProcessId 22 -ProcessName 'firefox' -Title 'GitHub')
				)
			}

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server'

			@($delta.Windows).Count | Should -Be 1
			$delta.Windows[0].Handle | Should -Be 2
		}
	}

	Context "What adoption may not claim" {
		BeforeEach {
			Mock Get-WindowHandle {
				@(
					(New-TestWindow -Handle 1 -ProcessId 11 -ProcessName 'WindowsTerminal' -Title 'pwsh'),
					(New-TestWindow -Handle 2 -ProcessId 22 -ProcessName 'MyWidgetApp' -Title 'MyWidgetApp'),
					(New-TestWindow -Handle 3 -ProcessId 33 -ProcessName 'claude' -Title 'Claude')
				)
			}

			$global:Configuration = @{
				Universal = @{ VisibleWindowExclusions = @('MyWidgetApp', 'WindowsTerminal') }
			}
		}

		It "leaves an excluded process out of what it adopts" {
			# Universal.VisibleWindowExclusions is the repository's answer to "what does a teardown
			# never touch". Adoption has to honour it, or a plain open takes ownership of the very
			# terminal window it was typed in and closing that workspace closes the shell.
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) -AdoptUnclaimed

			@($delta.Windows.ProcessName) | Should -Be @('claude')
		}

		It "matches the exclusion list regardless of case" {
			$global:Configuration.Universal.VisibleWindowExclusions = @('mywidgetapp', 'windowsterminal')

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) -AdoptUnclaimed

			@($delta.Windows.ProcessName) | Should -Be @('claude')
		}

		It "still records an excluded process when this open actually created its window" {
			# The exclusion limits what adoption reaches for; it never overrides the diff, which
			# already proves the window belongs to this workspace.
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 3) -AdoptUnclaimed

			@($delta.Windows.ProcessName) | Should -Contain 'WindowsTerminal'
			@($delta.Windows.ProcessName) | Should -Contain 'MyWidgetApp'
		}

		It "adopts an excluded process once it is taken off the list" {
			$global:Configuration.Universal.VisibleWindowExclusions = @()

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) -AdoptUnclaimed

			@($delta.Windows).Count | Should -Be 3
		}

		It "never adopts a shell host window, whatever the exclusion list says" {
			# The Start menu, Search and the notification host are on screen for their own reasons;
			# a plain open claiming them would have Close-Workspace asking them to close.
			$global:Configuration.Universal.VisibleWindowExclusions = @()
			Mock Get-WindowHandle {
				@(
					(New-TestWindow -Handle 1 -ProcessId 10 -ProcessName 'ShellExperienceHost' -Title 'Windows Shell Experience Host'),
					(New-TestWindow -Handle 2 -ProcessId 20 -ProcessName 'explorer' -Title 'Downloads'),
					(New-TestWindow -Handle 3 -ProcessId 30 -ProcessName 'firefox' -Title 'YouTube - Mozilla Firefox')
				)
			}

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) -AdoptUnclaimed

			@($delta.Windows | ForEach-Object { $_.ProcessName }) | Should -Be @('firefox')
		}

		It "adopts everything when no exclusions are configured at all" {
			$global:Configuration = @{}

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) -AdoptUnclaimed

			@($delta.Windows).Count | Should -Be 3
		}

		It "records only the tabs it created while WindowsTerminal is excluded" {
			# Excluding the terminal from window adoption but still adopting its tabs would claim the
			# leftover tabs of unrelated work one by one - the same greed by another route.
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') }) -AdoptUnclaimed

			@($delta.TerminalTabs.Title) | Should -Be @('Server.Api')
		}

		It "adopts every tab on screen once WindowsTerminal is off the list" {
			$global:Configuration.Universal.VisibleWindowExclusions = @('MyWidgetApp')
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') }) -AdoptUnclaimed

			@($delta.TerminalTabs.Title) | Should -Be @('pwsh', 'Server.Api')
		}

		It "ignores the exclusion list entirely when not adopting" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 3)

			@($delta.Windows.ProcessName) | Should -Be @('WindowsTerminal', 'MyWidgetApp')
		}

		It "never adopts a protected pre-existing window" {
			# The window belongs to a live alongside workspace this plain open preserves -
			# adopting it would let closing THIS workspace take the alongside one's window down.
			$global:Configuration.Universal.VisibleWindowExclusions = @()

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2, 3) `
				-ProtectedWindowHandles (New-HandleSet 3) -AdoptUnclaimed

			@($delta.Windows.ProcessName) | Should -Be @('WindowsTerminal', 'MyWidgetApp')
		}

		It "still records a protected window the diff proves this open created" {
			# Protection limits adoption, never the diff: a handle absent from the pre-open
			# capture was created by this open, whatever set claims it (and a live protection
			# set can never actually contain such a handle anyway).
			$global:Configuration.Universal.VisibleWindowExclusions = @()

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles (New-HandleSet 1, 2) `
				-ProtectedWindowHandles (New-HandleSet 3) -AdoptUnclaimed

			@($delta.Windows.ProcessName) | Should -Contain 'claude'
		}

		It "does not adopt a protected terminal window's tabs even with tab adoption enabled" {
			# WindowsTerminal off the exclusion list means an adopting open claims every tab on
			# screen - except a preserved workspace's terminal, whose tabs closing this
			# workspace must never take.
			$global:Configuration.Universal.VisibleWindowExclusions = @()
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Alongside.Api'); 888 = @('Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' `
				-ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh', 'Alongside.Api'); 888 = @() }) `
				-ProtectedWindowHandles (New-HandleSet 777) -AdoptUnclaimed

			@($delta.TerminalTabs.Title) | Should -Be @('Server.Api')
			@($delta.TerminalTabs.WindowHandle) | Should -Be @(888)
		}
	}

	Context "Terminal tab ownership" {
		BeforeEach {
			Mock Get-WindowHandle { @() }
		}

		It "records only the tabs that appeared, per terminal window" {
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api', 'Server.Ui') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') })

			@($delta.TerminalTabs.Title) | Should -Be @('Server.Api', 'Server.Ui')
			@($delta.TerminalTabs.WindowHandle) | Should -Be @(777, 777)
		}

		It "counts duplicate titles rather than differencing them as a set" {
			# A second tab named the same as an existing one is still a new tab; set subtraction
			# would drop it and leave it running after the workspace is closed.
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('Server.Api', 'Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('Server.Api') })

			@($delta.TerminalTabs).Count | Should -Be 1
			$delta.TerminalTabs[0].Title | Should -Be 'Server.Api'
		}

		It "treats every tab of a terminal window that did not exist before as new" {
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh'); 888 = @('Server.Api', 'Server.Ui') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') })

			@($delta.TerminalTabs).Count | Should -Be 2
			@($delta.TerminalTabs.WindowHandle | Select-Object -Unique) | Should -Be 888
		}

		It "records nothing when the tab strip is unchanged" {
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') })

			@($delta.TerminalTabs).Count | Should -Be 0
		}

		It "claims every tab on screen when adopting" {
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api', 'Server.Ui') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') }) -AdoptUnclaimed

			@($delta.TerminalTabs.Title) | Should -Be @('pwsh', 'Server.Api', 'Server.Ui')
		}

		It "matches the pre-open snapshot whatever numeric type its keys are" {
			# A hashtable lookup is TYPE-exact, so an Int32 key never matches the Int64 one the real
			# snapshot produces. Unnormalised, a caller-built map keyed with bare integer literals
			# would match nothing, every tab on screen would read as newly created, and an adopting
			# open would claim tabs it never opened.
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingTerminalTabs @{ 777 = @('pwsh') }

			@($delta.TerminalTabs.Title) | Should -Be @('Server.Api')
		}

		It "reads terminals the layout pass has already parked on other desktops" {
			# This runs at the end of an open, when the workspace's terminal has been moved onto
			# one of the workspace's own desktops - and Windows Terminal shows no tab strip while
			# its desktop is off screen. Without asking for it to be made visible the terminal
			# reads as having no tabs and none of the workspace's tabs are ever recorded.
			Get-WorkspaceOpenDelta -Workspace 'Server' | Out-Null

			Should -Invoke Get-TerminalTabSnapshot -Times 1 -ParameterFilter { $EnsureVisible }
		}

		It "uses a pre-captured snapshot instead of reading the tab strip itself" {
			# Open-Workspace takes the AFTER snapshot while the terminal is still on the visible
			# desktop, precisely so this function does not have to bring an off-screen desktop up at
			# the end of an open - a switch the user sees as the view jumping to the terminal and back
			# AFTER the workspace's final Focus-VirtualDesktop landing. The mocked late read returns a
			# different tab, so a delta built from it would be visible here.
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Late.Read') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' `
				-ExistingTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh') }) `
				-PreCapturedTerminalTabs (New-TabSnapshot -Window @{ 777 = @('pwsh', 'Server.Api') })

			@($delta.TerminalTabs.Title) | Should -Be @('Server.Api')
			Should -Invoke Get-TerminalTabSnapshot -Times 0
		}

		It "honours a pre-captured snapshot that found nothing rather than reading again" {
			# An empty map is an answer: the caller looked and no terminal was readable. Re-reading
			# would pay for exactly the desktop round trip the pre-capture exists to avoid.
			Mock Get-TerminalTabSnapshot { New-TabSnapshot -Window @{ 777 = @('pwsh', 'Late.Read') } }

			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -PreCapturedTerminalTabs @{}

			@($delta.TerminalTabs).Count | Should -Be 0
			Should -Invoke Get-TerminalTabSnapshot -Times 0
		}
	}

	Context "Opening a workspace that is already open" {
		BeforeEach {
			Mock Get-WindowHandle {
				@(
					(New-TestWindow -Handle 407 -ProcessId 44 -ProcessName 'WindowsTerminal' -Title 'PowerShell'),
					(New-TestWindow -Handle 500 -ProcessId 44 -ProcessName 'WindowsTerminal' -Title 'PowerShell')
				)
			}
			Mock Get-TerminalTabSnapshot { New-TabSnapshot @{ 407 = @('PowerShell', 'Demo.ROOT', 'Demo.API'); 500 = @('PowerShell') } }
			$script:rerun = @{
				Workspace             = 'Demo'
				ExistingWindowHandles = (New-HandleSet 407, 500)
				ExistingTerminalTabs  = (New-TabSnapshot @{ 407 = @('PowerShell', 'Demo.ROOT', 'Demo.API'); 500 = @('PowerShell') })
				AdoptUnclaimed        = $true
			}
			$global:Configuration = @{ Universal = @{ VisibleWindowExclusions = @('WindowsTerminal') } }
			$script:previous = @{
				Workspace    = 'Demo'; ShellPid = 11; ShellWindow = 407; Windows = @()
				TerminalTabs = @(@{ WindowHandle = 407; Title = 'Demo.ROOT' }, @{ WindowHandle = 407; Title = 'Demo.API' })
			}
		}

		It "keeps the tabs the earlier open recorded and that are still there" {
			$script:previous.TerminalTabs += @{ WindowHandle = 407; Title = 'Demo.GONE' }

			$delta = Get-WorkspaceOpenDelta @rerun -ShellWindowHandle 407 -PreviousEntry $script:previous

			@($delta.TerminalTabs.Title) | Should -Be @('Demo.ROOT', 'Demo.API')
			$delta.ShellWindow | Should -Be 407
			$delta.ShellPid | Should -Be $PID
		}

		It "records none of them without the earlier entry" {
			@((Get-WorkspaceOpenDelta @rerun -ShellWindowHandle 407).TerminalTabs).Count | Should -Be 0
		}

		It "does not record a tab twice that this open created again" {
			$rerun.ExistingTerminalTabs = New-TabSnapshot @{ 407 = @('PowerShell', 'Demo.API'); 500 = @('PowerShell') }

			$delta = Get-WorkspaceOpenDelta @rerun -PreviousEntry $script:previous

			@($delta.TerminalTabs | Where-Object { $_.Title -eq 'Demo.ROOT' }).Count | Should -Be 1
			@($delta.TerminalTabs).Count | Should -Be 2
		}

		It "keeps the shell of the earlier open when typed in another window or in a project tab" -ForEach @(
			@{ Typed = 500 }, @{ Typed = 0 }
		) {
			$delta = Get-WorkspaceOpenDelta @rerun -ShellWindowHandle $Typed -PreviousEntry $script:previous

			$delta.ShellPid | Should -Be 11
			$delta.ShellWindow | Should -Be 407
		}

		It "keeps the terminal window the earlier open created, unless another workspace owns it" {
			$script:previous.Windows = @(@{ Handle = 407; ProcessId = 44; ProcessName = 'WindowsTerminal'; Title = 'Demo.ROOT' })

			@((Get-WorkspaceOpenDelta @rerun -PreviousEntry $script:previous).Windows.Handle) | Should -Be @(407)

			$guarded = Get-WorkspaceOpenDelta @rerun -PreviousEntry $script:previous -ProtectedWindowHandles (New-HandleSet 407)
			@($guarded.Windows).Count | Should -Be 0

			# The handle belongs to another terminal process now.
			$script:previous.Windows[0].ProcessId = 45
			@((Get-WorkspaceOpenDelta @rerun -PreviousEntry $script:previous).Windows).Count | Should -Be 0
		}
	}

	Context "Entry shape" {
		BeforeEach {
			Mock Get-WindowHandle { @() }
		}

		It "carries the mode and offset the open ran with" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -DesktopOffset 3 -Alongside

			$delta.Workspace | Should -Be 'Server'
			$delta.Alongside | Should -BeTrue
			$delta.DesktopOffset | Should -Be 3
		}

		It "defaults to a plain open at offset zero" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server'

			$delta.Alongside | Should -BeFalse
			$delta.DesktopOffset | Should -Be 0
		}

		It "names the shell and the terminal window the open was typed in" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server' -ShellWindowHandle 407

			$delta.ShellPid | Should -Be $PID
			$delta.ShellWindow | Should -Be 407
			# Named, not claimed: the window is not one this open created.
			@($delta.Windows).Count | Should -Be 0
		}

		It "stamps a round-trippable open time" {
			$delta = Get-WorkspaceOpenDelta -Workspace 'Server'

			{ [DateTimeOffset]::ParseExact($delta.OpenedUtc, 'o', [System.Globalization.CultureInfo]::InvariantCulture,
					[System.Globalization.DateTimeStyles]::RoundtripKind) } | Should -Not -Throw
		}
	}
}
