function Open-Workspace {
	<#
	.SYNOPSIS
		Opens a predefined workspace with configured applications, browser tabs, and window layouts.

	.DESCRIPTION
		Opens a workspace by executing a sequence of configured actions such as opening projects,
		browsers, applications, and applying window layouts across virtual desktops.

		Without -Workspace a menu lists the workspaces, inside their groups when WorkspaceActions has
		any (Expand-MenuGroups). A group stands for every workspace in it, ticked in the menu or named
		on the command line; a workspace is always named by its own name.

		Several workspaces open one after another, in the order given and each only once. Every one
		gets a shell of its own: this one opens the first, and as soon as that is recorded it starts
		the next ones with -Alongside in a new terminal window (Start-AlongsideWorkspace), which
		opens the second and so on. So the later ones stand on desktops to the right, and
		Close-Workspace closes each of them alone. A workspace with nothing to open leaves its place
		to the next one. When the layout of the first one fails, the rerun covers it and the ones
		after it; a later one is retried in place, like every -Alongside open, and the next one
		opens either way. A later workspace that is still open alongside from before stays as it is.

		A workspace is either a plain action list or a TEMPLATED entry
		(@{ Template = "<name>"; Variables = @{ ... }; Overrides = @{ ... }; Add = @( ... ) }) that
		stamps out a WorkspaceTemplates entry under its own name - see Resolve-WorkspaceTemplate.
		Templated entries are expanded at load (Expand-WorkspaceTemplates) and again here from their
		raw definition, so a command-line argument named like one of the template's variables
		(Open-Workspace MyProject -Repository OtherGroup) sets that variable for this open only and is
		not forwarded to the actions; every other extra argument is forwarded as before. A templated
		entry with errors logs them and opens nothing. {Workspace} resolves to the workspace's own
		name in every workspace, plain ones included.

		The project(s) of an open are known BEFORE anything launches: an explicit -Project, else -
		when the workspace has an Open-Project action without a fixed project - the project menu
		Open-Project would show (shown up front, and the choice is handed to that action), else the
		fixed Open-Project projects. They select the actions' Project scopes and ProjectParameters
		rows (Resolve-WorkspaceActions), are handed to Set-WorkspaceWindowLayout as -Project (the
		layout file's ProjectOverrides, also during the early preparation), and feed the
		{SelectedProjects} token.

		Actions can receive the workspace's project context via the {SelectedProjects} token: a
		configured parameter whose FULL value is the literal string "{SelectedProjects}" resolves
		at runtime to the explicit -Project argument, else to the projects returned by this
		workspace's Open-Project action, else to the projects resolved up front. When none exists
		the parameter is dropped, so the consuming action (e.g. Open-ProjectSwagger) can no-op or
		apply its own default.

		Every action that declares a CurrentWorkspace parameter receives the name of the workspace
		being opened (Get-FilteredParams drops it from the rest; a configured Parameters value of
		that name wins). Open-Obsidian uses it to load the same-named Obsidian workspace.

		An action may be scoped to machines. Machine = "PC/Work" runs it only on those detected
		machine types; LayoutMachine = "Laptop/Work" runs it only when Get-LayoutMachineType resolves
		one of those layout sets - the set Set-WorkspaceWindowLayout reads the layout file from, so a
		count-shaped action (Open-Browser -Instances 2) can follow the layout even while a machine is
		redirected to another set through LayoutMachineTypeOverrides. Absent or blank keys mean every
		machine. An action that runs everywhere but differs per machine keeps one entry and carries the
		differences in MachineParameters / LayoutMachineParameters tables (@{ "<scope>" = @{ ... } }),
		merged over its Parameters for the machines the row covers - a $null removes the parameter.
		The list is resolved by Resolve-WorkspaceActions before anything runs; a workspace whose every
		action is scoped to another machine is reported and skipped, nothing is recorded.

		A plain (non-Alongside) open resets only what it owns. Workspaces that are tracked as
		opened -Alongside and still have at least one live window are PRESERVED
		(Get-WorkspaceOpenProtection): their windows are never moved or counted by any action,
		their virtual desktops are never removed, and their tracker entries and CurrentLayout
		sections survive the plain open's writes. Rerunning "Open-Workspace A" with workspace B
		open alongside therefore resets A without destroying B.

	.PARAMETER Workspace
		The name of the workspace(s) to open, or of a group of them. Can be specified by name or
		selected from a menu.
		Omit it for the interactive menu; pressing [Enter] there with no input opens the workspace
		named by $Configuration.DefaultWorkspace. When no usable default is configured the prompt
		offers to cancel instead, and [Enter] exits without opening anything.

	.PARAMETER Project
		Optional project name(s) to pass to Open-Project action within the workspace. Skips the
		up-front project menu, and selects the Project scopes, ProjectParameters rows and layout
		ProjectOverrides for these projects (several apply in the order given, the later wins).

	.PARAMETER Alongside
		Opens the workspace on new virtual desktop(s) alongside existing ones.
		This allows running multiple workspaces simultaneously without interfering with each other.
		New workspace desktops are added to the right of existing ones.
		For example, if you have WinuX workspace open and want to work on Server simultaneously,
		use: Open-Workspace Server -Alongside

		The whole open flow always runs in a completely new shell window: the invocation is
		relaunched in a fresh Windows Terminal window and the calling shell gets its prompt
		back immediately. Inside that new window, terminal-opening actions are forced to
		-InSameShell so the workspace's terminal tabs join the new window instead of
		spawning further windows.

		The mode is forwarded as -Alongside to every action that declares the parameter
		(Get-FilteredParams drops it from the ones that do not), because alongside changes what
		an action may work with, not only where its windows land: the layout pass positions
		solely the windows this open created, so a count-based opener such as
		Open-Browser -Instances must open that many NEW windows instead of counting
		already-open ones toward the target - otherwise the layout is starved by exactly the
		number of windows that happened to be open, and worsens on every rerun.

	.PARAMETER ExtraArgs
		Every remaining argument (ValueFromRemainingArguments). Parsed as -Name Value / -Switch
		pairs and forwarded to each action that declares the parameter (a configured Parameters
		value of the same name wins). Two kinds of name are handled by the open itself:
		-VSCodeWorkspace <name> (or a bare -VSCodeWorkspace for a selection menu) overrides
		$Configuration.DefaultVSCodeWorkspaces for this open and reaches the Open-Project action,
		which reroutes its Open-VSCode action to Open-VSCodeWorkspace; a name matching a variable
		of a templated workspace sets that variable for this open only and is not forwarded to
		the actions.

	.EXAMPLE
		Open-Workspace WinuX
		# Opens WinuX workspace on the first virtual desktop(s)

	.EXAMPLE
		Open-Workspace MyProject -Repository OtherGroup
		# Templated workspace: the template variable Repository is OtherGroup for this open only

	.EXAMPLE
		Open-Workspace Client MyProject
		# Opens Client for MyProject without the project menu; Project-scoped actions and the
		# layout's MyProject override apply

	.EXAMPLE
		Open-Workspace Server -Alongside
		# Relaunches in a new shell window and opens Server workspace on virtual desktops
		# to the right of existing ones; Server's terminal tabs open in that new window

	.EXAMPLE
		Open-Workspace MyProject, Server
		# Opens MyProject, then Server on virtual desktops to the right of it, in its own terminal window

	.EXAMPLE
		Open-Workspace Work
		# Work is a group in WorkspaceActions: opens every workspace in it, in configuration order

	#>
	[CmdletBinding()]
	param (
		[Parameter(Position = 0)]
		[string[]]$Workspace,

		[Parameter(Position = 1)]
		[string[]]$Project,

		[Parameter()]
		[switch]$Alongside,

		[Parameter(ValueFromRemainingArguments = $true)]
		[object[]]$ExtraArgs
	)

	# -Alongside relaunches this whole invocation inside a brand-new shell window (see
	# the relaunch block below). The relaunched instance is marked with this env var;
	# the marker is consumed immediately so only THIS invocation treats itself as the
	# relaunched one - a later -Alongside run typed into that same shell window
	# relaunches into its own new window again.
	$alongsideShellEnvVar = 'OPEN_WORKSPACE_ALONGSIDE_SHELL'
	$isAlongsideShell = -not [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($alongsideShellEnvVar, 'Process'))
	if ($isAlongsideShell) {
		[Environment]::SetEnvironmentVariable($alongsideShellEnvVar, $null, 'Process')
	}

	# Base of the elapsed summary: the start of THIS invocation, unless this is the relaunched
	# alongside shell, whose bootstrap command handed the original start over in
	# OPEN_WORKSPACE_START_UTC so the reported duration includes the relaunch. That hand-over is
	# the ONLY place the variable is read, and it is consumed right here in every case. It used
	# to be set in this process for the whole open, so every application and terminal tab the
	# open spawned inherited it (Windows Terminal hands the wt.exe caller's environment to
	# command-line-created panes), and a later Open-Workspace typed into such a tab reported the
	# time since the earlier open - 597 s and 704 s in the session logs.
	$workspaceTimerEnvVar = 'OPEN_WORKSPACE_START_UTC'
	$currentInvocationStartUtc = [DateTimeOffset]::UtcNow
	$carryOverElapsed = [TimeSpan]::Zero
	$handedOverStartUtcRaw = [Environment]::GetEnvironmentVariable($workspaceTimerEnvVar, 'Process')
	if (-not [string]::IsNullOrWhiteSpace($handedOverStartUtcRaw)) {
		[Environment]::SetEnvironmentVariable($workspaceTimerEnvVar, $null, 'Process')
	}

	if ($isAlongsideShell -and -not [string]::IsNullOrWhiteSpace($handedOverStartUtcRaw)) {
		try {
			$handedOverStartUtc = [DateTimeOffset]::ParseExact(
				$handedOverStartUtcRaw,
				'o',
				[System.Globalization.CultureInfo]::InvariantCulture,
				[System.Globalization.DateTimeStyles]::RoundtripKind
			)

			if ($currentInvocationStartUtc -ge $handedOverStartUtc) {
				$carryOverElapsed = $currentInvocationStartUtc - $handedOverStartUtc
			}
		}
		catch {
			$carryOverElapsed = [TimeSpan]::Zero
		}
	}

	# What the next shell is handed as the start, so that its duration includes this one's
	$startUtc = $currentInvocationStartUtc - $carryOverElapsed

	$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
	$summaryPrinted = $false
	try {
		# -Alongside always runs in a completely new shell: replay this exact invocation in a
		# fresh Windows Terminal window and hand the calling shell its prompt back. Inside the new
		# shell, terminal-opening actions are forced to -InSameShell (see the action loop) so
		# their tabs join the new window, and a configured Terminate-WindowsTerminalTabs
		# -OnlyCurrent closes the redundant bootstrap tab as its final step.
		if ($Alongside -and -not $isAlongsideShell) {
			$workspaceLabel = if ($Workspace) { " $($Workspace -join ', ')" } else { "" }
			Write-LogTitle "Relaunching [Open-Workspace$workspaceLabel -Alongside] in a new shell window"
			$null = Start-AlongsideWorkspace -Workspace $Workspace -Project $Project -ExtraArgs $ExtraArgs -StartUtc $startUtc
			return
		}

		# Every process this flow spawns (apps, terminals, and PowerToys if Start-FancyZones
		# has to launch it) inherits this shell's token. From an elevated shell that means
		# elevated app windows - which a non-elevated FancyZones cannot snap - and/or an
		# elevated PowerToys that outlives this session. Warn once; the flow itself proceeds
		# unchanged.
		if (Test-AdminPrivileges -CheckOnly) {
			Write-LogWarning "Running from an elevated shell - spawned windows (and PowerToys, if started by this flow) will be elevated. FancyZones cannot snap elevated windows unless PowerToys itself runs elevated. Prefer running workspaces from a non-admin shell."
		}

		# The relaunched shell's own hosting window IS the new workspace's terminal
		# window (project tabs join it via InSameShell), but it was spawned by the
		# parent invocation moments before this run - so the per-workspace "existing
		# windows" capture below would classify it as pre-existing, and the alongside
		# layout (which skips existing windows to protect other workspaces) would
		# never place it on the workspace desktops. Identify it up front by flashing
		# a unique marker into this shell's window title and finding which Windows
		# Terminal window reflects it, so each capture can exclude it.
		$ownTerminalWindowHandle = $null
		if ($Alongside -and $isAlongsideShell) {
			$originalHostTitle = $null
			try {
				$originalHostTitle = $Host.UI.RawUI.WindowTitle
				$titleProbe = "AlongsideShell_" + [guid]::NewGuid().ToString()
				$Host.UI.RawUI.WindowTitle = $titleProbe
				Start-Sleep -Milliseconds 50

				$ownTerminalWindow = Get-WindowsTerminalWindow |
					Where-Object { $_.Title -like "*$titleProbe*" } |
					Select-Object -First 1

				if ($ownTerminalWindow) {
					$ownTerminalWindowHandle = $ownTerminalWindow.Handle
					Write-LogDebug " [Open-Workspace] Alongside shell hosting window => [$ownTerminalWindowHandle]" -Style Success
				}
				else {
					Write-LogDebug " [Open-Workspace] Could not identify the alongside shell's own window (title probe not reflected) - the new terminal window will not be laid out" -Style Warning
				}
			}
			catch {
				Write-LogDebug " [Open-Workspace] Window title probe failed => $($_.Exception.Message)" -Style Warning
			}
			finally {
				if ($null -ne $originalHostTitle) {
					try { $Host.UI.RawUI.WindowTitle = $originalHostTitle } catch {}
				}
			}
		}

		# [Enter] at the workspace menu opens $Configuration.DefaultWorkspace - the same shape
		# Send-WakeOnLan uses for DefaultWakeOnLanMachine (config key + prompt naming the actual
		# default + post-selection fallback). The default is only honoured, and only advertised
		# in the prompt, when it actually has a WorkspaceActions entry: offering a workspace whose
		# open could merely log "No actions configured" would be the same broken promise this
		# replaces. With no usable default the prompt says "cancel" and [Enter] does exactly that.
		$configuredWorkspaces = @(Get-ConfigSetting -Path 'WorkspaceActions' -Default @())
		$defaultVSCodeWorkspaces = Get-ConfigSetting -Path 'DefaultVSCodeWorkspaces' -Default @{}
		$projectTerminals = @(Get-ConfigSetting -Path 'ProjectTerminals' -Default @())
		$defaultWorkspace = Get-ConfigSetting -Path 'DefaultWorkspace'
		if ($defaultWorkspace -is [array]) { $defaultWorkspace = @($defaultWorkspace)[0] }
		$defaultWorkspace = if ([string]::IsNullOrWhiteSpace($defaultWorkspace)) { $null } else { ([string]$defaultWorkspace).Trim() }

		if ($defaultWorkspace -and -not (Get-OrderedEntry $configuredWorkspaces $defaultWorkspace)) {
			Write-LogDebug " [Open-Workspace] Configured DefaultWorkspace [$defaultWorkspace] has no WorkspaceActions entry - [Enter] will cancel instead" -Style Warning
			$defaultWorkspace = $null
		}

		# A -Workspace argument that resolves to nothing is a bad argument, not a request for the
		# default, so only the genuinely interactive [Enter] falls back below. This mirrors exactly
		# when Resolve-Selection takes its InputObject path instead of showing the menu.
		$hasWorkspaceArgument = @($Workspace | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0

		$workspacePrompt = if ($defaultWorkspace) {
			"Enter workspace(s) or press [Enter] to open default workspace => $defaultWorkspace"
		}
		else {
			"Enter workspace(s), or press [Enter] to cancel"
		}

		$resolveParams = @{
			InputObject              = $Workspace
			OptionList               = @(Get-OrderedNames $configuredWorkspaces)
			MenuTitle                = "[Available workspaces]"
			PromptMessage            = $workspacePrompt
			AllowEmptyPromptResponse = $true
			AllowMultipleSelections  = $true
		}

		# Workspaces written inside groups are shown inside them. Everything else here sees the flat list.
		$workspaceGroups = @(Get-ConfigSetting -Path 'MenuGroups.WorkspaceActions' -Default @())
		if ($workspaceGroups.Count -gt 0) { $resolveParams.OptionGroups = $workspaceGroups }

		# Parse ExtraArgs into a hashtable for forwarding to actions
		# Supports: -ParamName Value, -SwitchParam, -ParamName "Value With Spaces"
		$extraParams = @{}
		if ($ExtraArgs) {
			for ($i = 0; $i -lt $ExtraArgs.Count; $i++) {
				$arg = $ExtraArgs[$i]
				if ($arg -is [string] -and $arg.StartsWith('-')) {
					$paramName = $arg.TrimStart('-')
					# Check if next arg is a value or another parameter/end of array
					if (($i + 1) -lt $ExtraArgs.Count -and -not ($ExtraArgs[$i + 1] -is [string] -and $ExtraArgs[$i + 1].StartsWith('-'))) {
						$extraParams[$paramName] = $ExtraArgs[$i + 1]
						$i++  # Skip the value in next iteration
					}
					else {
						# It's a switch parameter
						$extraParams[$paramName] = $true
					}
				}
			}
		}

		$workspaces = Resolve-Selection @resolveParams

		# Resolve-Selection re-prompts on invalid menu input, so on the interactive path an empty
		# result means one thing only: the user pressed [Enter] on the prompt above.
		if (-not $workspaces -and -not $hasWorkspaceArgument -and $defaultWorkspace) {
			Write-LogDebug " [Open-Workspace] Empty selection - opening default workspace => [$defaultWorkspace]" -Style Success
			$workspaces = @($defaultWorkspace)
		}

		if (-not $workspaces) {
			Write-LogWarning "No valid workspaces selected! Exiting..."
			return
		}

		# The terminal window this command was typed in. A plain open puts the workspace's tabs next to
		# this shell, and the diff below never records a window that was already there, so the tracker
		# has to name it for Close-Workspace to take the window down. Resolved before any action runs,
		# while this tab is still the active one, and left at 0 when it would be a guess. An alongside
		# open needs none of this: it creates its window, which the diff records whole.
		$shellWindowHandle = [int64]0
		$shellTabTitle = $null
		# What the tracker holds before this open replaces it.
		$previousEntries = @()
		if (-not $Alongside) {
			$previousState = Get-WorkspaceState
			if ($previousState) { $previousEntries = @($previousState.Entries) }

			$hostingTerminal = Resolve-HostingTerminalTab
			if ($hostingTerminal -and $hostingTerminal.Exact) {
				$shellWindowHandle = [int64]$hostingTerminal.Handle
				$shellTabTitle = [string]$hostingTerminal.TabTitle
			}
		}

		# This shell opens one workspace, the first of the list that has something to open, and
		# leaves the ones after it to the next shell. The loop only gets past a workspace that opened
		# nothing.
		$workspaces = @($workspaces | Select-Object -Unique)
		$followingWorkspaces = @()
		$isHandedOver = $false

		for ($workspaceIndex = 0; $workspaceIndex -lt $workspaces.Count; $workspaceIndex++) {
			$workspaceName = $workspaces[$workspaceIndex]

			# Benchmark clocks for this workspace: one for the whole open, one per action. The
			# layout action's own phase breakdown is read back from Get-WorkspaceLayoutTimings
			# when the row is written - see $recordWorkspaceBenchmark below.
			$workspaceClock = [System.Diagnostics.Stopwatch]::StartNew()
			$workspaceStartedAt = [DateTimeOffset]::Now
			$actionTimings = [System.Collections.Generic.List[object]]::new()

			# Calculate desktop offset if -Alongside flag is used
			$desktopOffset = 0
			if ($Alongside) {
				# Desktops are 0-based, so the count is the first index that does not exist yet.
				$desktopOffset = try { Get-VirtualDesktopCount } catch { $null }
				if ($null -eq $desktopOffset) {
					# Desktop enumeration failed - proceeding with offset 0 would open this
					# workspace ON TOP of the existing one, the exact thing -Alongside prevents.
					Write-LogError "Cannot determine the next available desktop for [$workspaceName] (virtual desktop enumeration failed) - skipping alongside open."
					continue
				}
				Write-LogTitle "Opening $workspaceName Workspace alongside current"
			}
			else {
				Write-LogTitle "Opening $workspaceName Workspace"
			}

			$workspaceActions = Get-OrderedEntry $configuredWorkspaces $workspaceName

			# A templated workspace (WorkspaceActions entry @{ Template = ... }) was expanded at load
			# (Expand-WorkspaceTemplates); it is expanded again here from its raw definition so a
			# command-line template variable (-Repository OtherGroup) applies to THIS open, and so a
			# broken entry repeats its error and opens nothing. Consumed variables are not
			# forwarded to the actions.
			$consumedTemplateVariables = @()
			$templateEntries = Get-ConfigSetting -Path 'WorkspaceTemplateEntries'
			$templateEntry = if ($templateEntries -is [System.Collections.IDictionary]) { Get-OrderedEntry $templateEntries $workspaceName } else { $null }
			if ($null -ne $templateEntry) {
				$templateResolution = Resolve-WorkspaceTemplate -Name $workspaceName -Definition $templateEntry -Templates (Get-ConfigSetting -Path 'WorkspaceTemplates') -Variables $extraParams
				if (@($templateResolution.Errors).Count -gt 0) {
					foreach ($templateError in $templateResolution.Errors) {
						Write-LogError $templateError -NoLeadingNewline
					}
					Write-LogWarning "Workspace [$workspaceName] not opened - its template entry has $(@($templateResolution.Errors).Count) error(s)"
					continue
				}
				$workspaceActions = $templateResolution.Actions
				$consumedTemplateVariables = @($templateResolution.AppliedVariables)
				foreach ($variableName in $consumedTemplateVariables) {
					$sharedWith = @($workspaceActions | Where-Object {
							$command = Get-Command ([string]$_.Action) -ErrorAction SilentlyContinue
							$command -and $command.Parameters -and $command.Parameters.ContainsKey($variableName)
						} | ForEach-Object { [string]$_.Action } | Select-Object -Unique)
					$sharedNote = if ($sharedWith.Count -gt 0) { " (not forwarded to the same-named parameter of [$($sharedWith -join ', ')])" } else { '' }
					Write-LogDebug " [Open-Workspace] -$variableName sets template variable [$variableName] => [$($extraParams[$variableName])]$sharedNote" -Style Success
				}
			}

			if (-not $workspaceActions) {
				Write-LogWarning "No actions configured for workspace [$workspaceName]"
				continue
			}

			# The project(s) this open is for, known BEFORE anything launches so every
			# project-dependent step sees them from the start: the Project scopes and
			# ProjectParameters rows (Resolve-WorkspaceActions), {SelectedProjects}, and the layout's
			# ProjectOverrides (Set-WorkspaceWindowLayout, including the early preparation). An
			# explicit -Project wins; a workspace whose Open-Project action has no fixed project
			# shows Open-Project's project menu here, up front, and hands the choice to that action;
			# otherwise the fixed Open-Project projects are the workspace's projects.
			$workspaceProjects = @()
			$projectMenuShown = $false
			# Machine-scoped Open-Project actions that do not run on this machine type do not count
			# (checked here on the raw scope string; Resolve-WorkspaceActions reports bad tokens).
			$openProjectActions = @($workspaceActions | Where-Object {
					if ($_.Action -ne 'Open-Project') { return $false }
					$machineScope = if ($_ -is [System.Collections.IDictionary] -and $_.Contains('Machine')) { [string](@($_['Machine']) -join '/') } else { '' }
					if ([string]::IsNullOrWhiteSpace($machineScope)) { return $true }
					$scopeTokens = @(($machineScope -split '/') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
					return ($scopeTokens -contains 'All') -or ($scopeTokens -contains [string]$global:MachineType)
				})
			$openProjectNeedsProject = @($openProjectActions | Where-Object {
					-not ($_.Parameters -is [System.Collections.IDictionary] -and $_.Parameters.Contains('Project') -and -not [string]::IsNullOrWhiteSpace([string](@($_.Parameters['Project']) -join '')))
				}).Count -gt 0
			if ($Project) {
				$workspaceProjects = @($Project | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
			}
			elseif ($openProjectNeedsProject) {
				$projectMenuShown = $true
				$projectMenuParams = @{
					InputObject              = $null
					OptionList               = @(Get-OrderedNames (Get-ConfigSetting -Path 'ProjectActions' -Default @()))
					OptionGroups             = @(Get-ConfigSetting -Path 'MenuGroups.ProjectActions' -Default @())
					MenuTitle                = "[Available projects]"
					PromptMessage            = "Enter project(s) or press Enter to skip"
					AllowMultipleSelections  = $true
					AllowEmptyPromptResponse = $true
				}
				$workspaceProjects = @(Resolve-Selection @projectMenuParams | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
				if ($workspaceProjects.Count -eq 0) {
					Write-LogWarning "No project selected!"
				}
				else {
					Write-LogDebug " [Open-Workspace] Project(s) selected up front => [$($workspaceProjects -join ', ')]" -Style Success
				}
			}
			else {
				$workspaceProjects = @($openProjectActions | ForEach-Object {
						if ($_.Parameters -is [System.Collections.IDictionary] -and $_.Parameters.Contains('Project')) { @($_.Parameters['Project']) }
					} | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) -and $_ -notmatch '^\{.*\}$' } | Select-Object -Unique)
			}

			# Only the actions scoped to this machine (Machine), to the layout set the layout
			# action will read from (LayoutMachine) and to the selected projects (Project) run -
			# see Resolve-WorkspaceActions. Resolved once, up front, so the early layout
			# preparation, the project-tab names and the action loop below all see the same list.
			# A workspace whose every action is scoped elsewhere is skipped like an unconfigured
			# one: recording an open that produced nothing would hand Close-Workspace a tracker
			# entry with nothing of its own in it (and, for the first workspace of a plain run, let
			# it adopt windows that belong to nobody).
			$workspaceActions = @(Resolve-WorkspaceActions -Actions $workspaceActions -Workspace $workspaceName -Project $workspaceProjects -Configuration $Configuration)
			if ($workspaceActions.Count -eq 0) {
				continue
			}

			# From here on this workspace is the one this shell opens.
			$followingWorkspaces = @($workspaces | Select-Object -Skip ($workspaceIndex + 1))

			# What this plain open must leave alone: alongside workspaces that are still standing.
			# Resolved ONCE, before any action can spawn a process - a window created mid-run must
			# never be mistaken for a protected one. The handle set is threaded to every action
			# below and the entries seed the tracker write, so a plain rerun of workspace A no
			# longer removes B's desktops, steals B's windows, or wipes B's records. Alongside
			# opens already add without destroying and need no protection of their own.
			$openProtection = if (-not $Alongside) { Get-WorkspaceOpenProtection -Opening $workspaceName } else { $null }
			if ($openProtection) {
				$protectedNames = @($openProtection.Entries | ForEach-Object { [string]$_.Workspace } | Select-Object -Unique)
				Write-LogDebug " [Open-Workspace] Preserving live alongside workspace(s) => [$($protectedNames -join ', ')] ($($openProtection.WindowHandles.Count) protected window(s))" -Style Success

				# Opening one of them again would put a second copy next to the one that stands there
				$standingWorkspaces = @($followingWorkspaces | Where-Object { $protectedNames -contains $_ })
				if ($standingWorkspaces.Count -gt 0) {
					Write-LogWarning "Still open alongside and left as it is => [$($standingWorkspaces -join ', ')]"
					$followingWorkspaces = @($followingWorkspaces | Where-Object { $protectedNames -notcontains $_ })
				}
			}

			# Record this exact invocation (with RESOLVED workspace names - the user may have picked
			# them from the interactive menu) so a failure-path respawn reruns precisely this command
			# instead of scraping the shared PSReadLine history, where any other session may have
			# written a newer line meanwhile. It names this workspace and the ones that follow, which
			# have not been opened yet. Kept as Window-module state (Set-WorkspaceRerunCommand), never
			# in the environment: an environment variable would be inherited by every terminal tab this
			# open spawns, and a standalone Set-WorkspaceWindowLayout escalation typed into such a tab
			# later would respawn the whole inherited workspace open. Cleared in the finally block;
			# consumed by Set-WorkspaceWindowLayout when it escalates to ReRun-LastCommand. Guarded like
			# the other Window-module calls here - the module may be absent.
			if (Get-Command Set-WorkspaceRerunCommand -ErrorAction SilentlyContinue) {
				# With the project picked in the menu recorded as -Project the rerun does not ask again.
				# Not when others follow: it would become their project too.
				$rerunProject = if ($projectMenuShown -and $workspaceProjects.Count -gt 0 -and $followingWorkspaces.Count -eq 0) { $workspaceProjects } else { $Project }
				Set-WorkspaceRerunCommand -Command (Format-WorkspaceInvocation -Workspace (@($workspaceName) + $followingWorkspaces) -Project $rerunProject -Alongside:$Alongside -ExtraArgs $ExtraArgs)
			}

			# Resolve the VS Code workspace override for THIS workspace, if any. Precedence:
			#   1. explicit -VSCodeWorkspace <name> on the command line
			#   2. per-workspace default in $Configuration.DefaultVSCodeWorkspaces
			#   3. bare "-VSCodeWorkspace" flag (no value) => interactive Resolve-Selection menu
			#   4. none => today's behaviour (VS Code opens the project folder; layout matches it)
			# The resolved name is forwarded via $effectiveExtraParams to Open-Project (which
			# reroutes its Open-VSCode action to Open-VSCodeWorkspace); Get-FilteredParams
			# drops it before any other action, including Set-WorkspaceWindowLayout, is called.
			$effectiveExtraParams = @{}
			foreach ($k in $extraParams.Keys) {
				if ($consumedTemplateVariables -contains $k) { continue }
				$effectiveExtraParams[$k] = $extraParams[$k]
			}

			$vscodeWorkspaceRaw = $extraParams['VSCodeWorkspace']
			$resolvedVSCodeWorkspace = $null
			if ($vscodeWorkspaceRaw -is [string] -and -not [string]::IsNullOrWhiteSpace($vscodeWorkspaceRaw)) {
				$resolvedVSCodeWorkspace = $vscodeWorkspaceRaw.Trim()
			}
			elseif ($vscodeWorkspaceRaw) {
				# Bare "-VSCodeWorkspace" with no value => list available workspaces to choose from.
				$availableVSCodeWorkspaces = Get-VSCodeWorkspaceNames
				if ($availableVSCodeWorkspaces.Count -gt 0) {
					$resolvedVSCodeWorkspace = Resolve-Selection -OptionList $availableVSCodeWorkspaces `
						-MenuTitle "[Available VS Code workspaces]" `
						-PromptMessage "Enter VS Code workspace or press [Enter] to skip" `
						-AllowEmptyPromptResponse
				}
				else {
					Write-LogWarning "No VS Code workspaces found to choose from!"
				}
			}
			elseif ($defaultVSCodeWorkspaces[$workspaceName]) {
				$resolvedVSCodeWorkspace = $defaultVSCodeWorkspaces[$workspaceName]
			}

			if ($resolvedVSCodeWorkspace -is [array]) {
				$resolvedVSCodeWorkspace = @($resolvedVSCodeWorkspace)[0]
			}

			if ($resolvedVSCodeWorkspace) {
				$effectiveExtraParams['VSCodeWorkspace'] = $resolvedVSCodeWorkspace
				Write-LogDebug " [Open-Workspace] VS Code workspace override => [$resolvedVSCodeWorkspace]" -Style Success
			}
			else {
				$effectiveExtraParams.Remove('VSCodeWorkspace') | Out-Null
			}

			# Capture existing windows BEFORE opening any applications
			# This allows Set-WorkspaceWindowLayout to properly detect first run
			$existingWindowsBeforeOpen = Get-WindowHandle -ErrorAction SilentlyContinue
			$existingHandlesBeforeOpen = New-Object 'System.Collections.Generic.HashSet[IntPtr]'
			if ($existingWindowsBeforeOpen) {
				foreach ($win in $existingWindowsBeforeOpen) {
					$existingHandlesBeforeOpen.Add($win.Handle) | Out-Null
				}
			}

			# The relaunched shell's own window hosts this workspace's terminal tabs -
			# treat it as NEW so the alongside layout places it on the workspace desktops.
			if ($ownTerminalWindowHandle) {
				$existingHandlesBeforeOpen.Remove($ownTerminalWindowHandle) | Out-Null
			}

			# Teardown tracking. Close-Workspace closes what an open ACTUALLY produced, never what
			# configuration says it would produce, and the before/after delta recorded here is the
			# only evidence of that. Capturing it is what keeps a single-instance application out of
			# the wrong workspace: Obsidian already running because an earlier workspace opened it
			# is in the "before" set, so it never becomes this workspace's to close. Terminal tabs
			# need their own snapshot because they are not top-level windows - opening three project
			# tabs in an existing window changes no window handle at all.
			$existingTerminalTabsBeforeOpen = Get-TerminalTabSnapshot

			# The matching AFTER snapshot, taken further down at the last moment the terminal is still
			# on the visible desktop - right before the layout action parks it on one of this
			# workspace's own desktops. Leaving it to the recorder means reading a terminal that is by
			# then off screen, which costs a desktop round trip the user sees as the view jumping to
			# the terminal and back AFTER this workspace's final Focus-VirtualDesktop landing.
			$terminalTabsAfterOpen = $null

			$workspaceStateRecorded = $false
			$recordWorkspaceState = {
				# A plain open also claims what was already on screen, not only what it created. A
				# plain open resets the desktops, so when it finishes the
				# screen IS this workspace - including any app that was already running and
				# therefore produced no new window to diff (Open-ClaudeDesktop reporting "already
				# running"). Without that, such an app escapes one teardown, is already running at
				# every later open, is never recorded again, and can never be closed.
				# Get-WorkspaceOpenDelta keeps Universal.VisibleWindowExclusions out of that claim,
				# so the terminal window this was typed in is not claimed whole. ShellWindowHandle only
				# names it, for Close-Workspace to close this shell's tab when nothing else is left there.
				#
				# -Alongside must not adopt: it adds to a screen other workspaces are using, and
				# claiming their windows would let closing this one take theirs.

				# Typed in one of the tabs this workspace opened earlier: that tab is recorded as such,
				# so it is not the extra shell tab, and whatever else is in the window is not either.
				$previousEntry = @($previousEntries | Where-Object { [string]$_.Workspace -ieq $workspaceName })
				$typedInOwnTab = @($previousEntry | ForEach-Object { $_.TerminalTabs } | Where-Object {
						$_ -and [int64]$_.WindowHandle -eq $shellWindowHandle -and [string]$_.Title -eq $shellTabTitle
					}).Count -gt 0

				$saveStateParams = @{
					Workspace               = $workspaceName
					ExistingWindowHandles   = $existingHandlesBeforeOpen
					ExistingTerminalTabs    = $existingTerminalTabsBeforeOpen
					PreCapturedTerminalTabs = $terminalTabsAfterOpen
					DesktopOffset           = $desktopOffset
					Alongside               = [bool]$Alongside
					AdoptUnclaimed          = -not $Alongside
					ShellWindowHandle       = if ($typedInOwnTab) { [int64]0 } else { $shellWindowHandle }
					PreviousEntry           = $previousEntry
				}

				# A plain rerun's tracker write must carry the surviving alongside entries forward
				# (or they become unclosable) and must not adopt their windows into this entry.
				# Keys are added conditionally - the parameters are never bound to $null.
				if ($openProtection) {
					$saveStateParams['PreserveEntry'] = $openProtection.Entries
					$saveStateParams['ProtectedWindowHandles'] = $openProtection.WindowHandles
				}

				Save-WorkspaceState @saveStateParams
			}

			# Measured, not eyeballed: one benchmark row per workspace open, from the per-action
			# clock above and the phase clock Set-WorkspaceWindowLayout publishes through
			# Get-WorkspaceLayoutTimings. Opt-in through Configuration.WorkspaceBenchmark - a
			# vanilla install measures nothing and prints exactly what it printed before. The
			# calls are guarded by Get-Command - the Window module may be absent and the tests
			# stub them - and the write is best-effort, so the benchmark can never fail an open.
			# The layout record is attached only when it was produced by THIS workspace: the
			# getter returns the session's most recent run, which a workspace without a layout
			# action would otherwise inherit from an earlier open.
			$recordWorkspaceBenchmark = {
				$benchmarkConfig = Get-ConfigSetting -Path 'WorkspaceBenchmark'
				if (-not ($benchmarkConfig -and $benchmarkConfig.Enabled)) { return }
				if (-not (Get-Command Write-WorkspaceBenchmark -ErrorAction SilentlyContinue)) { return }

				# Display: "Table" (the workspace's recent runs, the default), "Line" (one
				# "Timing [Workspace] =>" line) or "None" (record only).
				$benchmarkDisplay = if ([string]::IsNullOrWhiteSpace([string]$benchmarkConfig.Display)) { 'Table' } else { ([string]$benchmarkConfig.Display).Trim() }
				$benchmarkLast = 10
				if ($null -ne $benchmarkConfig.Last) {
					try { $benchmarkLast = [int]$benchmarkConfig.Last } catch { $benchmarkLast = 10 }
				}

				$layoutTimings = $null
				if (Get-Command Get-WorkspaceLayoutTimings -ErrorAction SilentlyContinue) {
					$candidateTimings = Get-WorkspaceLayoutTimings
					if ($candidateTimings -and $candidateTimings.RecordedAt -and $candidateTimings.RecordedAt -ge $workspaceStartedAt) {
						$layoutTimings = $candidateTimings
					}
				}
				# The early preparation (see $prepareLayoutTimings below) published its own record
				# and the layout action replaced it; fold its phases and seconds into the row so the
				# Desktops and FancyZones columns still show that work wherever it ran.
				if ($layoutTimings -and $prepareLayoutTimings -and -not [object]::ReferenceEquals($prepareLayoutTimings, $layoutTimings)) {
					$mergedPhases = [ordered]@{}
					if ($layoutTimings.Phases) {
						foreach ($phaseName in @($layoutTimings.Phases.Keys)) { $mergedPhases[$phaseName] = [double]$layoutTimings.Phases[$phaseName] }
					}
					if ($prepareLayoutTimings.Phases) {
						foreach ($phaseName in @($prepareLayoutTimings.Phases.Keys)) {
							$mergedPhases[$phaseName] = [math]::Round([double]$mergedPhases[$phaseName] + [double]$prepareLayoutTimings.Phases[$phaseName], 2)
						}
					}
					$layoutTimings = [PSCustomObject]@{
						Workspace     = $layoutTimings.Workspace
						LayoutFile    = $layoutTimings.LayoutFile
						Alongside     = $layoutTimings.Alongside
						DesktopOffset = $layoutTimings.DesktopOffset
						Attempts      = $layoutTimings.Attempts
						Outcome       = $layoutTimings.Outcome
						TotalSeconds  = [math]::Round([double]$layoutTimings.TotalSeconds + [double]$prepareLayoutTimings.TotalSeconds, 2)
						Phases        = $mergedPhases
						RecordedAt    = $layoutTimings.RecordedAt
					}
				}

				try {
					Write-WorkspaceBenchmark -Workspace $workspaceName `
						-TotalSeconds ([math]::Round($workspaceClock.Elapsed.TotalSeconds, 2)) `
						-ActionTimings $actionTimings.ToArray() `
						-LayoutTimings $layoutTimings `
						-Alongside:$Alongside `
						-Source ([string]$benchmarkConfig.Source) `
						-Quiet:($benchmarkDisplay -ne 'Line')

					if ($benchmarkDisplay -eq 'Table' -and (Get-Command Get-WorkspaceBenchmark -ErrorAction SilentlyContinue)) {
						# Rendered here rather than emitted: Format-Table -AutoSize buffers until the
						# pipeline ends, which would print the table AFTER the elapsed summary.
						Get-WorkspaceBenchmark -Workspace $workspaceName -Last $benchmarkLast -Formatted | Out-Host
					}
				}
				catch {
					Write-LogDebug " [Open-Workspace] Benchmark row not written => $($_.Exception.Message)" -Style Warning
				}
			}

			# The layout preamble ahead of the launch actions. Set-WorkspaceWindowLayout's RPC probe,
			# layout file, validation, virtual desktop resize and FancyZones zone layouts depend on
			# no window existing, yet they used to run AFTER every application had been launched and
			# cost 3.4 s under that CPU load against 0.2 s idle (the probe runspace alone 1.7 s).
			# -PrepareOnly runs exactly that part now; the layout action below finds the desktops and
			# zone layouts in place and skips them. Same parameters as the action itself, plus the
			# alongside, protection and pre-capture threading the action loop adds, so the prepared
			# state is the one the action would have produced. Skipped in a window-only retry (whose
			# whole point is to leave the desktops alone; the marker's process copy is read without
			# consuming the mirror) and when WorkspaceLayoutPrepareEarly is $false. Best-effort: a
			# failure here leaves the action to do the work as before.
			$prepareLayoutTimings = $null
			$prepareLayoutEarly = [bool](Get-ConfigSetting -Path 'WorkspaceLayoutPrepareEarly' -Default $true)
			$layoutActionConfig = @($workspaceActions | Where-Object { $_.Action -eq 'Set-WorkspaceWindowLayout' }) | Select-Object -First 1
			$windowOnlyRetryMarker = [Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', 'Process')
			if ($prepareLayoutEarly -and $layoutActionConfig -and [string]::IsNullOrEmpty($windowOnlyRetryMarker) -and (Get-Command Set-WorkspaceWindowLayout -ErrorAction SilentlyContinue)) {
				$prepareParams = @{}
				if ($layoutActionConfig.Parameters) {
					foreach ($key in $layoutActionConfig.Parameters.Keys) { $prepareParams[$key] = $layoutActionConfig.Parameters[$key] }
				}
				foreach ($key in $effectiveExtraParams.Keys) {
					if (-not $prepareParams.ContainsKey($key)) { $prepareParams[$key] = $effectiveExtraParams[$key] }
				}
				if ($Alongside) { $prepareParams['Alongside'] = $true }
				if ($workspaceProjects.Count -gt 0 -and -not $prepareParams.ContainsKey('Project')) { $prepareParams['Project'] = $workspaceProjects }
				if ($openProtection) { $prepareParams['ProtectedWindowHandles'] = $openProtection.WindowHandles }
				$prepareParams['PreCapturedExistingWindows'] = $existingHandlesBeforeOpen
				if ($desktopOffset -gt 0) { $prepareParams['DesktopOffset'] = $desktopOffset }
				$prepareParams['PrepareOnly'] = $true

				$actionClock = [System.Diagnostics.Stopwatch]::StartNew()
				try {
					$filteredPrepareParams = Get-FilteredParams -CommandName 'Set-WorkspaceWindowLayout' -Params $prepareParams
					Set-WorkspaceWindowLayout @filteredPrepareParams
				}
				catch {
					Write-LogWarning "Layout preparation failed - the layout action will do that work after the launch actions: $($_.Exception.Message)"
				}
				$actionTimings.Add([PSCustomObject]@{ Action = 'Set-WorkspaceWindowLayout -PrepareOnly'; Seconds = [math]::Round($actionClock.Elapsed.TotalSeconds, 2) })

				if (Get-Command Get-WorkspaceLayoutTimings -ErrorAction SilentlyContinue) {
					$preparedTimings = Get-WorkspaceLayoutTimings
					if ($preparedTimings -and $preparedTimings.RecordedAt -and $preparedTimings.RecordedAt -ge $workspaceStartedAt) {
						$prepareLayoutTimings = $preparedTimings
					}
				}
			}
			elseif ($prepareLayoutEarly -and $layoutActionConfig -and -not [string]::IsNullOrEmpty($windowOnlyRetryMarker)) {
				Write-LogDebug " [Open-Workspace] Window-only retry - the layout is not prepared ahead of the launch actions" -Style Warning
			}
			elseif (-not $prepareLayoutEarly -and $layoutActionConfig) {
				Write-LogDebug " [Open-Workspace] Layout preparation ahead of the launch actions disabled by configuration (WorkspaceLayoutPrepareEarly)" -Style Warning
			}

			$selectedProjects = @()

			# Pre-compute which project tab names belong to THIS workspace
			# Used to make the OnlyCurrent guard workspace-aware: skip terminate only
			# when the calling tab is from the SAME workspace (idempotent re-run),
			# not when it's from a DIFFERENT workspace's project tab
			$workspaceProjectTabNames = @()
			foreach ($ac in $workspaceActions) {
				if ($ac.Action -eq "Open-Project") {
					$projNames = if ($ac.Parameters -and $ac.Parameters.Project) { @($ac.Parameters.Project) } else { @($workspaceProjects) }
					foreach ($projName in $projNames) {
						$projMapping = $projectTerminals | Where-Object { $_.Name -eq $projName }
						if ($projMapping) {
							$paths = $projMapping.Paths
							foreach ($path in $paths) {
								$workspaceProjectTabNames += "$projName.$path"
							}
						}
					}
				}
			}

			foreach ($actionConfig in $workspaceActions) {
				$action = $actionConfig.Action
				$parameters = $actionConfig.Parameters

				if ($action -eq "Return") {
					return
				}

				$actionParams = @{}

				if ($parameters) {
					foreach ($key in $parameters.Keys) {
						$actionParams[$key] = $parameters[$key]
					}
				}

				# Merge extra parameters (from command line) - action config takes precedence.
				# Uses $effectiveExtraParams (the CLI args with the resolved VSCodeWorkspace name
				# folded in) so the override reaches Open-Project.
				foreach ($key in $effectiveExtraParams.Keys) {
					if (-not $actionParams.ContainsKey($key)) {
						$actionParams[$key] = $effectiveExtraParams[$key]
					}
				}

				# Inside the relaunched alongside shell every terminal-opening action must
				# land its tabs in THIS new window instead of spawning yet another one:
				# force InSameShell on. Get-FilteredParams strips the parameter from
				# actions that do not support it.
				if ($Alongside -and $isAlongsideShell) {
					$actionParams["InSameShell"] = $true
				}

				# Alongside changes WHAT an action may work with, not only where the layout
				# lands: the layout pass positions solely the windows this open created, so a
				# count-based action (Open-Browser -Instances) has to open that many NEW windows
				# rather than count pre-existing ones toward the target - otherwise the layout is
				# starved by exactly the number of windows that were already open. Forward the
				# mode to every action that declares it; Get-FilteredParams drops it from the
				# ones that do not.
				if ($Alongside) {
					$actionParams["Alongside"] = $true
				}

				# Plain-open counterpart of the -Alongside forwarding above: every action that
				# declares ProtectedWindowHandles receives the handles of the alongside
				# workspaces being preserved (Get-FilteredParams drops it from the rest). The
				# layout pass must not move them, count-based openers must not count them, and
				# the desktop resize must not shrink below them.
				if ($openProtection) {
					$actionParams["ProtectedWindowHandles"] = $openProtection.WindowHandles
				}

				# Workspace-context handoff: every action that declares CurrentWorkspace learns which
				# WinuX workspace is being opened (Get-FilteredParams drops it from the rest). This is
				# how Open-Obsidian lands on the same-named Obsidian workspace without any per-entry
				# configuration. A configured Parameters value of the same name wins.
				if (-not $actionParams.ContainsKey("CurrentWorkspace")) {
					$actionParams["CurrentWorkspace"] = $workspaceName
				}

				# Same handoff, for the openers that can hand their slow tail back to the flow: an action
				# declaring -Deferred launches its application, queues the rest through
				# Register-DeferredAction and returns at once; the flow runs every queued tail below,
				# before the layout (Complete-DeferredActions). Open-Obsidian is the one that ships: its
				# CLI cannot answer until Obsidian has finished starting, and every opener after it used
				# to stand in that queue. A configured Parameters value of the same name wins, so an
				# action can opt out.
				if (-not $actionParams.ContainsKey("Deferred")) {
					$actionParams["Deferred"] = $true
				}

				# Generic project-context handoff: a parameter whose FULL value is the literal
				# "{SelectedProjects}" resolves at runtime to (1) the explicit -Project argument,
				# else (2) the projects returned by this workspace's Open-Project action, else (3)
				# the projects resolved up front (the project menu, or the fixed Open-Project
				# projects). With none available the parameter is dropped so the action can no-op
				# or apply its own default.
				$resolvedSelectedProjects = if ($Project) {
					@($Project)
				}
				elseif ($selectedProjects) {
					@($selectedProjects | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
				}
				else {
					@($workspaceProjects)
				}

				foreach ($tokenKey in @($actionParams.Keys)) {
					$tokenValue = $actionParams[$tokenKey]
					if ($tokenValue -is [string] -and $tokenValue -eq "{SelectedProjects}") {
						if ($resolvedSelectedProjects.Count -gt 0) {
							$actionParams[$tokenKey] = $resolvedSelectedProjects
							Write-LogDebug " [Open-Workspace] {SelectedProjects} => [$($resolvedSelectedProjects -join ', ')] for [$action].$tokenKey" -Style Success
						}
						else {
							$actionParams.Remove($tokenKey)
							Write-LogDebug " [Open-Workspace] Dropped [$tokenKey] for [$action] - no projects resolved for {SelectedProjects}" -Style Warning
						}
					}
				}

				if ($action -eq "Open-Project") {
					if (-not $actionParams.ContainsKey("Project") -and $workspaceProjects.Count -gt 0) {
						$actionParams["Project"] = $workspaceProjects
					}
					elseif (-not $actionParams.ContainsKey("Project") -and $projectMenuShown) {
						# The menu was already shown up front and nothing was picked; asking again
						# inside Open-Project would show the same menu twice.
						Write-LogDebug " [Open-Workspace] Skipping [$action] - no project selected" -Style Warning
						continue
					}

					# Capture the selected projects for {SelectedProjects} substitution in later actions
					$actionClock = [System.Diagnostics.Stopwatch]::StartNew()
					try {
						$filteredParams = Get-FilteredParams -CommandName $action -Params $actionParams
						if ($filteredParams.Count -gt 0) {
							$selectedProjects = & $action @filteredParams
						}
						else {
							$selectedProjects = & $action
						}
					}
					catch {
						Write-LogError "Error executing action [$action] for workspace [$workspaceName]: $_"
					}
					$actionTimings.Add([PSCustomObject]@{ Action = $action; Seconds = [math]::Round($actionClock.Elapsed.TotalSeconds, 2) })

					# Skip the general execution block for Open-Project since we already executed it
					continue
				}

				# Pass pre-captured existing windows and desktop offset to Set-WorkspaceWindowLayout
				if ($action -eq "Set-WorkspaceWindowLayout") {
					# Last moment a deferred tail can still land safely. The layout holds a window
					# stable only while its TITLE and dimensions stop changing, and a tail may retitle
					# a window (an Obsidian workspace load does) - arriving mid-wait it would reset that
					# window's stability and could hand the layout a title it no longer has.
					if (Get-Command Complete-DeferredActions -ErrorAction SilentlyContinue) {
						$null = Complete-DeferredActions
					}

					$actionParams["PreCapturedExistingWindows"] = $existingHandlesBeforeOpen
					if ($desktopOffset -gt 0) {
						$actionParams["DesktopOffset"] = $desktopOffset
					}

					# The selected project(s) pick the layout file's ProjectOverrides variant - the
					# same hand-off the early preparation above received. A configured value wins.
					if ($workspaceProjects.Count -gt 0 -and -not $actionParams.ContainsKey("Project")) {
						$actionParams["Project"] = $workspaceProjects
					}

					# Last moment the terminal is guaranteed readable: THIS action is what moves it onto
					# one of the workspace's own desktops, and Windows Terminal composes its tab strip
					# only while its desktop is on screen. Every tab-creating action (Open-Project,
					# Open-Terminal) has already run by now, so this snapshot is the same one the
					# recorder would take at the end of the open - minus the desktop round trip.
					#
					# -EnsureVisible is a no-op while the terminal is on the visible desktop, which is
					# the normal case here.
					if ($null -eq $terminalTabsAfterOpen) {
						$terminalTabsAfterOpen = Get-TerminalTabSnapshot -EnsureVisible
					}
				}

				# In alongside mode the workspace lands on desktops to the right of existing ones,
				# so the configured Focus-VirtualDesktop landing (e.g. DesktopNumber = 1) must be
				# shifted by the same offset. Inject DesktopOffset so the workspace's own first
				# desktop (DesktopNumber + offset) is focused instead of the original desktop 1.
				if ($action -eq "Focus-VirtualDesktop" -and $desktopOffset -gt 0) {
					$actionParams["DesktopOffset"] = $desktopOffset
				}

				# Skip Terminate-WindowsTerminalTabs -OnlyCurrent when the calling tab is a
				# project terminal tab for THIS workspace (idempotent re-run), but NOT when
				# it's from a DIFFERENT workspace's project tab. In alongside mode this code
				# only ever runs inside the relaunched shell (the parent invocation returns
				# right after spawning it), where the calling tab is the disposable bootstrap
				# tab - closing it is exactly what we want, so alongside is not skipped here.
				if ($action -eq "Terminate-WindowsTerminalTabs" -and $actionParams.ContainsKey("OnlyCurrent") -and $actionParams["OnlyCurrent"]) {
					if ($env:WT_PROJECT_TAB) {
						$isCallerTabForThisWorkspace = $workspaceProjectTabNames | Where-Object { $env:WT_PROJECT_TAB -match [regex]::Escape($_) }
						if ($isCallerTabForThisWorkspace) {
							Write-LogDebug " [Open-Workspace] Skipping Terminate-WindowsTerminalTabs -OnlyCurrent (calling from same-workspace project tab: $env:WT_PROJECT_TAB)" -Style Warning
							continue
						}
						# Don't skip - calling tab is from a different workspace's project
						Write-LogDebug " [Open-Workspace] Proceeding with Terminate-WindowsTerminalTabs -OnlyCurrent (calling from different-workspace project tab: $env:WT_PROJECT_TAB)"
					}
				}

				# Terminate-WindowsTerminalTabs with -OnlyCurrent/-IncludeCurrent ends THIS
				# process via [Environment]::Exit, which skips finally blocks - the elapsed
				# summary and the keyboard-modifier self-heal in the finally below would never
				# run. Do both now, before handing control to the terminating action.
				if ($action -eq "Terminate-WindowsTerminalTabs" -and
					(($actionParams.ContainsKey("OnlyCurrent") -and $actionParams["OnlyCurrent"]) -or
					($actionParams.ContainsKey("IncludeCurrent") -and $actionParams["IncludeCurrent"]))) {
					# Same reason the summary is printed early: the teardown record must exist before
					# the process exits, or the workspace this run just opened would be untracked and
					# Close-Workspace could not close it.
					if (-not $workspaceStateRecorded) {
						$workspaceStateRecorded = $true
						& $recordWorkspaceState
						& $recordWorkspaceBenchmark
					}

					$stopwatch.Stop()
					$elapsedSeconds = [math]::Round(($carryOverElapsed + $stopwatch.Elapsed).TotalSeconds, 1)
					Write-LogSuccess "Workspace(s) opened in $elapsedSeconds seconds!"
					$summaryPrinted = $true
					if (Get-Command Set-WorkspaceRerunCommand -ErrorAction SilentlyContinue) {
						Set-WorkspaceRerunCommand -Clear
					}
					if (Get-Command Reset-KeyboardModifiers -ErrorAction SilentlyContinue) {
						$null = Reset-KeyboardModifiers
					}

					if ($followingWorkspaces.Count -gt 0) {
						# -IncludeCurrent closes every terminal window and stops Windows Terminal
						# itself, the window of the next workspace included. So the others are closed
						# first, and only this shell's tab after the hand-over.
						if ($actionParams["IncludeCurrent"] -and -not $actionParams["OnlyCurrent"]) {
							try {
								Terminate-WindowsTerminalTabs
							}
							catch {
								Write-LogError "Error closing the other terminals for workspace [$workspaceName]: $_" -NoLeadingNewline
							}
							$actionParams.Remove("IncludeCurrent")
							$actionParams["OnlyCurrent"] = $true
						}

						$isHandedOver = $true
						Write-LogTitle "Opening [$($followingWorkspaces -join ', ')] next, in a new shell window"
						if (-not (Start-AlongsideWorkspace -Workspace $followingWorkspaces -Project $Project -ExtraArgs $ExtraArgs -StartUtc $startUtc -TimeoutSeconds 10)) {
							# This tab holds the error and the command to type, so it stays
							continue
						}
					}
				}

				$actionClock = [System.Diagnostics.Stopwatch]::StartNew()
				try {
					$filteredParams = Get-FilteredParams -CommandName $action -Params $actionParams
					if ($filteredParams.Count -gt 0) {
						& $action @filteredParams
					}
					else {
						& $action
					}
				}
				catch {
					Write-LogError "Error executing action [$action] for workspace [$workspaceName]: $_" -NoLeadingNewline
				}
				$actionTimings.Add([PSCustomObject]@{ Action = $action; Seconds = [math]::Round($actionClock.Elapsed.TotalSeconds, 2) })
			}

			# An action list without a Set-WorkspaceWindowLayout action never reached the drain
			# above, and a deferred tail must never outlive the open that queued it.
			if (Get-Command Complete-DeferredActions -ErrorAction SilentlyContinue) {
				$null = Complete-DeferredActions
			}

			# Every action has run, so whatever is on screen beyond the pre-open capture is this
			# workspace's. A terminating action already recorded it and exited; this covers the
			# ordinary path where the flow simply reaches the end.
			if (-not $workspaceStateRecorded) {
				$workspaceStateRecorded = $true
				& $recordWorkspaceState
				& $recordWorkspaceBenchmark
			}
			break
		}

		$stopwatch.Stop()
		if (-not $summaryPrinted) {
			$elapsedSeconds = [math]::Round(($carryOverElapsed + $stopwatch.Elapsed).TotalSeconds, 1)
			Write-LogSuccess "Workspace(s) opened in $elapsedSeconds seconds!"
		}
	}
	finally {
		if (Get-Command Set-WorkspaceRerunCommand -ErrorAction SilentlyContinue) {
			Set-WorkspaceRerunCommand -Clear
		}

		# The flow above synthesizes keyboard input (FancyZones shortcuts, Win+Arrow
		# snaps, shift-drag, terminal tab cycling). Guarantee the session never leaves
		# this flow with a modifier logically held down. No-op when
		# nothing is stuck.
		if (Get-Command Reset-KeyboardModifiers -ErrorAction SilentlyContinue) {
			$null = Reset-KeyboardModifiers
		}
	}

	# Last of all, once the modifier keys are released: the next shell may soon be sending keys
	if ($followingWorkspaces.Count -gt 0 -and -not $isHandedOver) {
		Write-LogTitle "Opening [$($followingWorkspaces -join ', ')] next, in a new shell window"
		$null = Start-AlongsideWorkspace -Workspace $followingWorkspaces -Project $Project -ExtraArgs $ExtraArgs -StartUtc $startUtc -TimeoutSeconds 10
	}
}
