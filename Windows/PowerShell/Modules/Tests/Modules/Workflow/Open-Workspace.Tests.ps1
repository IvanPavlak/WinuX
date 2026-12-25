#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Workflow\Functions"
	$SystemFunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Open-Workspace.ps1"
	. "$FunctionsPath\Resolve-WorkspaceActions.ps1"
	. "$FunctionsPath\Format-WorkspaceInvocation.ps1"
	. "$FunctionsPath\Start-AlongsideWorkspace.ps1"
	. (Join-Path $ModuleRoot "Helper\Functions\Get-OrderedNames.ps1")
	. (Join-Path $ModuleRoot "Helper\Functions\Get-OrderedEntry.ps1")
	. (Join-Path $ModuleRoot "Helper\Functions\Resolve-WorkspaceTemplate.ps1")
	. "$SystemFunctionsPath\Terminate-WindowsTerminalTabs.ps1"
	. (Join-Path $ModuleRoot "Helper\Functions\Get-WindowsTerminalWindow.ps1")

	$script:OriginalMachineType = $global:MachineType

	# WorkspaceActions is an ordered section: one single-key hashtable per workspace, in the
	# order the menu offers them. Setting a workspace replaces its entry and keeps the rest,
	# so a test can define several workspaces and still control the order they appear in.
	function Set-TestWorkspace {
		param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][AllowEmptyCollection()][array]$Actions)
		$kept = @($global:Configuration.WorkspaceActions | Where-Object { $_ -and -not $_.ContainsKey($Name) })
		$global:Configuration.WorkspaceActions = @($kept + @{ $Name = $Actions })
	}

	# The resolver's cross-module dependencies, stubbed: the real Test-MachineTypeScope validates
	# against the MACHINE's ValidMachineTypes and the real Get-LayoutMachineType measures the
	# monitors. This stand-in keeps the gate's contract (All, "/"-separated tokens, unknown tokens
	# reported through Write-LogError and never matched, -AdditionalValidTypes widening the set).
	function Test-MachineTypeScope {
		param([string]$Scope, [string]$MachineType, [string]$Context, [string[]]$AdditionalValidTypes)
		$valid = @('PC', 'Laptop', 'Work', 'Test') + @($AdditionalValidTypes | Where-Object { $_ })
		$tokens = @($Scope -split '/' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
		$known = @($tokens | Where-Object { $_ -eq 'All' -or $_ -in $valid })
		foreach ($unknown in @($tokens | Where-Object { $_ -notin $known })) {
			Write-LogError "Unknown machine type [$unknown] in [$Context]"
		}
		return ('All' -in $known -or ($MachineType -and $MachineType -in $known))
	}
	function Get-LayoutMachineType { param($MonitorInfo) 'PC' }
	function DetermineMachineType { 'PC' }

	function Resolve-Selection {
		param(
			$InputObject,
			$OptionList,
			$OptionGroups,
			$MenuTitle,
			$PromptMessage,
			[switch]$AllowEmptyPromptResponse,
			[switch]$AllowMultipleSelections
		)
		$InputObject
	}

	function Get-FilteredParams {
		param(
			$CommandName,
			$Params
		)
		$Params
	}

	function Get-WindowHandle { param($ProcessName) @() }
	function Get-TerminalTabSnapshot { param([switch]$EnsureVisible) @{} }
	function Save-WorkspaceState {
		param($Workspace, $ExistingWindowHandles, $ExistingTerminalTabs, $DesktopOffset, [switch]$Alongside, [switch]$AdoptUnclaimed, [switch]$Append, $PreserveEntry, $ProtectedWindowHandles, $Entry, $StatePath)
	}
	# Required for hermeticity: the Workflow module is bootstrap-imported, so without this stub
	# every plain open in these tests would run the REAL Get-WorkspaceOpenProtection against the
	# machine's actual tracker file.
	function Get-WorkspaceOpenProtection { param([string[]]$Opening, [string]$StatePath) $null }
	function Resolve-HostingTerminalTab { $null }
	function Get-WorkspaceState { param($Workspace, $StatePath) $null }
	function Get-VirtualDesktopCount { 0 }
	function Reset-KeyboardModifiers { param([switch]$IncludeMouseButton) @() }
	function Test-BrowserGroupAlreadyOpen { $false }
	function Open-Browser { param($Groups, $Browser, $Instances) }
	function Open-Terminal { param($Command, [switch]$Administrator, [switch]$InSameShell, $WindowId, $TabTitles) }
	function Set-WorkspaceWindowLayout { param($WorkspaceName, $PreCapturedExistingWindows, $DesktopOffset, [switch]$Alongside, $ProtectedWindowHandles, [switch]$PrepareOnly, [string[]]$Project) }
	# The benchmark writer and the layout phase getter are real module functions in a
	# bootstrap-imported session; stub them so no test run appends rows to the machine's
	# benchmark file or reads a real layout record.
	function Write-WorkspaceBenchmark { param($Workspace, $TotalSeconds, $ActionTimings, $LayoutTimings, [switch]$Alongside, $Source, $BenchmarkPath, [switch]$Quiet, [switch]$PassThru) }
	function Get-WorkspaceLayoutTimings { $null }
	function Get-WorkspaceBenchmark { param($Workspace, $Last, [switch]$Summary, [switch]$Formatted, $BenchmarkPath) }
	# The rerun-command store is real module state in a bootstrap-imported session; stub it so
	# these tests observe the calls without touching the module's record.
	function Set-WorkspaceRerunCommand { param([string]$Command, [switch]$Clear) }

	# Reads both variables while an open is running - the point of the in-process timer and
	# rerun record is that nothing spawned by the open can inherit them.
	function Test-CaptureEnvironmentAction {
		param()
		$script:envDuringOpen = [PSCustomObject]@{
			Timer        = [Environment]::GetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', 'Process')
			RerunCommand = [Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COMMAND', 'Process')
		}
	}

	function Open-Project {
		param($Project)
		$Project
	}

	function Open-ProjectSwagger { param($Project, $Browser) }

	function Test-ActionOne {
		param($Alpha)
		$script:invokedActions += [PSCustomObject]@{ Name = 'Test-ActionOne'; Alpha = $Alpha }
	}

	function Test-ActionTwo {
		param($Beta)
		$script:invokedActions += [PSCustomObject]@{ Name = 'Test-ActionTwo'; Beta = $Beta }
	}

	function Test-ShellAwareAction {
		param($Alpha, [switch]$InSameShell)
		$script:invokedActions += [PSCustomObject]@{ Name = 'Test-ShellAwareAction'; Alpha = $Alpha; InSameShell = [bool]$InSameShell }
	}

	function Test-WorkspaceAwareAction {
		param($CurrentWorkspace)
		$script:invokedActions += [PSCustomObject]@{ Name = 'Test-WorkspaceAwareAction'; CurrentWorkspace = $CurrentWorkspace }
	}

	function Test-ThrowingAction {
		param()
		throw 'intentional action failure'
	}
}

AfterAll {
	$global:MachineType = $script:OriginalMachineType
}

Describe "Open-Workspace" {
	# The baseline mocks are created ONCE for the whole Describe instead of before every test:
	# they only return constants or append to the $script: call lists, which BeforeEach still
	# resets per test. A test that needs different behavior re-mocks in its own scope (which
	# wins), and Should -Invoke still counts calls per It.
	BeforeAll {
		Mock Set-WorkspaceRerunCommand {
			$script:rerunCommandCalls += [PSCustomObject]@{ Command = $Command; Clear = [bool]$Clear }
		}

		Mock Write-Host { }
		Mock Get-WorkspaceLayoutTimings { $null }
		Mock Get-WorkspaceBenchmark { }
		Mock Write-WorkspaceBenchmark {
			param($Workspace, $TotalSeconds, $ActionTimings, $LayoutTimings, [switch]$Alongside, $Source, $BenchmarkPath, [switch]$Quiet, [switch]$PassThru)
			$script:benchmarkCalls += [PSCustomObject]@{
				Workspace     = $Workspace
				TotalSeconds  = $TotalSeconds
				ActionTimings = @($ActionTimings)
				LayoutTimings = $LayoutTimings
				Alongside     = [bool]$Alongside
				Source        = [string]$Source
				Quiet         = [bool]$Quiet
			}
		}
		Mock Get-TerminalTabSnapshot { param([switch]$EnsureVisible) @{} }
		Mock Save-WorkspaceState {
			param($Workspace, $ExistingWindowHandles, $ExistingTerminalTabs, $PreCapturedTerminalTabs, $DesktopOffset, [switch]$Alongside, [switch]$AdoptUnclaimed, [switch]$Append, $PreserveEntry, $ProtectedWindowHandles, $ShellWindowHandle, $PreviousEntry, $Entry, $StatePath)
			$script:workspaceStateCalls += [PSCustomObject]@{
				Workspace                    = $Workspace
				DesktopOffset                = $DesktopOffset
				Alongside                    = [bool]$Alongside
				AdoptUnclaimed               = [bool]$AdoptUnclaimed
				Append                       = [bool]$Append
				PreCapturedTerminalTabs      = $PreCapturedTerminalTabs
				PreserveEntry                = $PreserveEntry
				ShellWindowHandle            = $ShellWindowHandle
				PreviousEntry                = $PreviousEntry
				ProtectedWindowHandles       = $ProtectedWindowHandles
				# "Not bound" is the assertion the null-protection test needs - a null VALUE
				# cannot distinguish "omitted" from "bound to $null".
				PreserveEntryBound           = $PSBoundParameters.ContainsKey('PreserveEntry')
				ProtectedWindowHandlesBound  = $PSBoundParameters.ContainsKey('ProtectedWindowHandles')
			}
		}
		Mock Get-WorkspaceOpenProtection { $null }
		# The real one would write a title probe into the window the tests run in.
		Mock Resolve-HostingTerminalTab { $null }
		Mock Get-WorkspaceState { $null }
		# Capture PromptMessage too: the prompt advertises what [Enter] does, so the tests
		# below assert the string and the behaviour agree instead of only the behaviour.
		Mock Resolve-Selection {
			param(
				$InputObject,
				$OptionList,
				$MenuTitle,
				$PromptMessage,
				[switch]$AllowEmptyPromptResponse,
				[switch]$AllowMultipleSelections
			)
			$script:resolveSelectionCalls += [PSCustomObject]@{ InputObject = $InputObject; PromptMessage = $PromptMessage; OptionList = $OptionList }
			$InputObject
		}
		Mock Get-WindowHandle { @() }
		# Mirror the real Get-FilteredParams contract: only parameters the target command
		# declares survive. Open-Workspace force-injects InSameShell in the relaunched
		# alongside shell and relies on this filtering to drop it from actions that do
		# not support it (e.g. Terminate-WindowsTerminalTabs).
		Mock Get-FilteredParams {
			param($CommandName, $Params)
			$cmdInfo = Get-Command $CommandName -ErrorAction SilentlyContinue
			if (-not $cmdInfo) { return $Params }
			$filtered = @{}
			foreach ($key in $Params.Keys) {
				if ($cmdInfo.Parameters.Keys -contains $key) {
					$filtered[$key] = $Params[$key]
				}
			}
			return $filtered
		}
		Mock Get-VirtualDesktopCount { 3 }
		Mock Open-Project { param($Project) $Project }
		Mock Open-Browser {
			param($Groups, $Browser, $Instances)
			$script:browserCalls += [PSCustomObject]@{
				Groups         = @($Groups)
				Browser        = $Browser
				Instances      = $Instances
				# "Not bound" is what the parameter-removal test needs: a $null VALUE cannot tell
				# "omitted" from "bound to $null".
				GroupsBound    = $PSBoundParameters.ContainsKey('Groups')
				InstancesBound = $PSBoundParameters.ContainsKey('Instances')
			}
		}
		Mock Open-ProjectSwagger {
			param($Project, $Browser)
			$script:swaggerCalls += [PSCustomObject]@{ Project = @($Project); Browser = $Browser }
		}
		Mock Set-WorkspaceWindowLayout {
			param($WorkspaceName, $PreCapturedExistingWindows, $DesktopOffset, [switch]$Alongside, $ProtectedWindowHandles, [switch]$PrepareOnly, [string[]]$Project)
			$layoutCall = [PSCustomObject]@{
				WorkspaceName               = $WorkspaceName
				Project                     = @($Project)
				ProjectBound                = $PSBoundParameters.ContainsKey('Project')
				PreCapturedExistingWindows  = $PreCapturedExistingWindows
				DesktopOffset               = $DesktopOffset
				Alongside                   = [bool]$Alongside
				ProtectedWindowHandles      = $ProtectedWindowHandles
				ProtectedWindowHandlesBound = $PSBoundParameters.ContainsKey('ProtectedWindowHandles')
				ActionsRunBefore            = @($script:invokedActions).Count
			}
			# The early preparation (-PrepareOnly) is recorded apart from the layout action, so
			# every count on $script:setLayoutCalls still means "the layout action ran".
			if ($PrepareOnly) { $script:prepareLayoutCalls += $layoutCall } else { $script:setLayoutCalls += $layoutCall }
		}
		Mock Terminate-WindowsTerminalTabs { param([switch]$OnlyCurrent) $script:terminateCalls += [PSCustomObject]@{ OnlyCurrent = [bool]$OnlyCurrent } }
		Mock Test-BrowserGroupAlreadyOpen { $false }
		Mock Open-Terminal {
			param($Command, [switch]$Administrator, [switch]$InSameShell, $WindowId, $TabTitles)
			$script:openTerminalCalls += [PSCustomObject]@{ Command = $Command; WindowId = $WindowId }
		}
		Mock Test-ActionOne { param($Alpha) $script:invokedActions += [PSCustomObject]@{ Name = 'Test-ActionOne'; Alpha = $Alpha } }
		Mock Test-ActionTwo { param($Beta) $script:invokedActions += [PSCustomObject]@{ Name = 'Test-ActionTwo'; Beta = $Beta } }
		Mock Test-ShellAwareAction { param($Alpha, [switch]$InSameShell) $script:invokedActions += [PSCustomObject]@{ Name = 'Test-ShellAwareAction'; Alpha = $Alpha; InSameShell = [bool]$InSameShell } }
		Mock Test-ThrowingAction { throw 'intentional action failure' }
	}

	BeforeEach {
		$script:invokedActions = @()
		$script:terminateCalls = @()
		$script:browserCalls = @()
		$script:swaggerCalls = @()
		$script:setLayoutCalls = @()
		$script:prepareLayoutCalls = @()
		$script:openTerminalCalls = @()

		$script:resolveSelectionCalls = @()
		$script:workspaceStateCalls = @()
		$script:benchmarkCalls = @()
		$script:rerunCommandCalls = @()
		$script:envDuringOpen = $null

		$global:Configuration = @{
			DefaultWorkspace           = ''
			WorkspaceActions           = @()
			ProjectTerminals           = @()
			BrowserGroups              = @()
			Universal                  = @{ DefaultBrowser = 'Firefox' }
			# The shipped default: measurement is opt-in.
			WorkspaceBenchmark         = @{ Enabled = $false; Display = 'Table'; Last = 10 }
			# What the action scopes (Machine / LayoutMachine) are resolved against.
			ValidMachineTypes          = @('PC', 'Laptop', 'Work', 'Test')
			LayoutMachineTypeOverrides = @{ PC = ''; Laptop = ''; Work = ''; Test = '' }
			SmallDisplayMachineType    = ''
		}
		$global:MachineType = 'PC'

		$script:previousWtProjectTab = $env:WT_PROJECT_TAB
		Remove-Item Env:WT_PROJECT_TAB -ErrorAction SilentlyContinue

		$script:previousAlongsideShellMarker = $env:OPEN_WORKSPACE_ALONGSIDE_SHELL
		Remove-Item Env:OPEN_WORKSPACE_ALONGSIDE_SHELL -ErrorAction SilentlyContinue
	}

	AfterEach {
		if ($null -ne $script:previousWtProjectTab) {
			$env:WT_PROJECT_TAB = $script:previousWtProjectTab
		}
		else {
			Remove-Item Env:WT_PROJECT_TAB -ErrorAction SilentlyContinue
		}

		if ($null -ne $script:previousAlongsideShellMarker) {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = $script:previousAlongsideShellMarker
		}
		else {
			Remove-Item Env:OPEN_WORKSPACE_ALONGSIDE_SHELL -ErrorAction SilentlyContinue
		}
	}

	It "executes configured actions in order" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
			@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
		)

		Open-Workspace -Workspace 'TestWorkspace'

		$script:invokedActions.Count | Should -Be 2
		$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
		$script:invokedActions[0].Alpha | Should -Be 1
		$script:invokedActions[1].Name | Should -Be 'Test-ActionTwo'
		$script:invokedActions[1].Beta | Should -Be 2
	}

	Context "machine-scoped actions" {
		BeforeEach {
			Mock Write-LogError { }
			Mock Get-LayoutMachineType { 'PC' }
		}

		It "skips an action whose Machine scope does not cover the detected machine type and runs the rest in order" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 }; Machine = 'Laptop' },
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 3 }; Machine = 'PC/Work' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 2
			$script:invokedActions[0].Alpha | Should -Be 1
			$script:invokedActions[1].Alpha | Should -Be 3
			# Nothing asked for the layout set, so it is never resolved.
			Should -Invoke Get-LayoutMachineType -Times 0
		}

		It "matches LayoutMachine against the layout set, not the detected machine type" {
			# The PC redirected to the Work layouts (LayoutMachineTypeOverrides.PC = "Work").
			Mock Get-LayoutMachineType { 'Work' }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 2 }; LayoutMachine = 'PC' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 1 }; LayoutMachine = 'Laptop/Work' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Name | Should -Be 'Test-ActionTwo'
			Should -Invoke Get-LayoutMachineType -Times 1 -Exactly
		}

		It "accepts a layout set from LayoutMachineTypeOverrides as a LayoutMachine token" {
			$global:Configuration.LayoutMachineTypeOverrides = @{ PC = 'Temp' }
			Mock Get-LayoutMachineType { 'Temp' }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 }; LayoutMachine = 'Temp' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 }; LayoutMachine = 'PC' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
			Should -Invoke Write-LogError -Times 0
		}

		It "leaves a scoped-out Set-WorkspaceWindowLayout out of the early preparation as well as the action loop" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' }; Machine = 'Laptop' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:prepareLayoutCalls.Count | Should -Be 0
			$script:setLayoutCalls.Count | Should -Be 0
		}

		It "honours a scoped Return only on the machines it names" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Return'; Machine = 'Laptop' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'
			$script:invokedActions.Count | Should -Be 2

			$script:invokedActions = @()
			(Get-OrderedEntry $global:Configuration.WorkspaceActions 'TestWorkspace')[1].Machine = 'PC'

			Open-Workspace -Workspace 'TestWorkspace'
			$script:invokedActions.Count | Should -Be 1
		}

		It "runs nothing and records nothing when every action is scoped to another machine" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 }; Machine = 'Laptop' },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' }; LayoutMachine = 'Laptop' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 0
			$script:prepareLayoutCalls.Count | Should -Be 0
			$script:setLayoutCalls.Count | Should -Be 0
			$script:workspaceStateCalls.Count | Should -Be 0
		}

		It "reports an unknown scope token with the workspace and action named, and skips that action" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 }; Machine = 'Labtop' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Name | Should -Be 'Test-ActionTwo'
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*[[]Labtop]*' -and $Message -like '*WorkspaceActions.TestWorkspace [[]Test-ActionOne]*' }
		}

		It "hands a LayoutMachineParameters row to the action on the layout set it names, and nothing extra elsewhere" {
			# One entry for every machine: the PC's own layout set gets two windows, everything else one.
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('Google') }; LayoutMachineParameters = @{ PC = @{ Instances = 2 } } }
			)

			Mock Get-LayoutMachineType { 'Work' }
			Open-Workspace -Workspace 'TestWorkspace'

			$script:browserCalls.Count | Should -Be 1
			$script:browserCalls[0].Groups | Should -Be @('Google')
			$script:browserCalls[0].InstancesBound | Should -BeFalse

			$script:browserCalls = @()
			Mock Get-LayoutMachineType { 'PC' }
			Open-Workspace -Workspace 'TestWorkspace'

			$script:browserCalls.Count | Should -Be 1
			$script:browserCalls[0].Instances | Should -Be 2
		}

		It "leaves a parameter unbound when a MachineParameters row sets it to null" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('Google'); Instances = 3 }; MachineParameters = @{ PC = @{ Groups = $null } } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:browserCalls.Count | Should -Be 1
			$script:browserCalls[0].GroupsBound | Should -BeFalse
			$script:browserCalls[0].Instances | Should -Be 3
		}

		It "prepares the layout with the merged parameters when the layout action carries a row" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' }; MachineParameters = @{ PC = @{ WorkspaceName = 'TestWorkspaceWide' } } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls.Count | Should -Be 1
			$script:prepareLayoutCalls[0].WorkspaceName | Should -Be 'TestWorkspaceWide'
			$script:setLayoutCalls.Count | Should -Be 1
			$script:setLayoutCalls[0].WorkspaceName | Should -Be 'TestWorkspaceWide'
		}
	}

	Context "workspace benchmark" {
		BeforeEach {
			# Opt in for this context; Display None keeps the tests free of console rendering.
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'None'; Last = 10 }
		}

		It "records nothing while WorkspaceBenchmark.Enabled is off, which is the shipped default" {
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $false; Display = 'Table'; Last = 10 }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:benchmarkCalls.Count | Should -Be 0
			Should -Invoke Get-WorkspaceBenchmark -Times 0
		}

		It "shows the workspace's recent runs as a table after the row is written when Display is Table" {
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'Table'; Last = 5 }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			# The one-line summary is suppressed in favour of the table.
			$script:benchmarkCalls[0].Quiet | Should -BeTrue
			Should -Invoke Get-WorkspaceBenchmark -Times 1 -Exactly -ParameterFilter { $Workspace -eq 'TestWorkspace' -and $Last -eq 5 -and $Formatted }
		}

		It "stamps the row with WorkspaceBenchmark.Source, empty for an everyday open" {
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'None' }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'
			$script:benchmarkCalls[0].Source | Should -Be ''

			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'None'; Source = 'Measure-WorkspaceOpen 20260907-135804' }
			Open-Workspace -Workspace 'TestWorkspace'
			$script:benchmarkCalls[1].Source | Should -Be 'Measure-WorkspaceOpen 20260907-135804'
		}

		It "prints the one-line summary instead of the table when Display is Line" {
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'Line' }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			$script:benchmarkCalls[0].Quiet | Should -BeFalse
			Should -Invoke Get-WorkspaceBenchmark -Times 0
		}

		It "records one benchmark row per workspace with every executed action timed, in order" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			$script:benchmarkCalls[0].Workspace | Should -Be 'TestWorkspace'
			$script:benchmarkCalls[0].Alongside | Should -BeFalse
			@($script:benchmarkCalls[0].ActionTimings.Action) | Should -Be @('Test-ActionOne', 'Test-ActionTwo')
			$script:benchmarkCalls[0].TotalSeconds | Should -BeGreaterOrEqual 0
			# No layout action ran, so no layout record is attached.
			$script:benchmarkCalls[0].LayoutTimings | Should -BeNullOrEmpty
		}

		It "times the Open-Project action too" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			@($script:benchmarkCalls[0].ActionTimings.Action) | Should -Be @('Open-Project')
		}

		It "attaches the layout phase record only when it was produced by this open" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)
			# A record left by an earlier open in the same session must not be attributed to this one.
			Mock Get-WorkspaceLayoutTimings { [PSCustomObject]@{ Workspace = 'Stale'; RecordedAt = [DateTimeOffset]::Now.AddMinutes(-5) } }

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			$script:benchmarkCalls[0].LayoutTimings | Should -BeNullOrEmpty

			Mock Get-WorkspaceLayoutTimings { [PSCustomObject]@{ Workspace = 'TestWorkspace'; RecordedAt = [DateTimeOffset]::Now.AddMinutes(5) } }
			$script:benchmarkCalls = @()

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			$script:benchmarkCalls[0].LayoutTimings.Workspace | Should -Be 'TestWorkspace'
		}

		It "writes the row before a terminating Terminate-WindowsTerminalTabs action ends the process" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:terminateCalls.Count | Should -Be 1
			$script:benchmarkCalls.Count | Should -Be 1
			@($script:benchmarkCalls[0].ActionTimings.Action) | Should -Be @('Test-ActionOne')
		}
	}

	Context "menu" {
		It "offers the workspaces in the order WorkspaceActions defines them" {
			# The whole point of the ordered section: the menu follows the file, with no second
			# list to keep in sync. Alphabetical order would put Alpha first.
			Set-TestWorkspace 'Zulu' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })
			Set-TestWorkspace 'Alpha' @(@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } })

			Open-Workspace

			@($script:resolveSelectionCalls[0].OptionList) | Should -Be @('Zulu', 'Alpha')
		}

		It "hands the menu the groups the workspaces are written in, and opens one by its name" {
			Set-TestWorkspace 'Zulu' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })
			Set-TestWorkspace 'Alpha' @(@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } })
			$global:Configuration.MenuGroups = @{ WorkspaceActions = @(@{ Work = @(, @{ Zulu = 'Zulu' }) }, @{ Alpha = 'Alpha' }) }
			Mock Resolve-Selection {
				param($InputObject, $OptionList, $OptionGroups, $MenuTitle, $PromptMessage, [switch]$AllowEmptyPromptResponse, [switch]$AllowMultipleSelections)
				$script:menuCall = [PSCustomObject]@{ OptionList = @($OptionList); Top = @($OptionGroups | ForEach-Object { @($_.Keys)[0] }); Inside = @($OptionGroups[0].Work | ForEach-Object { @($_.Keys)[0] }) }
				'Alpha'
			}

			Open-Workspace

			$script:menuCall.OptionList | Should -Be @('Zulu', 'Alpha')
			$script:menuCall.Top | Should -Be @('Work', 'Alpha')
			$script:menuCall.Inside | Should -Be @('Zulu')
			@($script:invokedActions | ForEach-Object { $_.Name }) | Should -Be @('Test-ActionTwo')
		}
	}

	Context "default workspace on empty selection" {
		It "opens the configured DefaultWorkspace when the menu response is empty" {
			$global:Configuration.DefaultWorkspace = 'FallbackWorkspace'
			Set-TestWorkspace 'FallbackWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 11 } }
			)

			# No -Workspace argument: the mocked Resolve-Selection returns its (empty)
			# InputObject, which is exactly what the real one returns for a bare [Enter].
			Open-Workspace

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
			$script:invokedActions[0].Alpha | Should -Be 11
		}

		It "advertises the configured DefaultWorkspace by name in the prompt" {
			$global:Configuration.DefaultWorkspace = 'FallbackWorkspace'
			Set-TestWorkspace 'FallbackWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 11 } }
			)

			Open-Workspace

			$script:resolveSelectionCalls.Count | Should -Be 1
			$script:resolveSelectionCalls[0].PromptMessage | Should -Match 'press \[Enter\] to open default workspace => FallbackWorkspace$'
		}

		It "offers to cancel and opens nothing when no DefaultWorkspace is configured" {
			$global:Configuration.DefaultWorkspace = ''
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace

			$script:invokedActions.Count | Should -Be 0
			$script:resolveSelectionCalls[0].PromptMessage | Should -Match 'press \[Enter\] to cancel$'
			$script:resolveSelectionCalls[0].PromptMessage | Should -Not -BeLike '*default workspace*'
		}

		It "falls back to the cancel prompt when DefaultWorkspace has no WorkspaceActions entry" {
			# Advertising a default whose open could only log "No actions configured" would be
			# the same broken promise the config key exists to fix.
			$global:Configuration.DefaultWorkspace = 'GhostWorkspace'

			Open-Workspace

			$script:invokedActions.Count | Should -Be 0
			$script:resolveSelectionCalls[0].PromptMessage | Should -Match 'press \[Enter\] to cancel$'
		}

		It "does not fall back to the default when an explicit -Workspace argument resolves to nothing" {
			$global:Configuration.DefaultWorkspace = 'FallbackWorkspace'
			Set-TestWorkspace 'FallbackWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 11 } }
			)
			# A mistyped name is dropped by Resolve-Selection's InputObject path. That is a bad
			# argument, not a request for the default - only the interactive [Enter] falls back.
			Mock Resolve-Selection { @() }

			Open-Workspace -Workspace 'Mistyped'

			$script:invokedActions.Count | Should -Be 0
		}

		It "opens the explicitly named workspace rather than the default" {
			$global:Configuration.DefaultWorkspace = 'FallbackWorkspace'
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)
			Set-TestWorkspace 'FallbackWorkspace' @(
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
		}
	}

	It "forwards ExtraArgs to actions only when parameter is not already configured" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{} },
			@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alpha 77 -Beta 99

		$script:invokedActions.Count | Should -Be 2
		$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
		$script:invokedActions[0].Alpha | Should -Be 77
		$script:invokedActions[1].Name | Should -Be 'Test-ActionTwo'
		$script:invokedActions[1].Beta | Should -Be 2
	}

	Context "workspace-context handoff" {
		It "hands the workspace being opened to every action that declares CurrentWorkspace" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-WorkspaceAwareAction' }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].CurrentWorkspace | Should -Be 'TestWorkspace'
		}

		It "lets a configured CurrentWorkspace parameter win over the injected one" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-WorkspaceAwareAction'; Parameters = @{ CurrentWorkspace = 'Elsewhere' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions[0].CurrentWorkspace | Should -Be 'Elsewhere'
		}
	}

	It "relaunches -Alongside into a new shell window without running any actions" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:invokedActions.Count | Should -Be 0
		Should -Invoke Get-VirtualDesktopCount -Times 0 -Exactly
		$script:openTerminalCalls.Count | Should -Be 1
		$command = $script:openTerminalCalls[0].Command
		$command | Should -BeLike "*`$env:WT_PROJECT_TAB = `$null;*"
		$command | Should -BeLike "*`$env:OPEN_WORKSPACE_START_UTC = '*'*"
		$command | Should -BeLike "*`$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1';*"
		$command | Should -BeLike "*Open-Workspace -Workspace 'TestWorkspace' -Alongside"
	}

	It "creates the relaunch window under an explicit ID and hands it to the child via WT_WINDOW_ID" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:openTerminalCalls.Count | Should -Be 1
		$windowId = $script:openTerminalCalls[0].WindowId
		$windowId | Should -Not -BeNullOrEmpty
		{ [guid]::Parse($windowId) } | Should -Not -Throw
		$script:openTerminalCalls[0].Command | Should -BeLike "*`$env:WT_WINDOW_ID = '$windowId';*"
	}

	It "forwards Project and ExtraArgs in the relaunch command" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Project 'ProjectA' -Alongside -Override -CustomParam 'some value'

		$script:openTerminalCalls.Count | Should -Be 1
		$script:openTerminalCalls[0].Command |
			Should -BeLike "*Open-Workspace -Workspace 'TestWorkspace' -Project 'ProjectA' -Alongside -Override -CustomParam 'some value'"
	}

	It "runs Terminate-WindowsTerminalTabs -OnlyCurrent inside the relaunched alongside shell" {
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:openTerminalCalls.Count | Should -Be 0
		$script:terminateCalls.Count | Should -Be 1
		$script:terminateCalls[0].OnlyCurrent | Should -BeTrue
		Should -Invoke Get-VirtualDesktopCount -Times 1 -Exactly
	}

	It "skips the alongside open when the next desktop index cannot be determined" {
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
		)
		# Desktop enumeration failed (stale RPC): the offset is unknown. Proceeding with
		# offset 0 would open this workspace ON TOP of the existing one - the exact thing
		# -Alongside exists to prevent - so the workspace must be skipped entirely.
		Mock Get-VirtualDesktopCount { throw "The RPC server is unavailable. (0x800706BA)" }

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:invokedActions.Count | Should -Be 0
	}

	It "forces InSameShell on actions inside the relaunched alongside shell and consumes the marker" {
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ShellAwareAction'; Parameters = @{ Alpha = 5 } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:openTerminalCalls.Count | Should -Be 0
		$script:invokedActions.Count | Should -Be 1
		$script:invokedActions[0].Name | Should -Be 'Test-ShellAwareAction'
		$script:invokedActions[0].Alpha | Should -Be 5
		$script:invokedActions[0].InSameShell | Should -BeTrue
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL | Should -BeNullOrEmpty
	}

	It "does not force InSameShell when opening without Alongside" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ShellAwareAction'; Parameters = @{ Alpha = 6 } }
		)

		Open-Workspace -Workspace 'TestWorkspace'

		$script:openTerminalCalls.Count | Should -Be 0
		$script:invokedActions.Count | Should -Be 1
		$script:invokedActions[0].InSameShell | Should -BeFalse
	}

	It "skips Terminate-WindowsTerminalTabs -OnlyCurrent when caller tab belongs to same workspace project" {
		$global:Configuration.ProjectTerminals = @(
			@{ Name = 'ProjectA'; Paths = @('Api') }
		)
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
			@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
		)
		$env:WT_PROJECT_TAB = 'ProjectA.Api'

		Open-Workspace -Workspace 'TestWorkspace'

		$script:terminateCalls.Count | Should -Be 0
	}

	It "does not skip Terminate-WindowsTerminalTabs -OnlyCurrent when caller tab is from a different workspace" {
		$global:Configuration.ProjectTerminals = @(
			@{ Name = 'ProjectA'; Paths = @('Api') }
		)
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
			@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
		)
		$env:WT_PROJECT_TAB = 'OtherWorkspace.Api'

		Open-Workspace -Workspace 'TestWorkspace'

		$script:terminateCalls.Count | Should -Be 1
		$script:terminateCalls[0].OnlyCurrent | Should -BeTrue
	}

	It "continues executing later actions when one action throws" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Test-ThrowingAction'; Parameters = @{} },
			@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 42 } }
		)

		Open-Workspace -Workspace 'TestWorkspace'

		$script:invokedActions.Count | Should -Be 1
		$script:invokedActions[0].Name | Should -Be 'Test-ActionTwo'
		$script:invokedActions[0].Beta | Should -Be 42
	}

	It "short-circuits remaining actions when Return action is encountered" {
		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Return'; Parameters = @{} },
			@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 7 } }
		)

		Open-Workspace -Workspace 'TestWorkspace'

		$script:invokedActions.Count | Should -Be 0
	}

	Context "teardown tracking" {
		It "records what the open produced so Close-Workspace can close it" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls.Count | Should -Be 1
			$script:workspaceStateCalls[0].Workspace | Should -Be 'TestWorkspace'
			$script:workspaceStateCalls[0].Alongside | Should -BeFalse
		}

		It "captures the terminal tab strip before the actions run" {
			# Tabs are not top-level windows, so the window capture cannot see them; without this
			# snapshot every tab in every terminal would look newly created.
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			Should -Invoke Get-TerminalTabSnapshot -Times 1
		}

		It "captures the tab strip again before the layout parks the terminal, and records that one" {
			# The layout action is what moves the terminal onto one of the workspace's own desktops,
			# and Windows Terminal shows no tab strip while its desktop is off screen. Reading it at
			# record time therefore costs a desktop round trip - which the user sees as the view
			# jumping to the terminal and back AFTER the workspace's final Focus-VirtualDesktop
			# landing. Each mocked read is labelled so the snapshot handed to the recorder identifies
			# itself: it must be the second (pre-layout) one, and there must be no third.
			$script:tabSnapshotReads = 0
			Mock Get-TerminalTabSnapshot {
				param([switch]$EnsureVisible)
				$script:tabSnapshotReads++
				@{ 777 = @("read$script:tabSnapshotReads") }
			}

			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:tabSnapshotReads | Should -Be 2
			@($script:workspaceStateCalls[0].PreCapturedTerminalTabs[777]) | Should -Be @('read2')
		}

		It "forwards no pre-captured tab strip when the workspace has no layout action" {
			# Nothing moved the terminal, so there is nothing to pre-capture and the recorder is left
			# to read the tab strip itself - which costs no desktop switch either.
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls[0].PreCapturedTerminalTabs | Should -BeNullOrEmpty
		}

		It "records the terminal window a plain open was typed in" {
			Mock Resolve-HostingTerminalTab { [pscustomobject]@{ Handle = [IntPtr]407; ProcessId = 44; TabTitle = 'PowerShell'; Exact = $true } }
			Set-TestWorkspace -Name 'Demo' -Actions @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })

			Open-Workspace -Workspace 'Demo'

			$script:workspaceStateCalls[0].ShellWindowHandle | Should -Be 407
		}

		It "records no terminal window when it could only be guessed" {
			Mock Resolve-HostingTerminalTab { [pscustomobject]@{ Handle = [IntPtr]407; ProcessId = 44; TabTitle = 'PowerShell'; Exact = $false } }
			Set-TestWorkspace -Name 'Demo' -Actions @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })

			Open-Workspace -Workspace 'Demo'

			$script:workspaceStateCalls[0].ShellWindowHandle | Should -Be 0
		}

		It "hands the earlier entry of the same workspace to the tracker, and no other" {
			Mock Get-WorkspaceState {
				[pscustomobject]@{ Entries = @(
						@{ Workspace = 'demo'; ShellPid = 11; ShellWindow = 407; TerminalTabs = @(@{ WindowHandle = 407; Title = 'Demo.ROOT' }) },
						@{ Workspace = 'Other'; ShellPid = 12; ShellWindow = 0; TerminalTabs = @() }
					)
				}
			}
			Mock Resolve-HostingTerminalTab { [pscustomobject]@{ Handle = [IntPtr]407; ProcessId = 44; TabTitle = 'PowerShell'; Exact = $true } }
			Set-TestWorkspace -Name 'Demo' -Actions @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })

			Open-Workspace -Workspace 'Demo'

			@($script:workspaceStateCalls[0].PreviousEntry).Count | Should -Be 1
			$script:workspaceStateCalls[0].PreviousEntry[0].ShellPid | Should -Be 11
			$script:workspaceStateCalls[0].ShellWindowHandle | Should -Be 407
		}

		It "does not take one of the workspace's own tabs for the shell it was typed in" {
			Mock Get-WorkspaceState {
				[pscustomobject]@{ Entries = @(
						@{ Workspace = 'Demo'; ShellPid = 11; ShellWindow = 0; TerminalTabs = @(@{ WindowHandle = 407; Title = 'Demo.ROOT' }) }
					)
				}
			}
			Mock Resolve-HostingTerminalTab { [pscustomobject]@{ Handle = [IntPtr]407; ProcessId = 44; TabTitle = 'Demo.ROOT'; Exact = $true } }
			Set-TestWorkspace -Name 'Demo' -Actions @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })

			Open-Workspace -Workspace 'Demo'

			$script:workspaceStateCalls[0].ShellWindowHandle | Should -Be 0
		}

		It "lets a plain open claim what is already on screen" {
			# Otherwise an app that was already running produced no new window, is never recorded,
			# and survives every teardown from then on.
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls[0].AdoptUnclaimed | Should -BeTrue
			$script:workspaceStateCalls[0].Append | Should -BeFalse
		}

		It "never claims on an alongside open, which would steal another workspace's windows" {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			$script:workspaceStateCalls[0].AdoptUnclaimed | Should -BeFalse
		}

		It "records the alongside mode and desktop offset the open ran with" {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			$script:workspaceStateCalls.Count | Should -Be 1
			$script:workspaceStateCalls[0].Alongside | Should -BeTrue
			$script:workspaceStateCalls[0].DesktopOffset | Should -Be 3
			# Its window is one it created, so the diff records it whole and it is not looked up again.
			$script:workspaceStateCalls[0].ShellWindowHandle | Should -Be 0
			Should -Invoke Resolve-HostingTerminalTab -Times 0 -Exactly
		}

		It "records before a terminating action exits the process" {
			# Terminate-WindowsTerminalTabs -OnlyCurrent ends the process, so a record written after
			# the action loop would never happen and the workspace would be untrackable.
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls.Count | Should -Be 1
			$script:workspaceStateCalls[0].Workspace | Should -Be 'TestWorkspace'
		}

		It "records exactly once when a terminating action is present" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ IncludeCurrent = $true } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls.Count | Should -Be 1
		}

		It "records nothing when a Return action aborts the open" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Return'; Parameters = @{} },
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls.Count | Should -Be 0
		}

		It "records nothing when the workspace has no configured actions" {
			$global:Configuration.WorkspaceActions = @{}

			Open-Workspace -Workspace 'TestWorkspace'

			$script:workspaceStateCalls.Count | Should -Be 0
		}

		It "records nothing for an -Alongside invocation that only relaunches" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			$script:workspaceStateCalls.Count | Should -Be 0
		}
	}

	Context "preserving alongside workspaces on a plain open" {
		BeforeEach {
			$protectedHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$protectedHandles.Add([IntPtr]60)
			$script:testProtection = [PSCustomObject]@{
				Entries       = @([ordered]@{ Workspace = 'AlongsideB'; Alongside = $true; DesktopOffset = 3; Windows = @() })
				WindowHandles = $protectedHandles
			}
		}

		It "threads the protected handles to the layout action and the preserved entries to the tracker write" {
			Mock Get-WorkspaceOpenProtection { $script:testProtection }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:setLayoutCalls.Count | Should -Be 1
			$script:setLayoutCalls[0].ProtectedWindowHandles.Contains([IntPtr]60) | Should -BeTrue
			$script:workspaceStateCalls.Count | Should -Be 1
			@($script:workspaceStateCalls[0].PreserveEntry).Count | Should -Be 1
			$script:workspaceStateCalls[0].PreserveEntry[0].Workspace | Should -Be 'AlongsideB'
			$script:workspaceStateCalls[0].ProtectedWindowHandles.Contains([IntPtr]60) | Should -BeTrue
		}

		It "resolves protection once, before any action can spawn a process" {
			# A window created mid-run must never be mistaken for a protected one, and re-reading
			# the tracker per action would race the very writes this open performs.
			Mock Get-WorkspaceOpenProtection { $script:testProtection }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			Should -Invoke Get-WorkspaceOpenProtection -Times 1 -Exactly
		}

		It "names the workspaces it is opening so their own alongside instances are adopted, not preserved" {
			# "Open-Workspace Server" after "Open-Workspace Server -Alongside" is a re-layout of the
			# same workspace, not a second copy: its alongside entry must not reach the protection set.
			Mock Get-WorkspaceOpenProtection { $null }
			Set-TestWorkspace 'TestWorkspace' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })

			Open-Workspace -Workspace 'TestWorkspace'

			Should -Invoke Get-WorkspaceOpenProtection -Times 1 -Exactly -ParameterFilter {
				@($Opening).Count -eq 1 -and @($Opening)[0] -eq 'TestWorkspace'
			}
		}

		It "never resolves protection for an alongside open, which adds without destroying" {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
			Mock Get-WorkspaceOpenProtection { $script:testProtection }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			Should -Invoke Get-WorkspaceOpenProtection -Times 0 -Exactly
			$script:setLayoutCalls[0].ProtectedWindowHandlesBound | Should -BeFalse
		}

		It "binds no protection parameters at all when there is nothing to preserve" {
			# The parameters must be OMITTED, never bound to $null - a bound $null would defeat
			# downstream defaulting (e.g. the layout's self-derive path).
			Mock Get-WorkspaceOpenProtection { $null }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:setLayoutCalls[0].ProtectedWindowHandlesBound | Should -BeFalse
			$script:workspaceStateCalls[0].PreserveEntryBound | Should -BeFalse
			$script:workspaceStateCalls[0].ProtectedWindowHandlesBound | Should -BeFalse
		}
	}

	Context "opening several workspaces" {
		BeforeEach {
			# What happened, in order, so that a test can say what came before the hand-over
			$script:events = @()
			$script:handOvers = @()
			$script:windowComesUp = $true
			Mock Start-AlongsideWorkspace {
				$script:events += "next:$($Workspace -join ',')"
				$script:handOvers += [PSCustomObject]@{ Workspace = @($Workspace); Project = $Project; ExtraArgs = @($ExtraArgs); StartUtc = $StartUtc; TimeoutSeconds = $TimeoutSeconds }
				$script:windowComesUp
			}
			Mock Terminate-WindowsTerminalTabs {
				$script:events += "close:$(if ($OnlyCurrent) { 'this tab' } elseif ($IncludeCurrent) { 'all' } else { 'the others' })"
			}
			Mock Save-WorkspaceState { $script:events += "record:$Workspace" }

			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } })
			Set-TestWorkspace 'WorkspaceB' @(@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 } })
			Set-TestWorkspace 'WorkspaceC' @(@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 3 } })
		}

		It "opens the first and leaves the others, in order, to the next shell" {
			$before = [DateTimeOffset]::UtcNow

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceC'

			@($script:invokedActions.Name) | Should -Be @('Test-ActionOne')
			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceB,WorkspaceC')
			# The window has to be there before this shell may end, and the duration counts from the start
			$script:handOvers[0].TimeoutSeconds | Should -BeGreaterThan 0
			$script:handOvers[0].StartUtc | Should -BeGreaterOrEqual $before.AddSeconds(-1)
			$script:handOvers[0].StartUtc | Should -BeLessOrEqual ([DateTimeOffset]::UtcNow)
		}

		It "hands nothing over when one workspace is opened" {
			Open-Workspace -Workspace 'WorkspaceA'

			$script:events | Should -Be @('record:WorkspaceA')
		}

		It "opens a workspace that is named twice once" {
			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceA', 'WorkspaceB'

			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceB')
		}

		It "goes on the same way inside an alongside shell" {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'

			Open-Workspace -Workspace 'WorkspaceB', 'WorkspaceC' -Alongside

			@($script:invokedActions.Name) | Should -Be @('Test-ActionTwo')
			$script:events | Should -Be @('record:WorkspaceB', 'next:WorkspaceC')
			Should -Invoke Get-VirtualDesktopCount -Times 1 -Exactly
		}

		It "hands over before it ends with <Case>" -ForEach @(
			@{ Case = '-OnlyCurrent'; Parameters = @{ OnlyCurrent = $true }; Expected = @('record:WorkspaceA', 'next:WorkspaceB', 'close:this tab') }
			# -IncludeCurrent stops Windows Terminal itself, the window of the next workspace with it
			@{ Case = '-IncludeCurrent'; Parameters = @{ IncludeCurrent = $true }; Expected = @('record:WorkspaceA', 'close:the others', 'next:WorkspaceB', 'close:this tab') }
		) {
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = $Parameters })

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:events | Should -Be $Expected
			$script:handOvers.Count | Should -Be 1
		}

		It "opens the next one also when closing the other terminals fails" {
			Mock Write-LogError { }
			Mock Terminate-WindowsTerminalTabs {
				if (-not $OnlyCurrent) { throw 'made up' }
				$script:events += 'close:this tab'
			}
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ IncludeCurrent = $true } })

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceB', 'close:this tab')
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*made up*' }
		}

		It "closes every terminal as configured when nothing follows" {
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ IncludeCurrent = $true } })

			Open-Workspace -Workspace 'WorkspaceA'

			$script:events | Should -Be @('record:WorkspaceA', 'close:all')
		}

		It "keeps its tab open when the next window does not come up" {
			$script:windowComesUp = $false
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } })

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceB')
		}

		It "hands over when closing its tab is skipped, in one of the workspace's own project tabs" {
			$global:Configuration.ProjectTerminals = @(@{ Name = 'ProjectA'; Paths = @('Api') })
			Set-TestWorkspace 'WorkspaceA' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Terminate-WindowsTerminalTabs'; Parameters = @{ OnlyCurrent = $true } }
			)
			$env:WT_PROJECT_TAB = 'ProjectA.Api'

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceB')
		}

		It "opens nothing else after a workspace with Return" {
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Return'; Parameters = @{} })

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:events.Count | Should -Be 0
			$script:invokedActions.Count | Should -Be 0
		}

		It "opens the next one in its place when the first has <Case>" -ForEach @(
			@{ Case = 'no actions'; Actions = @() }
			@{ Case = 'no action for this machine'; Actions = @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 }; Machine = 'Laptop' }) }
		) {
			Set-TestWorkspace 'WorkspaceA' $Actions

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceC'

			@($script:invokedActions.Name) | Should -Be @('Test-ActionTwo')
			$script:events | Should -Be @('record:WorkspaceB', 'next:WorkspaceC')
			$script:rerunCommandCalls[0].Command | Should -Be "Open-Workspace -Workspace 'WorkspaceB', 'WorkspaceC'"
		}

		It "records the first and the ones that follow for a rerun" {
			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceC'

			$script:rerunCommandCalls[0].Command | Should -Be "Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceC'"
		}

		It "leaves a later one that still stands alongside as it is" {
			Mock Get-WorkspaceOpenProtection {
				[PSCustomObject]@{ Entries = @([ordered]@{ Workspace = 'WorkspaceB'; Alongside = $true }); WindowHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]' }
			}
			Mock Write-LogWarning { }

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB', 'WorkspaceC'

			$script:events | Should -Be @('record:WorkspaceA', 'next:WorkspaceC')
			$script:rerunCommandCalls[0].Command | Should -Be "Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceC'"
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*[[]WorkspaceB]*' }
			# Only the one this shell opens is taken over; the names after it would lose their windows
			Should -Invoke Get-WorkspaceOpenProtection -Times 1 -Exactly -ParameterFilter { @($Opening).Count -eq 1 -and @($Opening)[0] -eq 'WorkspaceA' }
		}

		It "passes on -Project and the other arguments" {
			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB' -Project 'ProjectA' -Override -CustomParam 'some value'

			$script:handOvers[0].Project | Should -Be 'ProjectA'
			$script:handOvers[0].ExtraArgs | Should -Be @('-Override', '-CustomParam', 'some value')
		}

		It "keeps a project picked in the menu to the workspace it was picked for" {
			$global:Configuration.ProjectActions = @(, @{ ProjectA = @(, @{ Action = 'Open-Browser' }) })
			Set-TestWorkspace 'WorkspaceA' @(@{ Action = 'Open-Project' })
			Mock Resolve-Selection { if ($MenuTitle -match 'projects') { 'ProjectA' } else { $InputObject } }

			Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'

			$script:handOvers[0].Project | Should -BeNullOrEmpty
			$script:rerunCommandCalls[0].Command | Should -Be "Open-Workspace -Workspace 'WorkspaceA', 'WorkspaceB'"
		}
	}

	It "forwards desktop offset and pre-captured windows to Set-WorkspaceWindowLayout when opening alongside" {
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'
		Mock Get-WindowHandle {
			@([PSCustomObject]@{ Handle = [IntPtr]55; Title = 'Existing'; ProcessId = 1 })
		}

		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:setLayoutCalls.Count | Should -Be 1
		$script:setLayoutCalls[0].WorkspaceName | Should -Be 'TestWorkspace'
		$script:setLayoutCalls[0].DesktopOffset | Should -Be 3
		$script:setLayoutCalls[0].Alongside | Should -BeTrue
		$script:setLayoutCalls[0].PreCapturedExistingWindows.Count | Should -Be 1
	}

	It "excludes its own hosting terminal window from pre-captured windows in the alongside shell" {
		$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'

		# The title-probe query (-ProcessName WindowsTerminal) sees the probe marker in
		# this shell's own window title; the plain capture query returns both windows.
		Mock Get-WindowHandle {
			param($ProcessName)
			if ($ProcessName -eq 'WindowsTerminal') {
				@([PSCustomObject]@{ Handle = [IntPtr]777; Title = $Host.UI.RawUI.WindowTitle; ProcessId = 42 })
			}
			else {
				@(
					[PSCustomObject]@{ Handle = [IntPtr]555; Title = 'OtherWorkspaceWindow'; ProcessId = 1 },
					[PSCustomObject]@{ Handle = [IntPtr]777; Title = 'BootstrapWindow'; ProcessId = 42 }
				)
			}
		}

		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
		)

		Open-Workspace -Workspace 'TestWorkspace' -Alongside

		$script:setLayoutCalls.Count | Should -Be 1
		$script:setLayoutCalls[0].PreCapturedExistingWindows.Contains([IntPtr]555) | Should -BeTrue
		$script:setLayoutCalls[0].PreCapturedExistingWindows.Contains([IntPtr]777) | Should -BeFalse
	}

	It "keeps all pre-captured windows when opening without Alongside" {
		Mock Get-WindowHandle {
			param($ProcessName)
			@([PSCustomObject]@{ Handle = [IntPtr]777; Title = 'SomeWindow'; ProcessId = 42 })
		}

		Set-TestWorkspace 'TestWorkspace' @(
			@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
		)

		Open-Workspace -Workspace 'TestWorkspace'

		$script:setLayoutCalls.Count | Should -Be 1
		$script:setLayoutCalls[0].PreCapturedExistingWindows.Contains([IntPtr]777) | Should -BeTrue
	}

	Context "project context handoff" {
		It "no longer injects swagger groups into Open-Browser" {
			$global:Configuration.BrowserGroups = @(
				@{
					Swagger = @(
						@{ Name = 'ProjectA'; Url = 'https://localhost:5001/swagger' }
					)
				}
			)
			$global:Configuration.Universal.DefaultBrowser = 'Firefox'
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('General'); Browser = 'Firefox' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:browserCalls.Count | Should -Be 1
			$script:browserCalls[0].Groups | Should -Contain 'General'
			$script:browserCalls[0].Groups | Should -Not -Contain 'ProjectA'
			Should -Invoke Test-BrowserGroupAlreadyOpen -Times 0
		}

		It "substitutes {SelectedProjects} with the projects returned by Open-Project" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = '{SelectedProjects}' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			@($script:invokedActions[0].Alpha) | Should -Contain 'ProjectA'
		}

		It "prefers the explicit -Project argument over Open-Project's selection" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project' },
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = '{SelectedProjects}' } }
			)

			Open-Workspace -Workspace 'TestWorkspace' -Project 'CliProject'

			$script:invokedActions.Count | Should -Be 1
			@($script:invokedActions[0].Alpha) | Should -Be @('CliProject')
		}

		It "drops a {SelectedProjects} parameter when no projects resolve" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = '{SelectedProjects}' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Alpha | Should -BeNullOrEmpty
		}

		It "runs a configured Open-ProjectSwagger action with the selected projects" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('General') } },
				@{ Action = 'Open-ProjectSwagger'; Parameters = @{ Project = '{SelectedProjects}' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:browserCalls.Count | Should -Be 1
			$script:swaggerCalls.Count | Should -Be 1
			$script:swaggerCalls[0].Project | Should -Contain 'ProjectA'
		}

		It "invokes Open-ProjectSwagger without a Project when the token drops it" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-ProjectSwagger'; Parameters = @{ Project = '{SelectedProjects}' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			# The parameter is dropped, so the (real) action would no-op on its own
			$script:swaggerCalls.Count | Should -Be 1
			$script:swaggerCalls[0].Project | Should -BeNullOrEmpty
		}
	}

	Context "elapsed timer and rerun command stay out of the process environment" {
		# Both used to be process environment variables for the whole open. Every application and
		# terminal tab the open spawned inherited them, so a later Open-Workspace typed into such
		# a tab reported the time since the earlier open (597 s and 704 s in the session logs),
		# and a standalone layout escalation in a project tab would have respawned the whole
		# inherited workspace open.
		BeforeEach {
			$script:successLines = @()
			Mock Write-LogSuccess { $script:successLines += $Message }
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-CaptureEnvironmentAction'; Parameters = @{} }
			)
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', $null, 'Process')
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_ALONGSIDE_SHELL', $null, 'Process')
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COMMAND', $null, 'Process')
		}

		AfterEach {
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', $null, 'Process')
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_ALONGSIDE_SHELL', $null, 'Process')
			[Environment]::SetEnvironmentVariable('WORKSPACE_RERUN_COMMAND', $null, 'Process')
		}

		It "records the resolved invocation through Set-WorkspaceRerunCommand and clears it when the open ends" {
			Open-Workspace -Workspace 'TestWorkspace'

			$script:rerunCommandCalls.Count | Should -BeGreaterOrEqual 2
			$script:rerunCommandCalls[0].Clear | Should -BeFalse
			$script:rerunCommandCalls[0].Command | Should -Be "Open-Workspace -Workspace 'TestWorkspace'"
			$script:rerunCommandCalls[-1].Clear | Should -BeTrue
		}

		It "puts neither the timer nor the rerun command into the environment while actions run" {
			Open-Workspace -Workspace 'TestWorkspace'

			$script:envDuringOpen | Should -Not -BeNullOrEmpty
			$script:envDuringOpen.Timer | Should -BeNullOrEmpty
			$script:envDuringOpen.RerunCommand | Should -BeNullOrEmpty
			[Environment]::GetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', 'Process') | Should -BeNullOrEmpty
		}

		It "ignores an inherited timer start on a plain open and consumes it" {
			# A tab spawned by an earlier open carries that open's start; the summary must not.
			$tenMinutesAgo = [DateTimeOffset]::UtcNow.AddMinutes(-10).ToString('o')
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', $tenMinutesAgo, 'Process')

			Open-Workspace -Workspace 'TestWorkspace'

			$summary = @($script:successLines | Where-Object { $_ -like 'Workspace(s) opened in *' })
			$summary.Count | Should -Be 1
			[double]($summary[0] -replace '[^0-9.]', '') | Should -BeLessThan 60
			[Environment]::GetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', 'Process') | Should -BeNullOrEmpty
		}

		It "carries the handed-over start only inside the relaunched alongside shell, and consumes it" {
			# The bootstrap command sets both markers for the child shell: the reported duration
			# of an alongside open includes the relaunch.
			$fiveMinutesAgo = [DateTimeOffset]::UtcNow.AddMinutes(-5).ToString('o')
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', $fiveMinutesAgo, 'Process')
			[Environment]::SetEnvironmentVariable('OPEN_WORKSPACE_ALONGSIDE_SHELL', '1', 'Process')

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			$summary = @($script:successLines | Where-Object { $_ -like 'Workspace(s) opened in *' })
			$summary.Count | Should -Be 1
			[double]($summary[0] -replace '[^0-9.]', '') | Should -BeGreaterOrEqual 300
			[Environment]::GetEnvironmentVariable('OPEN_WORKSPACE_START_UTC', 'Process') | Should -BeNullOrEmpty
			# Consumed at entry, so the tabs this open spawns cannot inherit it either.
			$script:envDuringOpen.Timer | Should -BeNullOrEmpty
		}
	}

	Context "layout preparation ahead of the launch actions" {
		# The layout's preamble (RPC probe, layout file, desktop resize, FancyZones zone layouts)
		# depends on no window and used to run after every application had been launched, under
		# their start-up load. It now runs first, as Set-WorkspaceWindowLayout -PrepareOnly.
		BeforeEach {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)
		}

		It "prepares the desktops and zone layouts before the first launch action, then runs the layout action as before" {
			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls.Count | Should -Be 1
			$script:prepareLayoutCalls[0].WorkspaceName | Should -Be 'TestWorkspace'
			$script:prepareLayoutCalls[0].ActionsRunBefore | Should -Be 0
			($null -ne $script:prepareLayoutCalls[0].PreCapturedExistingWindows) | Should -BeTrue
			$script:setLayoutCalls.Count | Should -Be 1
			$script:setLayoutCalls[0].ActionsRunBefore | Should -Be 1
		}

		It "forwards the desktop offset and the alongside mode to the preparation of an alongside open" {
			$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'

			Open-Workspace -Workspace 'TestWorkspace' -Alongside

			$script:prepareLayoutCalls.Count | Should -Be 1
			$script:prepareLayoutCalls[0].DesktopOffset | Should -Be 3
			$script:prepareLayoutCalls[0].Alongside | Should -BeTrue
		}

		It "forwards the protected handles of a plain open to the preparation" {
			$protectedHandles = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			[void]$protectedHandles.Add([IntPtr]60)
			Mock Get-WorkspaceOpenProtection { [PSCustomObject]@{ Entries = @(); WindowHandles = $protectedHandles } }

			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls.Count | Should -Be 1
			$script:prepareLayoutCalls[0].ProtectedWindowHandles.Contains([IntPtr]60) | Should -BeTrue
		}

		It "skips the preparation when WorkspaceLayoutPrepareEarly is false" {
			$global:Configuration.WorkspaceLayoutPrepareEarly = $false

			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls.Count | Should -Be 0
			$script:setLayoutCalls.Count | Should -Be 1
		}

		It "skips the preparation for a workspace without a layout action" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls.Count | Should -Be 0
		}

		It "skips the preparation inside a window-only retry, which must leave the desktops alone" {
			[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', '1|1788349256', 'Process')
			try {
				Open-Workspace -Workspace 'TestWorkspace'
			}
			finally {
				[Environment]::SetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', $null, 'Process')
			}

			$script:prepareLayoutCalls.Count | Should -Be 0
			$script:setLayoutCalls.Count | Should -Be 1
		}

		It "times the preparation as its own layout action and folds its phases into the layout record of the benchmark row" {
			$global:Configuration.WorkspaceBenchmark = @{ Enabled = $true; Display = 'None'; Last = 10 }
			$script:timingsReads = 0
			Mock Get-WorkspaceLayoutTimings {
				$script:timingsReads++
				if ($script:timingsReads -eq 1) {
					[PSCustomObject]@{ Workspace = 'TestWorkspace'; Outcome = 'Prepared'; Attempts = 0; TotalSeconds = 1.5; Phases = [ordered]@{ Preamble = 0.5; Desktops = 0.4; FancyZones = 0.6 }; RecordedAt = [DateTimeOffset]::Now.AddSeconds(1) }
				}
				else {
					[PSCustomObject]@{ Workspace = 'TestWorkspace'; Outcome = 'Applied'; Attempts = 1; TotalSeconds = 10; Phases = [ordered]@{ Preamble = 0.1; Desktops = 0; FancyZones = 0.1; Wait = 8; Snap = 1.8 }; RecordedAt = [DateTimeOffset]::Now.AddSeconds(2) }
				}
			}

			Open-Workspace -Workspace 'TestWorkspace'

			$script:benchmarkCalls.Count | Should -Be 1
			@($script:benchmarkCalls[0].ActionTimings.Action) | Should -Be @('Set-WorkspaceWindowLayout -PrepareOnly', 'Test-ActionOne', 'Set-WorkspaceWindowLayout')
			$record = $script:benchmarkCalls[0].LayoutTimings
			$record.Outcome | Should -Be 'Applied'
			$record.Attempts | Should -Be 1
			$record.TotalSeconds | Should -Be 11.5
			$record.Phases['Desktops'] | Should -Be 0.4
			$record.Phases['FancyZones'] | Should -Be 0.7
			$record.Phases['Wait'] | Should -Be 8
		}
	}
	Context "templated workspaces" {
		BeforeEach {
			Mock Write-LogError { }
			Mock Write-LogWarning { }

			# What Expand-WorkspaceTemplates leaves behind at load: the expanded list under
			# WorkspaceActions and the raw definition under WorkspaceTemplateEntries.
			$global:Configuration.WorkspaceTemplates = @{
				Repo     = @{
					Variables = @{ Alpha = '{Workspace}Default' }
					Actions   = @(
						@{ Action = 'Test-ActionOne'; Parameters = @{} }
						@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = '{Alpha}' } }
						@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('General') } }
					)
				}
				Required = @{
					Variables = @{ Token = $null }
					Actions   = @(@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = '{Token}' } })
				}
			}
			Set-TestWorkspace 'MyRepo' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{} }
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 'MyRepoDefault' } }
				@{ Action = 'Open-Browser'; Parameters = @{ Groups = @('General') } }
			)
			$global:Configuration.WorkspaceTemplateEntries = [ordered]@{ MyRepo = @{ Template = 'Repo' } }
		}

		It "runs the template defaults when the command line sets no variable" {
			Open-Workspace -Workspace 'MyRepo'

			@($script:invokedActions.Name) | Should -Be @('Test-ActionOne', 'Test-ActionTwo')
			$script:invokedActions[1].Beta | Should -Be 'MyRepoDefault'
			$script:browserCalls.Count | Should -Be 1
		}

		It "re-expands the entry with a command-line variable, consumes it and forwards the other extra arguments" {
			Open-Workspace -Workspace 'MyRepo' -Alpha 'OtherGroup' -Instances 2

			$script:invokedActions[1].Name | Should -Be 'Test-ActionTwo'
			$script:invokedActions[1].Beta | Should -Be 'OtherGroup'
			# -Alpha set the template variable, so it is not also handed to Test-ActionOne's -Alpha.
			$script:invokedActions[0].Name | Should -Be 'Test-ActionOne'
			$script:invokedActions[0].Alpha | Should -BeNullOrEmpty
			# -Instances is no template variable and still reaches the action declaring it.
			$script:browserCalls.Count | Should -Be 1
			$script:browserCalls[0].Instances | Should -Be 2
		}

		It "runs nothing and records nothing when the template entry has errors" {
			$global:Configuration.WorkspaceTemplateEntries = [ordered]@{ MyRepo = @{ Template = 'Missing' } }

			Open-Workspace -Workspace 'MyRepo'

			$script:invokedActions.Count | Should -Be 0
			$script:browserCalls.Count | Should -Be 0
			$script:workspaceStateCalls.Count | Should -Be 0
			Should -Invoke Write-LogError -Times 1
		}

		It "opens an entry whose variable has no default only once the command line sets it" {
			Set-TestWorkspace 'Needy' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 'stale' } })
			$global:Configuration.WorkspaceTemplateEntries = [ordered]@{ Needy = @{ Template = 'Required' } }

			Open-Workspace -Workspace 'Needy'

			$script:invokedActions.Count | Should -Be 0
			$script:workspaceStateCalls.Count | Should -Be 0

			Open-Workspace -Workspace 'Needy' -Token 'Value'

			@($script:invokedActions.Name) | Should -Be @('Test-ActionTwo')
			$script:invokedActions[0].Beta | Should -Be 'Value'
		}

		It "runs a plain workspace as configured when WorkspaceTemplateEntries does not name it" {
			Set-TestWorkspace 'Plain' @(@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 3 } })

			Open-Workspace -Workspace 'Plain' -Alpha 9

			$script:invokedActions.Count | Should -Be 1
			$script:invokedActions[0].Alpha | Should -Be 3
		}
	}

	Context "projects resolved up front" {
		BeforeEach {
			Mock Write-LogError { }
			Mock Write-LogWarning { }

			$global:Configuration.ProjectActions = @(
				@{ ProjectA = @(@{ Action = 'Open-Rider' }) }
				@{ ProjectB = @(@{ Action = 'Open-Rider' }) }
			)

			$script:projectMenuCalls = @()
			$script:projectMenuAnswer = @('ProjectB')
			Mock Resolve-Selection {
				param(
					$InputObject,
					$OptionList,
					$MenuTitle,
					$PromptMessage,
					[switch]$AllowEmptyPromptResponse,
					[switch]$AllowMultipleSelections
				)
				$script:resolveSelectionCalls += [PSCustomObject]@{ InputObject = $InputObject; PromptMessage = $PromptMessage; OptionList = $OptionList }
				if ($MenuTitle -eq '[Available projects]') {
					$script:projectMenuCalls += [PSCustomObject]@{
						OptionList       = @($OptionList)
						ActionsRunBefore = @($script:invokedActions).Count
						PreparedBefore   = @($script:prepareLayoutCalls).Count
					}
					return $script:projectMenuAnswer
				}
				$InputObject
			}

			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = '{SelectedProjects}' } },
				@{ Action = 'Open-Project' },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)
		}

		It "shows the project menu once, before the layout preparation and before any action runs" {
			Open-Workspace -Workspace 'TestWorkspace'

			$script:projectMenuCalls.Count | Should -Be 1
			$script:projectMenuCalls[0].ActionsRunBefore | Should -Be 0
			$script:projectMenuCalls[0].PreparedBefore | Should -Be 0
			$script:projectMenuCalls[0].OptionList | Should -Be @('ProjectA', 'ProjectB')
		}

		It "hands the menu choice to Open-Project, the layout preparation, the layout action and {SelectedProjects}" {
			Open-Workspace -Workspace 'TestWorkspace'

			Should -Invoke Open-Project -Times 1 -Exactly -ParameterFilter { @($Project) -contains 'ProjectB' }
			# Test-ActionOne runs BEFORE Open-Project, so {SelectedProjects} can only come from the menu.
			@($script:invokedActions[0].Alpha) | Should -Be @('ProjectB')
			$script:prepareLayoutCalls.Count | Should -Be 1
			$script:prepareLayoutCalls[0].Project | Should -Be @('ProjectB')
			$script:setLayoutCalls.Count | Should -Be 1
			$script:setLayoutCalls[0].Project | Should -Be @('ProjectB')
		}

		It "skips Open-Project instead of asking again when nothing is picked" {
			$script:projectMenuAnswer = @()

			Open-Workspace -Workspace 'TestWorkspace'

			$script:projectMenuCalls.Count | Should -Be 1
			Should -Invoke Open-Project -Times 0
			$script:invokedActions[0].Alpha | Should -BeNullOrEmpty
			$script:setLayoutCalls.Count | Should -Be 1
			$script:setLayoutCalls[0].ProjectBound | Should -BeFalse
		}

		It "skips the menu for an explicit -Project and uses it everywhere" {
			Open-Workspace -Workspace 'TestWorkspace' -Project 'ProjectA'

			$script:projectMenuCalls.Count | Should -Be 0
			Should -Invoke Open-Project -Times 1 -Exactly -ParameterFilter { @($Project) -contains 'ProjectA' }
			$script:prepareLayoutCalls[0].Project | Should -Be @('ProjectA')
			$script:setLayoutCalls[0].Project | Should -Be @('ProjectA')
		}

		It "takes a fixed Open-Project project as the workspace project, without the menu" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Test-ActionOne'; Parameters = @{ Alpha = 1 }; Project = 'ProjectA' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 2 }; Project = 'ProjectB' },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:projectMenuCalls.Count | Should -Be 0
			# The Project scopes were resolved for ProjectA.
			@($script:invokedActions.Name) | Should -Be @('Test-ActionOne')
			$script:prepareLayoutCalls[0].Project | Should -Be @('ProjectA')
			$script:setLayoutCalls[0].Project | Should -Be @('ProjectA')
		}

		It "selects the ProjectParameters row of the menu choice" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project' },
				@{ Action = 'Test-ActionTwo'; Parameters = @{ Beta = 'all' }; ProjectParameters = @{ ProjectB = @{ Beta = 'b' } } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:invokedActions[0].Beta | Should -Be 'b'
		}

		It "lets a configured layout Project win over the workspace project" {
			Set-TestWorkspace 'TestWorkspace' @(
				@{ Action = 'Open-Project'; Parameters = @{ Project = 'ProjectA' } },
				@{ Action = 'Set-WorkspaceWindowLayout'; Parameters = @{ WorkspaceName = 'TestWorkspace'; Project = 'ProjectB' } }
			)

			Open-Workspace -Workspace 'TestWorkspace'

			$script:prepareLayoutCalls[0].Project | Should -Be @('ProjectB')
			$script:setLayoutCalls[0].Project | Should -Be @('ProjectB')
		}
	}
}
