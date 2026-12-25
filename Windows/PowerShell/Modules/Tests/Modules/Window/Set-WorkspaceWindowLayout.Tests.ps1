#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Initialize-WorkspaceWindowLayoutRerun.ps1"
	# The rerun-state mirror, dot-sourced so the BeforeEach below can mock it. These two are the
	# only calls in the whole function that reach outside the process, and each User-scope write
	# they make broadcasts WM_SETTINGCHANGE to every top-level window and blocks on the slowest
	# to answer - which cost this file ~95 of its ~98 seconds. Nothing here asserts on the
	# mirror (every rerun-marker assertion below reads Process scope, which stays real), and the
	# mirror's own behavior is covered by Get-WorkspaceRerunMirror.Tests.ps1 and
	# Set-WorkspaceRerunMirror.Tests.ps1.
	. "$FunctionsPath\Get-WorkspaceRerunMirror.ps1"
	. "$FunctionsPath\Set-WorkspaceRerunMirror.ps1"
	# The real layout-set resolver, not a mock: which folder and file suffix a workspace resolves
	# to is part of the behavior under test here. Its display measurement comes along so the
	# small-display path stays driven by the Get-MonitorInfo mock.
	. "$FunctionsPath\Test-SmallPrimaryDisplay.ps1"
	. "$FunctionsPath\Get-LayoutMachineType.ps1"
	. "$FunctionsPath\Get-CurrentLayout.ps1"
	. "$FunctionsPath\Save-CurrentLayout.ps1"
	. "$FunctionsPath\Set-WorkspaceWindowLayout.ps1"
	# Mocked below, dot-sourced so Pester builds the mocks from the CURRENT parameter blocks
	# (-OnDesktopReady, -DesktopNumbers, -ZoneReset, -Claims, ...) whatever module version the
	# session has loaded.
	. "$FunctionsPath\Wait-ForWorkspaceWindows.ps1"
	. "$FunctionsPath\Set-WindowLayouts.ps1"
	. "$FunctionsPath\Resize-PositionedWindows.ps1"
	. "$FunctionsPath\Snap-AllWindows.ps1"
	. "$FunctionsPath\Visualize-Layouts.ps1"
	# The project-variant merge runs for real (its own suite covers it in depth); the stacking
	# pass is dot-sourced so the mocks below build from its current parameter block.
	. "$FunctionsPath\Merge-LayoutProjectOverrides.ps1"
	. "$FunctionsPath\Set-StackedWindowOrder.ps1"
	# The claim set and pipeline state the function builds, and the two named callbacks the wait
	# mocks below invoke. Dot-sourced so the callbacks run in THIS scope, where the mocks of
	# Set-WindowLayouts, Snap-AllWindows, Move-WindowToVirtualDesktop and Loading-Spinner are
	# visible - resolved to the module they would call the module's real functions instead.
	. "$FunctionsPath\New-WindowClaimSet.ps1"
	. "$FunctionsPath\New-WorkspaceLayoutPipelineState.ps1"
	. "$FunctionsPath\Move-StableWindowEarly.ps1"
	. "$FunctionsPath\Invoke-ReadyDesktopPass.ps1"
	# The tab-aware browser step reads real browser windows; dot-sourced only so the mock below
	# is built from its current parameter block, never run for real.
	. "$FunctionsPath\Sync-BrowserLayoutTab.ps1"

	function Remove-PositionedWindowHandles { }
	# The positioned-window tracking reset (Window module state). Stubbed so Mock attaches in
	# this script scope, where the dot-sourced Set-WorkspaceWindowLayout resolves it.
	function Initialize-PositionedWindowTracking { }
	function Verify-WindowPlacement { $true }
	# The rerun-command store (Window module state); stubbed so the escalation tests control it.
	function Get-WorkspaceRerunCommand { }
	# Stub so Mock can attach without loading the whole Window module; the real
	# validator has its own suite (Test-FancyZonesConfiguration.Tests.ps1).
	function Test-FancyZonesConfiguration { [PSCustomObject]@{ Valid = $true; Errors = @(); Warnings = @() } }

	# The Window module's virtual-desktop adapter, stubbed so Mock attaches in this script scope
	# instead of the module (the desktop-manager calls the layout makes all go through it).
	function Get-VirtualDesktopCount { 1 }
	function Switch-VirtualDesktop { param([int]$Index, [int]$TimeoutMs, [int]$MaxAttempts) $true }
	function Invoke-VirtualDesktopOperation { param([scriptblock]$Operation, [string]$Label, [int]$MaxAttempts, [int]$InitialDelayMs, [switch]$Probe) & $Operation }
}

Describe "Set-WorkspaceWindowLayout" {
	# The baseline mocks are created ONCE for the whole Describe instead of before every test:
	# none of them reads per-test state, a test that needs different behavior re-mocks the
	# command in its own scope (which wins), and Should -Invoke still counts calls per It.
	# Rebuilding these 37 mocks before each of the file's tests was most of its run time.
	BeforeAll {
		Mock Write-Host { }
		Mock Loading-Spinner { }
		Mock Get-MonitorInfo { @() }
		Mock DetermineMachineType { 'PC' }
		Mock Test-Path { $false }
		Mock Import-PowerShellDataFile { @{} }
		Mock Apply-FancyZones { }
		Mock Get-WindowHandle { @() }
		Mock Ensure-WindowsFormsLoaded { }
		Mock Add-Type { }
		Mock Set-WindowLayouts { }
		Mock Get-CurrentLayout { $null }
		Mock Save-CurrentLayout { }
		Mock Wait-ForWorkspaceWindows { @() }
		Mock Resize-PositionedWindows { @{ FailedWindows = @() } }
		Mock Confirm-WorkspaceWindowPositions { @{ Success = $true } }
		Mock Initialize-WorkspaceWindowLayoutRerun { $true }
		Mock Start-FancyZones { $true }
		Mock ReRun-LastCommand { }
		# See the dot-source note above: the out-of-process mirror only, never the Process-scope
		# markers the assertions below read.
		Mock Get-WorkspaceRerunMirror { $null }
		Mock Set-WorkspaceRerunMirror { }
		Mock Get-WorkspaceRerunCommand { $null }
		Mock Resize-Windows { }
		Mock Move-WindowToVirtualDesktop { $true }
		Mock Remove-VirtualDesktops { $true }
		Mock Ensure-VirtualDesktops { $true }
		Mock Snap-AllWindows { $true }
		Mock Remove-PositionedWindowHandles { }
		Mock Stop-Process { }
		Mock Visualize-Layouts { }
		Mock Switch-VirtualDesktop { $true }
		# Skips the RPC preflight, as the Get-Command mock below used to.
		Mock Import-VirtualDesktopModule { $false }
		Mock Get-MonitorSpecs { @{} }
		Mock Set-Location { }
		Mock Get-Command { $null }
		Mock Start-Sleep { }
		Mock Test-FancyZonesConfiguration { [PSCustomObject]@{ Valid = $true; Errors = @(); Warnings = @() } }
		Mock Sync-BrowserLayoutTab { [PSCustomObject]@{ TabAwareProcessNames = @(); Selected = 0; Unmatched = @() } }
	}

	BeforeEach {
		$script:MachineSpecificPaths = @{
			Projects = @{
				Self = @{
					Layouts = 'C:\Layouts'
				}
			}
		}

		# The function reads its configuration through Get-ConfigSetting, which reads the GLOBAL
		# configuration - and an It block that sets it leaks the value into every later test in
		# this file. Reset it per test so layout-set overrides and small-display settings stay
		# hermetic.
		$global:Configuration = @{
			SimpleLayoutWorkspaces = @()
		}

		$env:WORKSPACE_RERUN_COUNT = $null
		# Rerun state is mirrored at User scope ("value|timestamp", 10-min TTL) to survive
		# terminal respawns - clear BOTH scopes so tests stay hermetic and never leak real
		# User-scope environment values onto the machine running the suite.
		#
		# The User-scope clear is read-guarded. Writing a User-scope variable broadcasts
		# WM_SETTINGCHANGE to every top-level window and blocks on the slowest one (~700ms a
		# call here), while the matching read is a plain registry lookup (~2ms). Clearing a
		# variable that is already absent is a no-op, so the guard leaves the end state
		# identical and takes ~54s off the suite. Same read-before-clear shape the function
		# under test uses for its own mirror (Set-WorkspaceWindowLayout.ps1:151-153).
		foreach ($rerunVar in 'WORKSPACE_RERUN_COUNT', 'WORKSPACE_WINDOW_ONLY_RETRY', 'WORKSPACE_WINDOW_ONLY_RETRY_TITLE', 'WORKSPACE_WINDOW_ONLY_RETRY_PROCESS') {
			[Environment]::SetEnvironmentVariable($rerunVar, $null, 'Process')
			if (-not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($rerunVar, 'User'))) {
				[Environment]::SetEnvironmentVariable($rerunVar, $null, 'User')
			}
		}

		# The real Snap-AllWindows resets this at its start; the global mock does not, so a
		# failed result would otherwise leak between tests and drive the in-process retry
		# loop through all its attempts in unrelated tests.
		$script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 0; FailedWindows = @() }
	}

	AfterAll {
		# Leave the machine clean: tests exercise the escalation path, which persists rerun
		# state at User scope. Read-guarded for the same reason as the BeforeEach clear above.
		foreach ($rerunVar in 'WORKSPACE_RERUN_COUNT', 'WORKSPACE_WINDOW_ONLY_RETRY', 'WORKSPACE_WINDOW_ONLY_RETRY_TITLE', 'WORKSPACE_WINDOW_ONLY_RETRY_PROCESS') {
			[Environment]::SetEnvironmentVariable($rerunVar, $null, 'Process')
			if (-not [string]::IsNullOrEmpty([Environment]::GetEnvironmentVariable($rerunVar, 'User'))) {
				[Environment]::SetEnvironmentVariable($rerunVar, $null, 'User')
			}
		}
	}

	It "aborts the open when FancyZones configuration errors affect this workspace's layouts" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Monitors = @{ Primary = @{ VirtualDesktopLayouts = @{ 1 = "One" } } }
				Layout   = @(@{ ProcessName = "Code"; Zone = "Left"; Monitor = "Primary"; DesktopNumber = 1 })
			}
		}
		Mock Test-FancyZonesConfiguration {
			[PSCustomObject]@{
				Valid    = $false
				Errors   = @([PSCustomObject]@{ Layout = "One"; Message = "Layout 'One': broken for test" })
				Warnings = @()
			}
		}
		Mock Write-LogError { }

		Set-WorkspaceWindowLayout -WorkspaceName "TestWorkspace"

		Should -Invoke Apply-FancyZones -Times 0
		Should -Invoke Write-LogError -ParameterFilter { $Message -match "aborting layout" }
	}

	It "continues the open when FancyZones configuration errors only touch unrelated layouts" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Monitors = @{ Primary = @{ VirtualDesktopLayouts = @{ 1 = "One" } } }
				Layout   = @(@{ ProcessName = "Code"; Zone = "Left"; Monitor = "Primary"; DesktopNumber = 1 })
			}
		}
		Mock Test-FancyZonesConfiguration {
			[PSCustomObject]@{
				Valid    = $false
				Errors   = @([PSCustomObject]@{ Layout = "SomeOtherLayout"; Message = "Layout 'SomeOtherLayout': broken for test" })
				Warnings = @()
			}
		}
		Mock Write-LogError { }

		Set-WorkspaceWindowLayout -WorkspaceName "TestWorkspace"

		Should -Invoke Write-LogError -Times 0 -ParameterFilter { $Message -match "aborting layout" }
	}

	It "uses Machine machine-specific workspace layout when primary monitor is small" {
		$global:Configuration = @{ SmallDisplayMachineType = 'Machine' }
		Mock Get-MonitorInfo {
			@([PSCustomObject]@{ IsPrimary = $true; Width = 1920; Height = 1080 })
		}
		Mock Test-Path {
			$Path -eq 'C:\Layouts\Machine\MyWorkspace_Machine.psd1'
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		Should -Invoke DetermineMachineType -Times 1 -Exactly
		Should -Invoke Import-PowerShellDataFile -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Layouts\Machine\MyWorkspace_Machine.psd1' }
	}

	It "reads layouts from the configured override layout set instead of the machine's own folder" {
		$global:Configuration = @{ LayoutMachineTypeOverrides = @{ PC = 'Temp' } }
		Mock Test-Path {
			$Path -eq 'C:\Layouts\Temp\MyWorkspace_Temp.psd1'
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		# The override replaces the machine type in BOTH halves of the path - folder and suffix.
		Should -Invoke Import-PowerShellDataFile -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Layouts\Temp\MyWorkspace_Temp.psd1' }
	}

	It "prefers the override layout set over the small-display layout set" {
		# Both candidate files "exist", so the assertion proves which one was chosen rather than
		# which one happened to be present.
		$global:Configuration = @{
			LayoutMachineTypeOverrides = @{ PC = 'Temp' }
			SmallDisplayMachineType    = 'Machine'
		}
		Mock Get-MonitorInfo {
			@([PSCustomObject]@{ IsPrimary = $true; Width = 1920; Height = 1080 })
		}
		Mock Test-Path { $true }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		Should -Invoke Import-PowerShellDataFile -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Layouts\Temp\MyWorkspace_Temp.psd1' }
	}

	It "ignores an empty override entry and uses the machine's own layout set" {
		$global:Configuration = @{ LayoutMachineTypeOverrides = @{ PC = '' } }
		Mock Test-Path { $true }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		Should -Invoke Import-PowerShellDataFile -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Layouts\PC\MyWorkspace_PC.psd1' }
	}

	It "returns before importing when explicit layout path does not exist" {
		Mock Test-Path { $false }

		Set-WorkspaceWindowLayout -LayoutPath 'C:\Missing\Layout.psd1'

		Should -Invoke Import-PowerShellDataFile -Times 0
	}

	It "skips desktop reset when current desktop count already matches required count" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
							2 = 'Two'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 2 }
		Mock Wait-ForWorkspaceWindows { @() }
		Mock Verify-WindowPlacement { $true }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		Should -Invoke Remove-VirtualDesktops -Times 0
		Should -Invoke Ensure-VirtualDesktops -Times 0 -ParameterFilter { $Count -eq 2 }
		Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $DesktopCount -eq 2 }
	}

	It "publishes a phase record for Get-WorkspaceLayoutTimings covering the pipeline it ran" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } }
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Wait-ForWorkspaceWindows { @() }
		$script:LastWorkspaceLayoutTimings = $null

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		$timings = $script:LastWorkspaceLayoutTimings
		$timings | Should -Not -BeNullOrEmpty
		$timings.Workspace | Should -Be 'MyWorkspace'
		$timings.Outcome | Should -Be 'Applied'
		$timings.Attempts | Should -Be 1
		$timings.Alongside | Should -BeFalse
		$timings.TotalSeconds | Should -BeGreaterOrEqual 0
		foreach ($phase in 'Preamble', 'Desktops', 'FancyZones', 'Wait', 'Normalize', 'Position', 'Snap', 'Verify', 'Save') {
			@($timings.Phases.Keys) | Should -Contain $phase
		}
		# One clean pass: nothing was retried.
		@($timings.Phases.Keys) | Should -Not -Contain 'Retry'
	}

	It "publishes an Aborted record when the layout file is missing" {
		Mock Test-Path { $false }
		$script:LastWorkspaceLayoutTimings = $null

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		$script:LastWorkspaceLayoutTimings | Should -Not -BeNullOrEmpty
		$script:LastWorkspaceLayoutTimings.Outcome | Should -Be 'Aborted'
		$script:LastWorkspaceLayoutTimings.Attempts | Should -Be 0
	}

	It "in alongside mode adds required desktops and performs cleanup pass" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
							2 = 'Two'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Wait-ForWorkspaceWindows { @() }
		Mock Verify-WindowPlacement { $true }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside -DesktopOffset 2

		Should -Invoke Remove-VirtualDesktops -Times 1 -Exactly
		Should -Invoke Ensure-VirtualDesktops -Times 1 -Exactly -ParameterFilter { $Count -eq 4 }
		Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $DesktopOffset -eq 2 -and $DesktopCount -eq 2 }
		Should -Invoke Snap-AllWindows -Times 1 -Exactly -ParameterFilter { $DesktopOffset -eq 0 -and $DesktopCount -eq 2 }
	}

	It "in alongside mode verifies only the entries this pass placed, excluding pre-existing windows" {
		# Alongside used to report unconditional success, which disabled the retry loop and let
		# Save-CurrentLayout persist a starved run as the truth - the next open then pinned
		# windows to those wrong zones. It verifies now, scoped to what this pass claimed.
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Browser'; DesktopNumber = 1; Zone = 'Left'; Monitor = 'MonitorA' }
					@{ ProcessName = 'Browser'; DesktopNumber = 1; Zone = 'Right'; Monitor = 'MonitorA' }
				)
				Monitors = @{
					MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } }
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		# Only the first entry found a window this open created - the second was starved.
		Mock Set-WindowLayouts {
			@(
				[PSCustomObject]@{
					Status      = 'Configured'
					Handle      = [IntPtr]0xB1001
					ExpectedX   = 0
					LayoutEntry = @{ ProcessName = 'chrome'; DesktopNumber = 1; Zone = 'Left'; Monitor = 'MonitorA' }
				}
				[PSCustomObject]@{ Status = 'Not Found' }
			)
		}
		Mock Write-LogWarning { }

		$existingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
		[void]$existingHandles.Add([IntPtr]0xB1999)

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside -PreCapturedExistingWindows $existingHandles

		Should -Invoke Confirm-WorkspaceWindowPositions -Times 1 -Exactly -ParameterFilter {
			$LayoutConfig.Count -eq 1 -and
			$LayoutConfig[0].Zone -eq 'Left' -and
			$ExcludeWindowHandles.Contains([IntPtr]0xB1999)
		}
		# The shortfall is reported instead of passing silently.
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -match 'Layout short by 1 window' }
	}

	It "in alongside mode skips verification entirely when nothing was placed" {
		# Nothing to re-place, so a retry could only pay for FancyZones restarts that cannot
		# conjure windows - the shortfall warning is the report.
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(@{ ProcessName = 'Browser'; DesktopNumber = 1; Zone = 'Left'; Monitor = 'MonitorA' })
				Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Not Found' }) }
		Mock Write-LogWarning { }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside

		Should -Invoke Confirm-WorkspaceWindowPositions -Times 0
	}

	It "in alongside mode skips existing windows during the early move callback" {
		$existingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
		[void]$existingHandles.Add([IntPtr]101)

		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Wait-ForWorkspaceWindows {
			param($LayoutConfig, $TimeoutSeconds, $OnWindowStable)

			& $OnWindowStable $LayoutConfig[0] ([PSCustomObject]@{
					Handle = [IntPtr]101
					Title  = 'Existing Code'
				})

			@{
				Success      = $true
				WindowStates = @{}
			}
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside -PreCapturedExistingWindows $existingHandles

		Should -Invoke Move-WindowToVirtualDesktop -Times 0 -Exactly
	}

	It "triggers auto-rerun on verification failure in non-alongside mode" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts {
			@(
				[PSCustomObject]@{ Status = 'Configured' }
			)
		}
		Mock Confirm-WorkspaceWindowPositions {
			@{
				Success  = $false
				Total    = 1
				Failures = @(
					[PSCustomObject]@{
						Handle      = [IntPtr]99
						WindowTitle = 'Code'
						Expected    = '(0,0) 100x100'
						Actual      = '(10,10) 90x90'
					}
				)
			}
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		# One initial pass + one in-process retry verify against the full config before
		# the terminal respawn is considered.
		Should -Invoke Confirm-WorkspaceWindowPositions -Times 2 -Exactly
		# The in-process retry force-restarts FancyZones and the escalation path
		# force-restarts it once more before the respawn (2 total).
		Should -Invoke Start-FancyZones -Times 2 -Exactly -ParameterFilter { $ForceRestart }
		Should -Invoke Initialize-WorkspaceWindowLayoutRerun -Times 1 -Exactly -ParameterFilter { $WindowOnlyRetry }
		Should -Invoke ReRun-LastCommand -Times 1 -Exactly
		# The mocked ReRun-LastCommand RETURNS (a real respawn ends the process via
		# [Environment]::Exit) - reaching code after it means the respawn did not happen,
		# so the one-shot retry markers must have been cleared.
		[Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', 'Process') | Should -BeNullOrEmpty
	}

	It "retries a snap failure once after a FancyZones reset, then stops without a rerun" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts {
			@(
				[PSCustomObject]@{ Status = 'Configured' }
			)
		}
		Mock Snap-AllWindows {
			$script:LastSnapAllWindowsResult = [PSCustomObject]@{
				SnappedCount  = 0
				FailedWindows = @(
					[PSCustomObject]@{
						Handle      = [IntPtr]99
						WindowTitle = 'Code'
						ProcessName = 'Code'
						Expected    = '(0,0) 100x100'
						Actual      = '(10,10) 90x90'
						Error       = 'Snap failed after retries'
					}
				)
			}
		}

		Mock Write-LogError { }
		# This run is itself a rerun: stopping must not leave its count for the next open.
		[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COUNT', '1', 'Process')

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		# The snap pass here spent no reset, so one retry follows, and it begins with the reset.
		Should -Invoke Confirm-WorkspaceWindowPositions -Times 0
		Should -Invoke Snap-AllWindows -Times 2 -Exactly
		Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
		# Then it is over: the window is named, no shell is respawned and no marker is left.
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like 'Stopped: `[Code`]*' }
		Should -Invoke Initialize-WorkspaceWindowLayoutRerun -Times 0 -Exactly
		Should -Invoke ReRun-LastCommand -Times 0 -Exactly
		Should -Invoke Save-CurrentLayout -Times 0 -Exactly
		[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'Process') | Should -BeNullOrEmpty
		[Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', 'Process') | Should -BeNullOrEmpty
		$script:LastWorkspaceLayoutTimings.Outcome | Should -Be 'Stopped'
	}

	It "stops right away when the snap pass already spent the FancyZones reset" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 })
				Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
		$script:resetAnswers = @()
		Mock Snap-AllWindows {
			# Asks twice, as two windows would: the open gives its reset out once.
			$script:resetAnswers += & $ZoneReset 'snap exhausted for [Code]'
			$script:resetAnswers += & $ZoneReset 'snap exhausted for [Terminal]'
			$script:LastSnapAllWindowsResult = [PSCustomObject]@{
				SnappedCount  = 0
				FailedWindows = @([PSCustomObject]@{ Handle = [IntPtr]99; WindowTitle = 'Code'; ProcessName = 'Code'; Expected = '(0,0) 100x100'; Actual = '(10,10) 90x90'; Error = 'Snap FAILED' })
			}
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		$script:resetAnswers | Should -Be @($true, $false)
		Should -Invoke Snap-AllWindows -Times 1 -Exactly
		Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
		Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $Force }
		Should -Invoke ReRun-LastCommand -Times 0 -Exactly
	}

	It "does not auto-rerun on error in alongside mode" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts { throw 'layout failure' }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside

		Should -Invoke Start-FancyZones -Times 0
		Should -Invoke Initialize-WorkspaceWindowLayoutRerun -Times 0
		Should -Invoke ReRun-LastCommand -Times 0
	}

	Context "Rerun state inherited from the registry by a respawned shell" {
		# Windows Terminal generates a new environment block for every session it starts, built
		# from the registry, so the shell a rerun respawns into never sees the plain process-scoped
		# values the escalating run wrote - its process copies ARE the User-scope mirror values,
		# stamp included ("1|<unix-timestamp>"). Read as plain, that stamp went into the [int]
		# cast of the rerun counter (which threw in the escalation path and once more in the catch
		# block) and made the window-only marker compare unequal to '1' on every respawn. These
		# tests give the process copies exactly that shape and let the (mocked) mirror decide.
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
			Mock Set-WindowLayouts {
				@(
					[PSCustomObject]@{ Status = 'Configured' }
				)
			}
			Mock Write-LogError { }
			# The same unverifiable window every time: one initial pass plus one in-process
			# retry, then the escalation that reads the counter.
			$script:FailedVerification = @{
				Success  = $false
				Total    = 1
				Failures = @(
					[PSCustomObject]@{
						Handle      = [IntPtr]99
						WindowTitle = 'Code'
						Expected    = '(0,0) 100x100'
						Actual      = '(10,10) 90x90'
					}
				)
			}
			$script:RegistryStamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
		}

		It "escalates from the mirrored rerun count when the process copy carries the registry stamp" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COUNT', "1|$script:RegistryStamp", 'Process')
			Mock Get-WorkspaceRerunMirror { if ($Name -eq 'WORKSPACE_RERUN_COUNT') { '1' } }
			Mock Confirm-WorkspaceWindowPositions { $script:FailedVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# One rerun is already spent, so this is attempt 2 of 2: it escalates once more and
			# hands the next shell the incremented count - through both copies, as always.
			Should -Invoke Write-LogError -Times 0
			Should -Invoke ReRun-LastCommand -Times 1 -Exactly
			[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'Process') | Should -Be '2'
			Should -Invoke Set-WorkspaceRerunMirror -Times 1 -Exactly -ParameterFilter { $Name -eq 'WORKSPACE_RERUN_COUNT' -and $Value -eq '2' }
		}

		It "stops at the rerun cap read from the mirror when the process copy carries the registry stamp" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COUNT', "2|$script:RegistryStamp", 'Process')
			Mock Get-WorkspaceRerunMirror { if ($Name -eq 'WORKSPACE_RERUN_COUNT') { '2' } }
			Mock Confirm-WorkspaceWindowPositions { $script:FailedVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke ReRun-LastCommand -Times 0
			Should -Invoke Initialize-WorkspaceWindowLayoutRerun -Times 0
			# The cap clears the counter in both copies so the next manual open starts from zero.
			[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'Process') | Should -BeNullOrEmpty
			Should -Invoke Set-WorkspaceRerunMirror -Times 1 -Exactly -ParameterFilter { $Name -eq 'WORKSPACE_RERUN_COUNT' -and [string]::IsNullOrEmpty($Value) }
		}

		It "starts counting from the mirror when the stamped process copy is stale and the mirror is gone" {
			# A long-lived host (windowingBehavior "useAnyExisting") hands every new tab the registry
			# snapshot taken when the host started. Once the mirror it copied has been consumed or has
			# aged out, that copy is history and must not reopen the count at 1 - the default mirror
			# mock (nothing valid persisted) is the whole truth here.
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COUNT', "1|$($script:RegistryStamp - 3600)", 'Process')
			Mock Confirm-WorkspaceWindowPositions { $script:FailedVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogError -Times 0
			Should -Invoke ReRun-LastCommand -Times 1 -Exactly
			[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'Process') | Should -Be '1'
		}

		It "still prefers a plain process copy the running shell wrote itself" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COUNT', '1', 'Process')
			Mock Confirm-WorkspaceWindowPositions { $script:FailedVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke ReRun-LastCommand -Times 1 -Exactly
			[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'Process') | Should -Be '2'
		}

		It "honors the window-only retry marker from the mirror when the process copies carry the registry stamp" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', "1|$script:RegistryStamp", 'Process')
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY_TITLE', "Code|$script:RegistryStamp", 'Process')
			Mock Get-WorkspaceRerunMirror {
				switch ($Name) {
					'WORKSPACE_WINDOW_ONLY_RETRY' { '1' }
					'WORKSPACE_WINDOW_ONLY_RETRY_TITLE' { 'Code' }
				}
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# The respawned run must force the zone re-apply - the grid it escalated over was wrong -
			# and consume the one-shot markers, stamped process copies included, so the next open in
			# this shell is a plain one.
			Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $Force }
			[Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', 'Process') | Should -BeNullOrEmpty
			[Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY_TITLE', 'Process') | Should -BeNullOrEmpty
		}
	}

	Context "Tab-aware browser entries" {
		# A browser window's title shows only its active tab. For a tab-aware browser the layout
		# selects the tab an entry names (Sync-BrowserLayoutTab) in every mode and before every
		# retry, instead of sending Ctrl+1, and names a tab that is open nowhere.
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Browser'; WindowTitle = '*MyRepo*'; DesktopNumber = 1 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
			Mock Write-LogWarning { }
			Mock Write-LogDebug { }
			Mock Write-LogError { }
			$script:MissingTabVerification = @{
				Success  = $false
				Total    = 1
				Failures = @(
					[PSCustomObject]@{
						Handle      = [IntPtr]::Zero
						WindowTitle = '(firefox) - *MyRepo*'
						LayoutEntry = '(firefox) - *MyRepo*'
						Expected    = '(0,0) 100x100'
						Actual      = 'Window not found'
					}
				)
			}
		}

		It "selects the entries' tabs after the wait" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly -ParameterFilter {
				@($LayoutEntries | Where-Object { $_.WindowTitle -eq '*MyRepo*' }).Count -eq 1
			}
		}

		It "selects the entries' tabs in window-only retry mode, where the wait is skipped" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', '1', 'Process')

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Wait-ForWorkspaceWindows -Times 0
			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly
		}

		It "selects the entries' tabs again before the in-process retry" {
			Mock Confirm-WorkspaceWindowPositions { $script:MissingTabVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# One initial pass + one in-process retry.
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 2 -Exactly
			Should -Invoke Sync-BrowserLayoutTab -Times 2 -Exactly
		}

		It "names the tab that is open nowhere instead of reporting the window not found" {
			Mock Sync-BrowserLayoutTab {
				[PSCustomObject]@{
					TabAwareProcessNames = @('firefox')
					Selected             = 0
					Unmatched            = @([PSCustomObject]@{ WindowTitle = '*MyRepo*'; ProcessNames = @('Browser', '(firefox)'); Browsers = @('Firefox') })
				}
			}
			Mock Confirm-WorkspaceWindowPositions { $script:MissingTabVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogWarning -ParameterFilter { $Message -like '*No tab matching `[`*MyRepo`*`] in any `[Firefox`] window*' }
			Should -Invoke Write-LogWarning -Times 0 -ParameterFilter { $Message -like '*Actual*Window not found*' }
		}

		It "keeps another program's entry with the same title reported as not found" {
			Mock Sync-BrowserLayoutTab {
				[PSCustomObject]@{
					TabAwareProcessNames = @('firefox')
					Selected             = 0
					Unmatched            = @([PSCustomObject]@{ WindowTitle = '*MyRepo*'; ProcessNames = @('Browser', '(firefox)'); Browsers = @('Firefox') })
				}
			}
			Mock Confirm-WorkspaceWindowPositions {
				@{
					Success  = $false
					Total    = 1
					Failures = @([PSCustomObject]@{ Handle = [IntPtr]::Zero; WindowTitle = 'Code - *MyRepo*'; LayoutEntry = 'Code - *MyRepo*'; Expected = '(0,0) 100x100'; Actual = 'Window not found' })
				}
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogWarning -Times 0 -ParameterFilter { $Message -like '*No tab matching*' }
		}

		It "says when the tab is open, but only in a window that serves another entry" {
			Mock Sync-BrowserLayoutTab {
				[PSCustomObject]@{
					TabAwareProcessNames = @('firefox')
					Selected             = 0
					Unmatched            = @([PSCustomObject]@{ WindowTitle = '*MyRepo*'; ProcessNames = @('Browser', '(firefox)'); Browsers = @('Firefox'); ServedElsewhere = $true })
				}
			}
			Mock Confirm-WorkspaceWindowPositions { $script:MissingTabVerification }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogWarning -ParameterFilter { $Message -like '*Tab matching `[`*MyRepo`*`] is open only in a `[Firefox`] window that serves another entry*' }
			Should -Invoke Write-LogWarning -Times 0 -ParameterFilter { $Message -like '*No tab matching*' }
		}

		It "leaves a tab-aware browser's windows out of the Ctrl+1 first-tab step" {
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]42; ProcessName = 'firefox'; Title = 'Other page - Mozilla Firefox' }) }
			Mock Sync-BrowserLayoutTab { [PSCustomObject]@{ TabAwareProcessNames = @('firefox'); Selected = 0; Unmatched = @() } }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogDebug -Times 0 -ParameterFilter { $Message -like '*Processing browser window*' }
		}

		It "keeps the Ctrl+1 first-tab step for a tab-aware browser window whose tabs could not be read" {
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]42; ProcessName = 'firefox'; Title = 'Other page - Mozilla Firefox' }) }
			Mock Sync-BrowserLayoutTab { [PSCustomObject]@{ TabAwareProcessNames = @('firefox'); Selected = 0; Unmatched = @(); UnreadableHandles = @([IntPtr]42) } }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*Processing browser window*' }
		}

		It "keeps every window that existed before an alongside open out of the tab sync" {
			# Another workspace's browser window: the alongside layout never places it, so the sync
			# must not switch its tab either.
			$existingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existingHandles.Add([IntPtr]0xB1999)

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside -PreCapturedExistingWindows $existingHandles

			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly -ParameterFilter {
				$ExcludeHandles -and $ExcludeHandles.Contains([IntPtr]0xB1999)
			}
		}

		It "lets the tab sync use the windows that existed before a plain open" {
			# A plain open reuses the windows already open, so their tabs may be selected.
			$existingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existingHandles.Add([IntPtr]0xB1999)

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PreCapturedExistingWindows $existingHandles

			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly -ParameterFilter {
				-not ($ExcludeHandles -and $ExcludeHandles.Contains([IntPtr]0xB1999))
			}
		}

		It "keeps protected windows out of the tab sync" {
			$protected = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$protected.Add([IntPtr]0xB1777)

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles $protected

			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly -ParameterFilter {
				$ExcludeHandles -and $ExcludeHandles.Contains([IntPtr]0xB1777)
			}
		}

		It "passes the browser configuration to the tab sync" {
			$global:Configuration.Universal = @{ Browsers = @{ Firefox = @{ TabAware = $true } } }
			$global:Configuration.BrowserGroupMatching = @{ BrowserProcessNames = @{ Firefox = 'firefox' }; TabAware = @{ TabReadMilliseconds = 250 } }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Sync-BrowserLayoutTab -ParameterFilter {
				$Browsers.Firefox.TabAware -eq $true -and $BrowserProcessNames.Firefox -eq 'firefox' -and $TabReadMilliseconds -eq 250
			}
		}

		It "keeps the Ctrl+1 first-tab step for a browser that is not tab-aware" {
			Mock Get-WindowHandle { @([PSCustomObject]@{ Handle = [IntPtr]42; ProcessName = 'firefox'; Title = 'Other page - Mozilla Firefox' }) }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Write-LogDebug -Times 1 -Exactly -ParameterFilter { $Message -like '*Processing browser window*' }
		}
	}

	Context "Window-only retry and the virtual desktops" {
		# The window-only marker outlives the run that wrote it (its mirror lives 10 minutes and
		# the next open of any workspace consumes it), so the open that honors it can follow a
		# Kill-All that collapsed the desktops to one. Keeping "the current desktops" then kept a
		# single desktop under a three-desktop layout: every move was out of range, the run
		# escalated again, and each rerun started from the same single desktop.
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
						@{ ProcessName = 'Browser'; WindowTitle = '*'; DesktopNumber = 3 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
								2 = 'One'
								3 = 'One'
							}
						}
					}
				}
			}
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
			Mock Write-LogWarning { }
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', '1', 'Process')
		}

		It "creates the desktops the layout needs when fewer exist" {
			Mock Get-VirtualDesktopCount { 1 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Ensure-VirtualDesktops -Times 1 -Exactly -ParameterFilter { $Count -eq 3 }
			Should -Invoke Remove-VirtualDesktops -Times 0
			# Still a window-only retry: the zone layouts are force-reapplied and the wait is skipped.
			Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $Force }
			Should -Invoke Wait-ForWorkspaceWindows -Times 0
		}

		It "counts the desktop offset into what it creates" {
			Mock Get-VirtualDesktopCount { 2 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -DesktopOffset 2

			Should -Invoke Ensure-VirtualDesktops -Times 1 -Exactly -ParameterFilter { $Count -eq 5 }
		}

		It "never removes desktops that are already there" {
			Mock Get-VirtualDesktopCount { 5 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Ensure-VirtualDesktops -Times 0
			Should -Invoke Remove-VirtualDesktops -Times 0
		}

		It "escalates when the missing desktops cannot be created" {
			Mock Get-VirtualDesktopCount { 1 }
			Mock Ensure-VirtualDesktops { $false }
			Mock Write-LogError { }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# No layout pass against a single desktop; the failure takes the usual escalation.
			Should -Invoke Set-WindowLayouts -Times 0
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*virtual desktops*' }
			Should -Invoke ReRun-LastCommand -Times 1 -Exactly
		}
	}

	It "never sleeps between positioning and the snap pass, and forwards the snap desktop parameters" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
							2 = 'Two'
							3 = 'Three'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 3 }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -DesktopOffset 5 -SnapDelayMs 25

		# SnapDelayMs is the simple-layout path's per-window delay. The workspace flow used to
		# sleep it once between positioning and the snap pass, which did nothing: every
		# SetWindowPos is already settled and every snap is verified with Wait-WindowRect.
		Should -Invoke Start-Sleep -Times 0 -Exactly -ParameterFilter { $Milliseconds -eq 25 }
		# Offset 0 even with -DesktopOffset 5: the tracked desktop numbers Snap-AllWindows
		# reads already have the offset folded in (Set-WindowLayouts adds it before calling
		# Add-PositionedWindow), and Snap-AllWindows adds it again. Forwarding the real offset
		# double-applied it and sent the snap pass to a desktop no window was on.
		Should -Invoke Snap-AllWindows -Times 1 -Exactly -ParameterFilter { $DesktopOffset -eq 0 -and $DesktopCount -eq 3 }
	}

	It "reads CurrentLayout.txt and forwards a pinned handle map to Set-WindowLayouts, then records the layout on success" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		# Clean snap result so the standard success path is reached (the global mock leaves
		# $script:LastSnapAllWindowsResult untouched, which can leak a failed result from a
		# prior test; the real Snap-AllWindows always resets it at its start).
		Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }
		Mock Get-CurrentLayout {
			@{
				Windows = @(
					@{ Handle = 4242; ProcessId = 10; ProcessName = 'Code'; Desktop = 1; Monitor = 'Primary'; Zone = 'Left' }
				)
			}
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		# Keyed per layout entry: a record written before slots existed is slot 1.
		Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
			$null -ne $Claims.PinnedMap -and $Claims.PinnedMap.ContainsKey('1|Primary|Left|1')
		}
		Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter { $Workspace -eq 'MyWorkspace' }
	}

	It "does not write CurrentLayout.txt when verification fails (failure path)" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
		# Clean snap result so the flow reaches verification (rather than the snap-failure branch).
		Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }
		Mock Confirm-WorkspaceWindowPositions {
			@{
				Success  = $false
				Total    = 1
				Failures = @([PSCustomObject]@{ Handle = [IntPtr]99; WindowTitle = 'Code'; Expected = '(0,0) 100x100'; Actual = '(10,10) 90x90' })
			}
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

		Should -Invoke Save-CurrentLayout -Times 0 -Exactly
	}

	It "in alongside mode skips per-window normalization when no new windows are detected" {
		$existingHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
		[void]$existingHandles.Add([IntPtr]101)

		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Get-WindowHandle {
			@([PSCustomObject]@{ Handle = [IntPtr]101; Title = 'Code'; ProcessId = 1234 })
		}

		Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside -PreCapturedExistingWindows $existingHandles

		Should -Invoke Resize-Windows -Times 0 -ParameterFilter { $PSBoundParameters.ContainsKey('WindowHandle') }
		Should -Invoke Set-WindowLayouts -Times 1 -Exactly
	}

	It "preserves a title-less VS Code entry as a catch-all (all VS Code windows match by process)" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; DesktopNumber = 1; Zone = 'Fullscreen'; Monitor = 'MonitorA' }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyFork'

		Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
			$codeEntry = @($LayoutConfig | Where-Object { $_.ProcessName -eq 'Code' })
			($codeEntry.Count -eq 1) -and (-not $codeEntry[0].WindowTitle)
		}
	}

	It "passes a targeted VS Code entry through unchanged (bare-name title = deterministic match)" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = '^(?=.*MyFork)(?=.*Visual Studio Code).*$'; DesktopNumber = 1 }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyFork'

		Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
			($LayoutConfig | Where-Object { $_.ProcessName -eq 'Code' }).WindowTitle -match 'MyFork'
		}
	}

	It "leaves multiple distinct VS Code entries' titles unchanged (windows split across zones)" {
		Mock Test-Path { $true }
		Mock Import-PowerShellDataFile {
			@{
				Layout   = @(
					@{ ProcessName = 'Code'; WindowTitle = 'MyFork'; DesktopNumber = 1; Zone = 'Left'; Monitor = 'MonitorA' }
					@{ ProcessName = 'Code'; WindowTitle = 'OtherProj'; DesktopNumber = 1; Zone = 'Right'; Monitor = 'MonitorA' }
				)
				Monitors = @{
					MonitorA = @{
						VirtualDesktopLayouts = @{
							1 = 'One'
						}
					}
				}
			}
		}
		Mock Get-VirtualDesktopCount { 1 }
		Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }

		Set-WorkspaceWindowLayout -WorkspaceName 'MyFork'

		Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
			(@($LayoutConfig | Where-Object { $_.WindowTitle -eq 'MyFork' }).Count -eq 1) -and
			(@($LayoutConfig | Where-Object { $_.WindowTitle -eq 'OtherProj' }).Count -eq 1)
		}
	}

	Context "ProtectedWindowHandles (preserving alongside workspaces on a plain open)" {
		# A plain rerun of workspace A with workspace B open -Alongside used to destroy B three
		# ways: the desktop resize removed B's desktops (Ensure-VirtualDesktops removes from the
		# right - exactly where alongside lives), the layout pass stole B's windows, and the
		# snapshot write dropped B's CurrentLayout section. These tests pin the protection that
		# stops each mechanism.
		BeforeAll {
			# Local stub so the self-derive test can mock the Workflow-owned function without
			# importing the Workflow module here.
			function Get-WorkspaceOpenProtection { param([string[]]$Opening, [string]$StatePath) $null }

			function New-ProtectedHandleSet {
				param([int[]]$Handle)
				$set = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
				foreach ($item in $Handle) { [void]$set.Add([IntPtr]$item) }
				$set
			}
		}

		BeforeEach {
			Mock Write-LogWarning { }
			Mock Get-WindowDesktopIndex { -1 }
			Mock Test-Path { $true }
			# One-desktop layout: small enough that any preserved alongside desktops sit above it.
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
			Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }
		}

		It "never shrinks below the desktops the protected windows stand on" {
			# A (1 desktop) reruns while B holds desktops 2-3: current 3, layout needs 1, B's
			# highest window is on index 2 => the floor is 3 and nothing may be removed.
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowDesktopIndex { 2 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Ensure-VirtualDesktops -Times 0
			Should -Invoke Remove-VirtualDesktops -Times 0
		}

		It "still grows when the layout needs more desktops than exist" {
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*'; DesktopNumber = 1 })
					Monitors = @{
						MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One'; 2 = 'Two'; 3 = 'Three'; 4 = 'Four' } }
					}
				}
			}
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowDesktopIndex { 2 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Ensure-VirtualDesktops -Times 1 -Exactly -ParameterFilter { $Count -eq 4 }
		}

		It "never shrinks when the protected windows' desktops cannot be resolved" {
			# Protected windows exist but every lookup returned -1 (enumeration hiccup). Shrinking
			# on unknown occupancy could delete the alongside workspace - keep the current count.
			Mock Get-VirtualDesktopCount { 5 }
			Mock Get-WindowDesktopIndex { -1 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Ensure-VirtualDesktops -Times 0
		}

		It "warns when a protected window sits inside this layout's own desktop range" {
			Mock Get-VirtualDesktopCount { 1 }
			Mock Get-WindowDesktopIndex { 0 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Write-LogWarning -ParameterFilter { $Message -match 'overlap' }
		}

		It "threads the protected handles into the layout pass, the verification, and the snapshot merge" {
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowDesktopIndex { 2 }
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
				$Claims -and $Claims.Protected.Contains([IntPtr]60)
			}
			# Plain-mode verification excludes the preserved windows - the layout pass was
			# forbidden from touching them, so they must not be judged either.
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 1 -Exactly -ParameterFilter {
				$ExcludeWindowHandles -and $ExcludeWindowHandles.Contains([IntPtr]60)
			}
			# The plain snapshot write merges so the preserved workspaces keep their sections.
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter { $PreserveOtherSections }
		}

		It "does not merge the snapshot on an unprotected plain open" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter { -not $PreserveOtherSections }
		}

		It "skips protected windows during the early move callback" {
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowDesktopIndex { 2 }
			Mock Wait-ForWorkspaceWindows {
				param($LayoutConfig, $TimeoutSeconds, $OnWindowStable)

				& $OnWindowStable $LayoutConfig[0] ([PSCustomObject]@{
						Handle = [IntPtr]60
						Title  = 'Preserved alongside window'
					})

				@{ Success = $true; WindowStates = @{} }
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -ProtectedWindowHandles (New-ProtectedHandleSet 60)

			Should -Invoke Move-WindowToVirtualDesktop -Times 0 -Exactly
		}

		It "self-derives protection on a standalone plain call when the Workflow function is available" {
			# The blanket Get-Command mock returns $null (hermetic default: no self-derive); this
			# test opts the one lookup back in and stubs the function it finds.
			Mock Get-Command { $true } -ParameterFilter { $Name -eq 'Get-WorkspaceOpenProtection' }
			Mock Get-WorkspaceOpenProtection {
				[PSCustomObject]@{
					Entries       = @([ordered]@{ Workspace = 'AlongsideB'; Alongside = $true })
					WindowHandles = (New-ProtectedHandleSet 60)
				}
			}
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowDesktopIndex { 2 }
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Get-WorkspaceOpenProtection -Times 1 -Exactly
			Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter {
				$Claims -and $Claims.Protected.Contains([IntPtr]60)
			}
		}

		It "never self-derives for an alongside open" {
			Mock Get-Command { $true } -ParameterFilter { $Name -eq 'Get-WorkspaceOpenProtection' }
			Mock Get-WorkspaceOpenProtection { throw 'must not be called' }
			Mock Get-VirtualDesktopCount { 1 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Alongside

			Should -Invoke Get-WorkspaceOpenProtection -Times 0
		}
	}

	Context "FancyZones reset between retries" {
		# Reproduction harness for the retry loop that could never recover.
		#
		# A snap/verification failure almost never means "the window refused to move" - it
		# means the zone grid the snap targeted was wrong. The retry used to re-run
		# position -> snap -> verify against that SAME broken grid, so all attempts failed
		# identically and the run escalated to a terminal respawn that reapplied FancyZones
		# idempotently (i.e. skipped it) and failed identically too.
		#
		# $script:FancyZonesSim models the state that actually decides whether a snap lands:
		#   Running          - the PowerToys.FancyZones process is alive
		#   ZonesApplied     - the LIVE zone grid matches the workspace layout
		#   StaleAppliedJson - applied-layouts.json claims the layout is already applied, so
		#                      Apply-FancyZones' idempotency check skips every shortcut send
		#                      while the live grid stays wrong (a "jumbled" FancyZones)
		BeforeEach {
			$script:FancyZonesSim = @{
				Running          = $true
				ZonesApplied     = $true
				StaleAppliedJson = $false
				CrashOnNextSnap  = $false
				ForcedApplies    = 0
			}

			Mock Start-FancyZones {
				if ($ForceRestart) {
					# A restarted FancyZones reloads applied-layouts.json but does NOT
					# re-assert the live grid - the layout shortcuts must be re-sent.
					$script:FancyZonesSim.Running = $true
					$script:FancyZonesSim.ZonesApplied = $false
				}
				elseif (-not $script:FancyZonesSim.Running) {
					$script:FancyZonesSim.Running = $true
					$script:FancyZonesSim.ZonesApplied = $false
				}
				$true
			}

			Mock Apply-FancyZones {
				# The real function starts FancyZones itself before applying anything.
				$script:FancyZonesSim.Running = $true

				if ($Force) {
					$script:FancyZonesSim.ForcedApplies++
					$script:FancyZonesSim.ZonesApplied = $true
				}
				elseif (-not $script:FancyZonesSim.StaleAppliedJson) {
					$script:FancyZonesSim.ZonesApplied = $true
				}
				# else: every monitor reports "Already Applied" and nothing is sent.
			}

			Mock Snap-AllWindows {
				if ($script:FancyZonesSim.CrashOnNextSnap) {
					$script:FancyZonesSim.CrashOnNextSnap = $false
					$script:FancyZonesSim.Running = $false
					$script:FancyZonesSim.ZonesApplied = $false
				}

				$script:LastSnapAllWindowsResult = if ($script:FancyZonesSim.Running -and $script:FancyZonesSim.ZonesApplied) {
					[PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() }
				}
				else {
					[PSCustomObject]@{
						SnappedCount  = 0
						FailedWindows = @(
							[PSCustomObject]@{
								Handle      = [IntPtr]99
								WindowTitle = 'Code'
								ProcessName = 'Code'
								Expected    = '(0,0) 100x100'
								Actual      = '(10,10) 90x90'
								Error       = 'Snap FAILED for [Code] - not at expected zone'
							}
						)
					}
				}
			}

			Mock Confirm-WorkspaceWindowPositions {
				if ($script:FancyZonesSim.Running -and $script:FancyZonesSim.ZonesApplied) {
					@{ Success = $true }
				}
				else {
					@{
						Success  = $false
						Total    = 1
						Failures = @(
							[PSCustomObject]@{
								Handle      = [IntPtr]99
								WindowTitle = 'Code'
								ProcessName = 'Code'
								Expected    = '(0,0) 100x100'
								Actual      = '(10,10) 90x90'
							}
						)
					}
				}
			}

			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
		}

		It "recovers in-process when FancyZones holds a stale zone grid that idempotency would skip" {
			$script:FancyZonesSim.ZonesApplied = $false
			$script:FancyZonesSim.StaleAppliedJson = $true

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# The retry has to re-send the layout shortcuts even though applied-layouts.json
			# claims they are already applied - that file is exactly what lies here.
			$script:FancyZonesSim.ForcedApplies | Should -BeGreaterThan 0
			$script:FancyZonesSim.ZonesApplied | Should -BeTrue
			Should -Invoke ReRun-LastCommand -Times 0
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly
		}

		It "recovers in-process when FancyZones dies during the first snap pass" {
			$script:FancyZonesSim.CrashOnNextSnap = $true

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			$script:FancyZonesSim.Running | Should -BeTrue
			$script:FancyZonesSim.ZonesApplied | Should -BeTrue
			Should -Invoke ReRun-LastCommand -Times 0
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly
		}

		It "force-restarts FancyZones and re-applies the zone layout once, then stops" {
			# Unrecoverable: the re-apply never takes effect, so the one retry fails too - but it
			# must have attempted the full reset.
			$script:FancyZonesSim.ZonesApplied = $false
			Mock Apply-FancyZones { }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
			# The initial pass stays idempotent; only the retry forces the re-send.
			Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $Force }
			Should -Invoke ReRun-LastCommand -Times 0 -Exactly
		}

		It "forces the zone re-apply when running in window-only retry mode" {
			# The respawned run must not trust applied-layouts.json either: the run that
			# escalated to it did so precisely because the live grid was wrong.
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', '1', 'Process')

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Apply-FancyZones -Times 1 -Exactly -ParameterFilter { $Force }
		}
	}

	Context "Per-desktop pipelining and the in-pass zone reset" {
		# Two desktops. The wait reports desktop 2 ready while desktop 1's window still loads,
		# then completes; the layout pass for desktop 2 must run DURING the wait, restricted to
		# the window the wait handed over, and the tail after the wait must finish desktop 1
		# without touching what was already placed.
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 2 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
								2 = 'Two'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 2 }

			# Entries the per-desktop pass must report as Not Found (by desktop number) - the case
			# behind the 2026-09-03 regression, where such an entry was skipped after the wait.
			$script:notFoundInDesktopPass = @()
			$script:layoutCalls = @()
			# The order the open resets the tracking in relative to its layout passes: the reset
			# belongs to the OPEN and must come before the first pass, which is inside the wait.
			$script:callOrder = @()
			Mock Initialize-PositionedWindowTracking { $script:callOrder += 'Init' }
			Mock Set-WindowLayouts {
				$script:callOrder += 'Layout'
				$script:layoutCalls += [PSCustomObject]@{
					Entries    = @($LayoutConfig)
					Desktops   = $DesktopNumbers
					SkipKeys   = $SkipEntryKeys
					Keep       = [bool]$KeepPositionedWindows
					# Snapshots: the claim set's Excluded is the open's LIVE set and grows as
					# passes place windows, so what THIS call saw must be copied out here.
					Candidates = if ($Claims -and $Claims.HasCandidates) { , @($Claims.Candidates) } else { $null }
					Excluded   = @(if ($Claims) { $Claims.Excluded } else { @() })
				}
				# Honour the two entry filters the way the real function does: rows only for the
				# processed entries, keyed by desktop.
				$processed = @($LayoutConfig | Where-Object {
						$d = [int]$_.DesktopNumber
						(-not $DesktopNumbers -or $DesktopNumbers -contains $d) -and (-not $SkipEntryKeys -or $SkipEntryKeys -notcontains "$d|||$($_.ProcessName)|$($_.WindowTitle)")
					})
				@($processed | ForEach-Object {
						$key = "$($_.DesktopNumber)|||$($_.ProcessName)|$($_.WindowTitle)"
						if ($DesktopNumbers -and $script:notFoundInDesktopPass -contains [int]$_.DesktopNumber) {
							[PSCustomObject]@{ Status = 'Not Found'; ProcessName = $_.ProcessName; DesktopNumber = $_.DesktopNumber; EntryKey = $key }
						}
						else {
							[PSCustomObject]@{ Status = 'Configured'; Handle = [IntPtr](100 + $_.DesktopNumber); ProcessName = $_.ProcessName; WindowProcessName = $_.ProcessName; DesktopNumber = $_.DesktopNumber; ExpectedX = 0; EntryKey = $key; LayoutEntry = $_ }
						}
					})
			}

			$script:snapCalls = @()
			Mock Snap-AllWindows {
				$script:snapCalls += [PSCustomObject]@{ Desktops = $DesktopNumbers; HasReset = ($null -ne $ZoneReset) }
				$script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() }
			}

			$script:resizeCalls = @()
			Mock Resize-PositionedWindows {
				$script:resizeCalls += , @($DesktopNumbers)
				@{ FailedWindows = @() }
			}

			Mock Wait-ForWorkspaceWindows {
				param($LayoutConfig, $TimeoutSeconds, $OnWindowStable, $OnDesktopReady)
				if ($OnDesktopReady) {
					# Desktop 2 ready; window 102 is its entry's match, window 777 is some other
					# entry's stable window elsewhere - both are stable, so both are candidates.
					& $OnDesktopReady 2 @(@{
							LayoutEntry = $LayoutConfig[1]
							Window      = [PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; Left = 0; Top = 0; Width = 800; Height = 600 }
						}) @([IntPtr]102, [IntPtr]777)
				}
				@{
					Success       = $true
					WindowStates  = @{ ([IntPtr]101) = @{ Title = 'Code' }; ([IntPtr]102) = @{ Title = 'Terminal' } }
					ReadyDesktops = @(2)
				}
			}
		}

		It "positions and snaps a desktop reported ready during the wait, then finishes the rest without it" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			$script:layoutCalls.Count | Should -Be 2
			# During the wait: the WHOLE layout restricted to desktop 2 (duplicate keys are counted
			# across desktops), appended to the shared tracking, claims restricted to every window
			# the wait has confirmed stable - not just the one it matched to this desktop's entry.
			$script:layoutCalls[0].Entries.Count | Should -Be 2
			@($script:layoutCalls[0].Desktops) | Should -Be @(2)
			$script:layoutCalls[0].Keep | Should -BeTrue
			$script:layoutCalls[0].Candidates.Contains([IntPtr]102) | Should -BeTrue
			$script:layoutCalls[0].Candidates.Contains([IntPtr]777) | Should -BeTrue
			# After the wait: the whole layout with the placed entry skipped, still appending, with
			# the placed window off limits.
			$script:layoutCalls[1].Entries.Count | Should -Be 2
			$script:layoutCalls[1].Desktops | Should -BeNullOrEmpty
			@($script:layoutCalls[1].SkipKeys) | Should -Contain "2|||WindowsTerminal|"
			$script:layoutCalls[1].Keep | Should -BeTrue
			$script:layoutCalls[1].Excluded.Contains([IntPtr]102) | Should -BeTrue

			# Resize and snap run for desktop 2 during the wait, then unfiltered after it (the snapped
			# window left the tracking first), each with the FancyZones reset attached.
			$script:resizeCalls.Count | Should -Be 2
			@($script:resizeCalls[0]) | Should -Be @(2)
			@($script:resizeCalls[1]) | Should -BeNullOrEmpty
			$script:snapCalls.Count | Should -Be 2
			@($script:snapCalls[0].Desktops) | Should -Be @(2)
			$script:snapCalls[1].Desktops | Should -BeNullOrEmpty
			$script:snapCalls | ForEach-Object { $_.HasReset | Should -BeTrue }

			# One global verification, and both halves' results feed the snapshot.
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 1 -Exactly
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter { @($WindowStates).Count -eq 2 }
		}

		It "finishes after the wait an entry its desktop's pass could not place, instead of skipping it" {
			# The regression of 2026-09-03: the per-desktop pass reported the entry Not Found (the
			# whitelist had filtered its window out), the desktop was still marked done, the entry
			# was skipped after the wait and only the in-process retry placed it.
			$script:notFoundInDesktopPass = @(2)

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# Nothing was placed during the wait, so no resize or snap ran there, and the pass after
			# the wait is the ordinary full pass over both entries with nothing skipped.
			$script:layoutCalls.Count | Should -Be 2
			$script:layoutCalls[1].SkipKeys | Should -BeNullOrEmpty
			$script:layoutCalls[1].Keep | Should -BeFalse
			$script:resizeCalls.Count | Should -Be 1
			$script:snapCalls.Count | Should -Be 1
			$script:snapCalls[0].Desktops | Should -BeNullOrEmpty
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 1 -Exactly
			Should -Invoke Start-FancyZones -Times 0 -Exactly -ParameterFilter { $ForceRestart }
			# Both entries reach the snapshot exactly once.
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter { @($WindowStates).Count -eq 2 }
		}

		It "resets the positioned-window tracking once before the wait, so a pipelined open never snaps the previous open's windows" {
			# Every layout pass of a pipelined open appends (-KeepPositionedWindows), so none of them
			# resets the tracking: without the open's own reset, the windows the PREVIOUS open in this
			# process tracked are still in the set and Snap-AllWindows snaps them - against this
			# workspace's zone grid, at the other workspace's coordinates, six attempts and a
			# FancyZones restart each.
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Initialize-PositionedWindowTracking -Times 1 -Exactly
			$script:callOrder[0] | Should -Be 'Init'
			# The reset is the open's, not a pass's: every pass still appends.
			$script:layoutCalls.Count | Should -Be 2
			$script:layoutCalls | ForEach-Object { $_.Keep | Should -BeTrue }
		}

		It "runs the plain sequential order when WorkspaceLayoutPipelining is false" {
			$global:Configuration.WorkspaceLayoutPipelining = $false

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Wait-ForWorkspaceWindows -Times 1 -Exactly -ParameterFilter { $null -eq $OnDesktopReady }
			$script:layoutCalls.Count | Should -Be 1
			$script:layoutCalls[0].Entries.Count | Should -Be 2
			$script:layoutCalls[0].Keep | Should -BeFalse
			$script:snapCalls.Count | Should -Be 1
			$script:snapCalls[0].Desktops | Should -BeNullOrEmpty
			# The in-pass zone reset is handed over regardless of pipelining.
			$script:snapCalls[0].HasReset | Should -BeTrue
		}

		It "does not pipeline a single-desktop layout" {
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 })
					Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
				}
			}
			Mock Get-VirtualDesktopCount { 1 }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Wait-ForWorkspaceWindows -Times 1 -Exactly -ParameterFilter { $null -eq $OnDesktopReady }
		}

		It "runs the full layout again on the in-process retry after a pipelined first attempt" {
			$script:verifyCalls = 0
			Mock Confirm-WorkspaceWindowPositions {
				$script:verifyCalls++
				if ($script:verifyCalls -eq 1) { @{ Success = $false; Failures = @(); Total = 2 } } else { @{ Success = $true } }
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# Attempt 1: the per-desktop half plus the remaining half. Attempt 2: the whole layout,
			# fresh tracking, every desktop, nothing skipped.
			$script:layoutCalls.Count | Should -Be 3
			$script:layoutCalls[2].Entries.Count | Should -Be 2
			$script:layoutCalls[2].Keep | Should -BeFalse
			$script:layoutCalls[2].Excluded | Should -BeNullOrEmpty
			$script:layoutCalls[2].SkipKeys | Should -BeNullOrEmpty
			$script:layoutCalls[2].Desktops | Should -BeNullOrEmpty
			$script:snapCalls.Count | Should -Be 3
			$script:snapCalls[2].Desktops | Should -BeNullOrEmpty
			Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
		}

		It "counts a pipelined desktop's snap failures against the first attempt" {
			Mock Snap-AllWindows {
				$script:snapCalls += [PSCustomObject]@{ Desktops = $DesktopNumbers; HasReset = ($null -ne $ZoneReset) }
				$failed = @()
				if ($DesktopNumbers -and $DesktopNumbers -contains 2) {
					$failed = @([PSCustomObject]@{ Handle = [IntPtr]102; WindowTitle = 'Terminal'; ProcessName = 'WindowsTerminal'; Expected = '(0,0) 1x1'; Actual = '(5,5) 1x1'; Error = 'Snap FAILED' })
				}
				$script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 0; FailedWindows = $failed }
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# Attempt 1 ends with the pipelined failure and never verifies; attempt 2 runs the
			# full layout after one FancyZones reset and verifies.
			$script:layoutCalls.Count | Should -Be 3
			Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 1 -Exactly
			Should -Invoke ReRun-LastCommand -Times 0 -Exactly
		}

		It "positions but never snaps the rest when a per-desktop pass already spent the reset on a window" {
			Mock Snap-AllWindows {
				$script:snapCalls += [PSCustomObject]@{ Desktops = $DesktopNumbers; HasReset = ($null -ne $ZoneReset) }
				$null = & $ZoneReset 'snap exhausted for [Terminal]'
				$script:LastSnapAllWindowsResult = [PSCustomObject]@{
					SnappedCount  = 0
					FailedWindows = @([PSCustomObject]@{ Handle = [IntPtr]102; WindowTitle = 'Terminal'; ProcessName = 'WindowsTerminal'; Expected = '(0,0) 1x1'; Actual = '(5,5) 1x1'; Error = 'Snap FAILED' })
				}
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			# The per-desktop half and the remaining half are both placed; only the first was snapped.
			$script:layoutCalls.Count | Should -Be 2
			$script:snapCalls.Count | Should -Be 1
			Should -Invoke Start-FancyZones -Times 1 -Exactly -ParameterFilter { $ForceRestart }
			Should -Invoke Confirm-WorkspaceWindowPositions -Times 0 -Exactly
			Should -Invoke ReRun-LastCommand -Times 0 -Exactly
		}

		It "skips windows a per-desktop pass placed during first-open normalization" {
			$existing = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$existing.Add([IntPtr]5)
			Mock Get-WindowHandle {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]101; Title = 'Code'; ProcessName = 'Code' }
					[PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; ProcessName = 'WindowsTerminal' }
				)
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PreCapturedExistingWindows $existing

			# Window 102 was placed by the per-desktop pass; only 101 is normalized.
			Should -Invoke Resize-Windows -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]101 -and $null -eq $TargetX }
			Should -Invoke Resize-Windows -Times 0 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]102 }
		}

		It "keeps windows a per-desktop pass placed out of the tab sync" {
			# Window 102 serves the desktop-2 entry already; the sync must not switch its tab.
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Sync-BrowserLayoutTab -Times 1 -Exactly -ParameterFilter {
				$ExcludeHandles -and $ExcludeHandles.Contains([IntPtr]102)
			}
		}

		It "never lets the early move carry off a window a per-desktop pass already placed" {
			Mock Wait-ForWorkspaceWindows {
				param($LayoutConfig, $TimeoutSeconds, $OnWindowStable, $OnDesktopReady)
				$placed = [PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; Left = 0; Top = 0; Width = 800; Height = 600 }
				if ($OnDesktopReady) {
					& $OnDesktopReady 2 @(@{ LayoutEntry = $LayoutConfig[1]; Window = $placed }) @([IntPtr]102)
				}
				# A later poll matches the OTHER entry (desktop 1) to the same window by process.
				if ($OnWindowStable) { & $OnWindowStable $LayoutConfig[0] $placed }
				@{ Success = $true; WindowStates = @{ ([IntPtr]102) = @{ Title = 'Terminal' } }; ReadyDesktops = @(2) }
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Move-WindowToVirtualDesktop -Times 0 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]102 }
		}

		It "re-runs a catch-all entry in the tail when a window of its process appeared after its desktop's pass" {
			# The desktop-2 entry is process-only (WindowsTerminal). Its pass placed window 102;
			# a second WindowsTerminal window (555) exists after the wait and must be placed too.
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'WindowsTerminal') {
					return @(
						[PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]555; Title = 'Terminal 2'; ProcessName = 'WindowsTerminal' }
					)
				}
				@()
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			$script:layoutCalls.Count | Should -Be 2
			@($script:layoutCalls[1].SkipKeys) | Should -Not -Contain "2|||WindowsTerminal|"
			# The placed window stays off limits, so only the newcomer moves.
			$script:layoutCalls[1].Excluded.Contains([IntPtr]102) | Should -BeTrue
		}

		It "keeps a placed catch-all entry skipped when no further window of its process exists" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			@($script:layoutCalls[1].SkipKeys) | Should -Contain "2|||WindowsTerminal|"
		}

		It "keeps a placed catch-all entry skipped while every unplaced window of its process is owed to an entry the tail still places" {
			# The 2026-09-09 regression: a browser layout repeats one catch-all key across ten
			# desktops. While desktops 6-10 were still loading, "an unplaced window exists" re-queued
			# the 13 entries desktops 2-5 had already placed; they ran first in the tail, claimed 13
			# of the 20 windows meant for the later desktops, and the last 13 entries starved. Here
			# the same key sits on desktops 2 and 3 (twice): desktop 2 was placed during the wait,
			# the two unplaced windows are exactly what desktop 3's two entries need.
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 2 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 3 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 3 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
								2 = 'Two'
								3 = 'Two'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'WindowsTerminal') {
					return @(
						[PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]555; Title = 'Terminal 2'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]556; Title = 'Terminal 3'; ProcessName = 'WindowsTerminal' }
					)
				}
				@()
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			$script:layoutCalls.Count | Should -Be 2
			# Desktop 2's entry stays done: the tail places desktop 3's two entries with the two
			# unplaced windows, and nothing is doubled or starved.
			@($script:layoutCalls[1].SkipKeys) | Should -Contain "2|||WindowsTerminal|"
			$script:layoutCalls[1].Excluded.Contains([IntPtr]102) | Should -BeTrue
		}

		It "re-runs a placed catch-all entry in the tail only for the windows in excess of the entries still to place" {
			# Same layout, one window more than the tail's entries can absorb: that surplus window
			# appeared after desktop 2's pass and is what the re-run exists for.
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 2 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 3 }
						@{ ProcessName = 'WindowsTerminal'; DesktopNumber = 3 }
					)
					Monitors = @{
						MonitorA = @{
							VirtualDesktopLayouts = @{
								1 = 'One'
								2 = 'Two'
								3 = 'Two'
							}
						}
					}
				}
			}
			Mock Get-VirtualDesktopCount { 3 }
			Mock Get-WindowHandle {
				if ($ProcessName -eq 'WindowsTerminal') {
					return @(
						[PSCustomObject]@{ Handle = [IntPtr]102; Title = 'Terminal'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]555; Title = 'Terminal 2'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]556; Title = 'Terminal 3'; ProcessName = 'WindowsTerminal' }
						[PSCustomObject]@{ Handle = [IntPtr]557; Title = 'Terminal 4'; ProcessName = 'WindowsTerminal' }
					)
				}
				@()
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			$script:layoutCalls.Count | Should -Be 2
			@($script:layoutCalls[1].SkipKeys) | Should -Not -Contain "2|||WindowsTerminal|"
			$script:layoutCalls[1].Excluded.Contains([IntPtr]102) | Should -BeTrue
		}
	}

	Context "Rerun command for the escalation" {
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 })
					Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
			Mock Confirm-WorkspaceWindowPositions {
				@{
					Success  = $false
					Total    = 1
					Failures = @([PSCustomObject]@{ Handle = [IntPtr]99; WindowTitle = 'Code'; ProcessName = 'Code'; Expected = '(0,0) 100x100'; Actual = '(10,10) 90x90' })
				}
			}
		}

		It "hands the recorded Open-Workspace invocation to ReRun-LastCommand instead of history" {
			Mock Get-WorkspaceRerunCommand { "Open-Workspace -Workspace 'MyWorkspace'" }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke ReRun-LastCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "Open-Workspace -Workspace 'MyWorkspace'" }
		}

		It "leaves ReRun-LastCommand to its history prompt when nothing was recorded" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke ReRun-LastCommand -Times 1 -Exactly -ParameterFilter { [string]::IsNullOrEmpty($Command) }
		}

		It "never reads the rerun command from the process environment" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COMMAND', "Open-Workspace -Workspace 'Inherited'", 'Process')
			try {
				Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

				Should -Invoke ReRun-LastCommand -Times 0 -Exactly -ParameterFilter { $Command -like '*Inherited*' }
			}
			finally {
				[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COMMAND', $null, 'Process')
			}
		}
	}

	Context "Wait trims, the abandoned-entry ladder and the direct visualization path" {
		# Note: windows the launch actions created get no stability credit for the time they
		# were visible before the wait started - the first cut did that from an entry snapshot
		# and handed a 2-second-old VS Code window over while VS Code was replacing it.
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 })
					Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
			Mock Get-WindowDesktopIndex { -1 }
			Mock Set-WindowLayouts { @([PSCustomObject]@{ Status = 'Configured' }) }
			$script:waitCall = $null
			Mock Wait-ForWorkspaceWindows {
				$script:waitCall = [PSCustomObject]@{
					PreExisting = @(if ($Claims) { $Claims.WaitPreExisting() } else { @() })
					Excluded    = @(if ($Claims) { $Claims.WaitExcluded() } else { @() })
				}
				@{ Success = $true; WindowStates = @{}; Abandoned = @(); AbandonedEntries = @(); ReadyDesktops = @() }
			}
			$script:preOpen = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$script:preOpen.Add([IntPtr]501)
		}

		It "tells the wait which windows pre-existed a plain open, and excludes none of them" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PreCapturedExistingWindows $script:preOpen

			$script:waitCall | Should -Not -BeNullOrEmpty
			$script:waitCall.PreExisting.Contains([IntPtr]501) | Should -BeTrue
			$script:waitCall.Excluded | Should -BeNullOrEmpty
		}

		It "excludes the pre-open windows from an alongside wait instead of waiting for them" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PreCapturedExistingWindows $script:preOpen -Alongside

			$script:waitCall.PreExisting | Should -BeNullOrEmpty
			$script:waitCall.Excluded.Contains([IntPtr]501) | Should -BeTrue
		}

		It "excludes protected windows from a plain open's wait" {
			$protected = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$protected.Add([IntPtr]777)

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PreCapturedExistingWindows $script:preOpen -ProtectedWindowHandles $protected

			$script:waitCall.Excluded.Contains([IntPtr]777) | Should -BeTrue
			$script:waitCall.PreExisting.Contains([IntPtr]501) | Should -BeTrue
		}

		It "hands the wait's abandoned entries to the layout pass so they skip the not-found ladder" {
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(
						@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 }
						@{ ProcessName = 'Ghost'; DesktopNumber = 1 }
					)
					Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
				}
			}
			Mock Wait-ForWorkspaceWindows {
				@{ Success = $false; WindowStates = @{}; Abandoned = @('Ghost'); AbandonedEntries = @($LayoutConfig[1]); ReadyDesktops = @() }
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Set-WindowLayouts -Times 1 -Exactly -ParameterFilter { @($AbandonedEntries).Count -eq 1 -and @($AbandonedEntries)[0].ProcessName -eq 'Ghost' }
		}

		It "visualizes the applied layout file by path instead of rescanning the Layouts tree" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Visualize-Layouts -Times 1 -Exactly -ParameterFilter { $LayoutPath -like '*MyWorkspace_PC.psd1' }
		}
	}

	Context "-PrepareOnly (the layout preamble ahead of the launch actions)" {
		BeforeEach {
			Mock Test-Path { $true }
			Mock Import-PowerShellDataFile {
				@{
					Layout   = @(@{ ProcessName = 'Code'; WindowTitle = '*Code*'; DesktopNumber = 1 })
					Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One'; 2 = 'Two' } } }
				}
			}
			Mock Get-VirtualDesktopCount { 1 }
		}

		It "resizes the desktops and applies the zone layouts, then stops before the wait" {
			$script:LastWorkspaceLayoutTimings = $null

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PrepareOnly

			Should -Invoke Ensure-VirtualDesktops -Times 1 -Exactly -ParameterFilter { $Count -eq 2 }
			Should -Invoke Apply-FancyZones -Times 1 -Exactly
			Should -Invoke Wait-ForWorkspaceWindows -Times 0 -Exactly
			Should -Invoke Set-WindowLayouts -Times 0 -Exactly
			Should -Invoke Snap-AllWindows -Times 0 -Exactly
			Should -Invoke Save-CurrentLayout -Times 0 -Exactly
			Should -Invoke Visualize-Layouts -Times 0 -Exactly
			$script:LastWorkspaceLayoutTimings.Outcome | Should -Be 'Prepared'
			@($script:LastWorkspaceLayoutTimings.Phases.Keys) | Should -Contain 'FancyZones'
			@($script:LastWorkspaceLayoutTimings.Phases.Keys) | Should -Not -Contain 'Wait'
		}

		It "never reads the one-shot rerun markers, which the full run must still see" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PrepareOnly

			Should -Invoke Get-WorkspaceRerunMirror -Times 0 -Exactly
		}

		It "enumerates no windows - nothing below the FancyZones phase runs" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -PrepareOnly

			Should -Invoke Get-WindowHandle -Times 0 -Exactly
		}

		It "returns immediately for a simple layout" {
			$global:Configuration = @{ SimpleLayoutWorkspaces = @('Fullscreen') }
			$script:LastWorkspaceLayoutTimings = $null

			Set-WorkspaceWindowLayout -WorkspaceName 'Fullscreen' -PrepareOnly

			Should -Invoke Apply-FancyZones -Times 0 -Exactly
			Should -Invoke Ensure-VirtualDesktops -Times 0 -Exactly
			$script:LastWorkspaceLayoutTimings.Outcome | Should -Be 'Prepared'
		}
	}

	Context "Project variants, slots and the stacking pass" {
		BeforeEach {
			Mock Test-Path { $true }
			Mock Get-VirtualDesktopCount { 1 }
			Mock Snap-AllWindows { $script:LastSnapAllWindowsResult = [PSCustomObject]@{ SnappedCount = 1; FailedWindows = @() } }
			Mock Set-StackedWindowOrder { 0 }
			Mock Write-LogError { }
			# Override keys must name ProjectActions projects.
			$global:Configuration.ProjectActions = @(@{ MyProject = @() })
			# The base layout puts Code on desktop 1 (zone layout One); the MyProject variant swaps
			# in Rider and switches desktop 1 to Two.
			$script:variantBlock = @{
				Monitors = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'Two' } } }
				Layout   = @(@{ ProcessName = 'Rider'; DesktopNumber = 1; Monitor = 'MonitorA'; Zone = 'Left' })
			}
			Mock Import-PowerShellDataFile {
				@{
					Monitors         = @{ MonitorA = @{ VirtualDesktopLayouts = @{ 1 = 'One' } } }
					Layout           = @(@{ ProcessName = 'Code'; DesktopNumber = 1; Monitor = 'MonitorA'; Zone = 'Left' })
					ProjectOverrides = @{ MyProject = $script:variantBlock }
				}
			}
			$script:configuredRow = [PSCustomObject]@{
				Status            = 'Configured'
				ProcessName       = 'Code'
				WindowTitle       = 'Beta - Visual Studio Code'
				Handle            = [IntPtr]77
				WindowProcessName = 'Code'
				ProcessId         = [uint32]7
				MonitorLabel      = 'MonitorA'
				ZoneName          = 'Left'
				LayoutName        = 'One'
				DesktopNumber     = 1
				DesktopDisplay    = 1
				ExpectedX         = 0
				ExpectedY         = 0
				ExpectedWidth     = 100
				ExpectedHeight    = 100
				LayoutOrder       = 1
				Slot              = 2
			}
		}

		It "merges the selected project's variant over the layout before the layout pass" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Project 'MyProject'

			Should -Invoke Set-WindowLayouts -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Rider' }).Count -eq 1 -and
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Code' }).Count -eq 0 -and
				$MonitorConfig.MonitorA.VirtualDesktopLayouts[1] -eq 'Two'
			}
			Should -Invoke Set-WindowLayouts -Times 0 -Exactly -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Code' }).Count -gt 0
			}
		}

		It "keeps the base layout when no covered project is selected" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Project 'OtherProject'

			Should -Invoke Set-WindowLayouts -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Code' }).Count -eq 1 -and
				$MonitorConfig.MonitorA.VirtualDesktopLayouts[1] -eq 'One'
			}
			Should -Invoke Set-WindowLayouts -Times 0 -Exactly -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Rider' }).Count -gt 0
			}
			Should -Invoke Write-LogError -Times 0 -Exactly -ParameterFilter { $Message -match 'ProjectOverrides' }
		}

		It "keeps the base layout without -Project" {
			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Set-WindowLayouts -Times 0 -Exactly -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Rider' }).Count -gt 0
			}
		}

		It "logs the variant's errors and keeps the base layout" {
			# An override entry without a Monitor cannot name the desktop and monitor it replaces.
			$script:variantBlock = @{ Layout = @(@{ ProcessName = 'Rider'; DesktopNumber = 1; Zone = 'Left' }) }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace' -Project 'MyProject'

			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -match 'ProjectOverrides' }
			Should -Invoke Set-WindowLayouts -Times 0 -Exactly -ParameterFilter {
				@($LayoutConfig | Where-Object { $_.ProcessName -eq 'Rider' }).Count -gt 0
			}
		}

		It "keys the pinned map by desktop, monitor, zone and slot, a record without a slot being slot 1" {
			Mock Get-CurrentLayout {
				@{
					Windows = @(
						@{ Handle = 4242; ProcessId = 10; ProcessName = 'Code'; Desktop = 1; Monitor = 'MonitorA'; Zone = 'Left' }
						@{ Handle = 4243; ProcessId = 10; ProcessName = 'Code'; Desktop = 1; Monitor = 'MonitorA'; Zone = 'Left'; Slot = 2 }
					)
				}
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Set-WindowLayouts -ParameterFilter {
				$null -ne $Claims.PinnedMap -and $Claims.PinnedMap.Count -eq 2 -and
				$Claims.PinnedMap['1|MonitorA|Left|1'].Handle -eq 4242 -and
				$Claims.PinnedMap['1|MonitorA|Left|2'].Handle -eq 4243
			}
		}

		It "stacks the windows of shared zones after a successful pass and records each window's slot" {
			Mock Set-WindowLayouts { @($script:configuredRow) }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Set-StackedWindowOrder -Times 1 -Exactly -ParameterFilter {
				@($Results).Count -eq 1 -and @($Results)[0].Handle -eq [IntPtr]77
			}
			Should -Invoke Save-CurrentLayout -Times 1 -Exactly -ParameterFilter {
				@($WindowStates).Count -eq 1 -and @($WindowStates)[0].Slot -eq 2 -and @($WindowStates)[0].Zone -eq 'Left'
			}
		}

		It "still records the layout when the stacking pass throws" {
			Mock Set-WindowLayouts { @($script:configuredRow) }
			Mock Set-StackedWindowOrder { throw 'stacking failed' }

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Save-CurrentLayout -Times 1 -Exactly
		}

		It "does not stack when verification fails" {
			Mock Set-WindowLayouts { @($script:configuredRow) }
			Mock Confirm-WorkspaceWindowPositions {
				@{
					Success  = $false
					Total    = 1
					Failures = @([PSCustomObject]@{ Handle = [IntPtr]77; WindowTitle = 'Code'; Expected = '(0,0) 100x100'; Actual = '(10,10) 90x90' })
				}
			}

			Set-WorkspaceWindowLayout -WorkspaceName 'MyWorkspace'

			Should -Invoke Set-StackedWindowOrder -Times 0 -Exactly
		}
	}
}
