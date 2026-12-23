function Bootstrap {
	<#
	.SYNOPSIS
		Orchestrates complete machine provisioning - installs software, configures Windows, creates symlinks.

	.DESCRIPTION
		Runs all provisioning steps in a fixed order. Requires administrator privileges and an active internet connection.
		Safe to re-run - all installation and configuration steps are idempotent.

		Every step is individually toggleable via BootstrapConfig.Steps (resolved once per run
		by Resolve-BootstrapSteps; -Skip/-Include override per invocation). Most steps also
		no-op on their own when their configuration section is empty, so an enabled step on
		the empty base config applies nothing. Opt-in steps that act the moment they run
		default off: MicrosoftActivationScripts, Win11Debloat, RepositoryUpdate, DeveloperMode,
		ClassicContextMenu, SystemLanguageSettings, NuGetConfig, NpmConfig, UpgradeAll, AiArtifacts, AiMarketplaces,
		AiMcpServers, ObsidianCli, VSCodeProfiles, LockedStartLayout.

		Execution sequence:
		0. Test-ConfigurationSchema, which reports missing keys and every deprecated configuration
		   key or step name still in use, with its replacement
		1. (WithInitialSetup only) Initialize-Configuration (then the configuration is reloaded),
		   Rename-Machine, Start-MicrosoftActivationScripts, Start-Win11Debloat.
		   On every run, before the first of these steps: Request-BootstrapAnswers asks all the
		   questions of the run in one go, so the rest needs nobody at the keyboard
		2. Git identity guarantee (restored from GitConfig when unset), then Update-Repositories
		   (opt-in via Steps.RepositoryUpdate) - which groups it pulls is governed by
		   BootstrapConfig.RepositoryUpdateScope; one line per repository and a totals line
		3. Execution policy, Developer Mode, classic context menu, power plan, power button actions
		4. System theme, keyboard layouts, locale, display language, the sign-in screen copy of the
		   language settings (opt-in via Steps.SystemLanguageSettings)
		5. Nerd Font, PowerShell modules, special folder redirections
		6. WSL configuration (Steps.WSL)
		7. WinGet, Scoop, and Chocolatey - install package managers then apps from CSVs
		8. Upgrade all packages, fork-defined personal steps (BootstrapConfig.PersonalSteps: functions or
		   external commands, optionally machine-gated; a failing entry is reported at the end of the
		   run instead of stopping it), .NET EF CLI. After the packages and again after the personal
		   steps the session PATH is brought in line with the registry (Update-SessionPath
		   -RegistryOrder), so later steps run the programs a new terminal would
		9. Environment variables, Conda environments, NuGet config, npm config, taskbar pins, then
		   Set-TaskbarSettings and Set-VisualEffects (no step toggle - both no-op until their
		   configuration sections are set)
		10. WSL environment initialization, symbolic links, the scheduled tasks of the configured
		    startup tasks (Set-StartupTasks; nothing while Startup.Tasks is empty), the login items
		    (Set-LoginItems; nothing while LoginItems is empty), AI artifacts - skills, mods, rules,
		    prompts and agents, on Windows and in WSL (opt-in via Steps.AiArtifacts), Claude Code
		    plugin marketplaces and their plugins (opt-in via Steps.AiMarketplaces), the MCP servers of Claude Code and
		    Codex (opt-in via Steps.AiMcpServers), the AI profile's one-time sign-ins through
		    Initialize-AiProfile (opt-in via Steps.AiProfileInit; it waits at the terminal, so an
		    unattended run leaves it off and the run only names it), Obsidian CLI flag (opt-in via
		    Steps.ObsidianCli), VS Code profiles (opt-in via Steps.VSCodeProfiles), WSL SSH setup
		    (WSL steps use the same gate)
		11. Lock taskbar layout, restart Explorer, the package summary, the apps to install by hand that
		    are missing (Show-ManualApps; nothing while ManualApps is empty), restart machine

		Logs are written via Start-Logging / Stop-Logging for the duration of the run.

	.PARAMETER RepoRoot
		Absolute path to the WinuX repository root. Defaults to the path stored in
		`$global:MachineSpecificPaths.Projects.Self.Root` if omitted.

	.PARAMETER WithInitialSetup
		Includes first-time-only steps: machine rename, Windows activation, and Win11Debloat.
		Omit this switch on subsequent runs.

	.PARAMETER Skip
		Step names forced off for this run, overriding BootstrapConfig.Steps. See
		Resolve-BootstrapSteps for the step list.

	.PARAMETER Include
		Step names forced on for this run, overriding BootstrapConfig.Steps.

	.EXAMPLE
		Bootstrap
		Re-provisions the machine - safe for repeated use after initial setup.

	.EXAMPLE
		Bootstrap -WithInitialSetup
		First-time provisioning on a new machine.

	.EXAMPLE
		Bootstrap -Skip UpgradeAll, WSL
		Re-provisions without upgrading packages or touching WSL.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory = $false)]
		[string]$RepoRoot,

		[switch]$WithInitialSetup = $false,

		[Parameter()]
		[string[]]$Skip,

		[Parameter()]
		[string[]]$Include
	)

	try {

		# Suppress progress bars to prevent console hanging
		$ProgressPreference = 'SilentlyContinue'
		# Suppress all confirmation prompts for fully automated execution
		$ConfirmPreference = 'None'

		Test-AdminPrivileges

		if (-not $global:startTime) {
			Start-Logging
		}

		if (-not $RepoRoot) {
			$RepoRoot = $global:MachineSpecificPaths.Projects.Self.Root
		}

		Load-PathConfiguration -RepoRoot $RepoRoot | Out-Null
		$steps = Resolve-BootstrapSteps -Skip $Skip -Include $Include

		# Deprecated configuration keys and step names are reported before anything runs, so a fork
		# sees what to migrate before the next MAJOR removes them (VERSIONING.md, Deprecation policy).
		Test-ConfigurationSchema -WarningAction Continue

		if ($WithInitialSetup) {
			Write-LogTitle "Initial Boostrap Started"
			# Capture personal identity/paths into Configuration.local.psd1 (from the install
			# one-liner's WINUX_* env vars, or prompted on a fresh machine), then reload so the
			# override is merged over the generic base for the rest of the run.
			# The {Dev} root is the folder that CONTAINS this repo clone (its parent), so {Dev}\<project>
			# siblings and the self-located {RepoRoot} stay consistent with wherever the repo was
			# actually cloned - independent of WINUX_DEV_PATH / WINUX_INSTALL_DIR / the clone folder name.
			$DevRoot = Split-Path -Path $RepoRoot -Parent
			# Record the machine type the engine ACTUALLY resolved above (Load-PathConfiguration set
			# $global:MachineType from HostnameToMachineType / DefaultMachineType). Without passing it,
			# Initialize-Configuration falls back to its own "Test" default and writes an override that
			# disagrees with the detected type: the BasePaths override lands under the wrong type, and the
			# next run (fresh shell, override now present) re-detects to that wrong type and silently
			# reclassifies the machine. Fall back to the config default if somehow unset.
			$detectedMachineType = if ($global:MachineType) { $global:MachineType } else { Get-ConfigSetting -Path 'DefaultMachineType' }
			Initialize-Configuration -GitName $env:WINUX_GIT_NAME -GitEmail $env:WINUX_GIT_EMAIL -DevPath $DevRoot -MachineType $detectedMachineType
			Load-PathConfiguration -RepoRoot $RepoRoot | Out-Null
			# Re-resolve: Initialize-Configuration may have just written the local override
			# whose BootstrapConfig.Steps should govern the rest of this run.
			$steps = Resolve-BootstrapSteps -Skip $Skip -Include $Include
		}
		else {
			Write-LogTitle "Bootstrap Started"
		}

		# Every question of the run, asked now. Each answer is a hashtable of the parameters of the
		# function it is named after; a function without one behaves as when called by hand.
		$answers = (Request-BootstrapAnswers -Steps $steps -WithInitialSetup:$WithInitialSetup) ?? @{}

		if ($WithInitialSetup) {
			$answer = $answers['Rename-Machine'] ?? @{}
			if ($steps.RenameMachine) { Rename-Machine @answer } else { Write-LogWarning "Machine rename skipped (BootstrapConfig.Steps.RenameMachine)" }
			$answer = $answers['Start-MicrosoftActivationScripts'] ?? @{}
			if ($steps.MicrosoftActivationScripts) { Start-MicrosoftActivationScripts @answer } else { Write-LogWarning "Microsoft Activation Scripts skipped - opt in via BootstrapConfig.Steps.MicrosoftActivationScripts" }
			$answer = $answers['Start-Win11Debloat'] ?? @{}
			if ($steps.Win11Debloat) { Start-Win11Debloat @answer } else { Write-LogWarning "Win11Debloat skipped - opt in via BootstrapConfig.Steps.Win11Debloat" }
		}

		# Guarantee a global git identity before any repository operation. Update-Repositories
		# stashes local changes, and stashing creates commit objects that git refuses without an
		# identity ("fatal: empty ident name"). The identity the user entered at installation
		# lives in the merged configuration (GitConfig - captured into Configuration.local.psd1
		# by Initialize-Configuration on the first run, committed in a personal fork), so re-runs
		# and fresh shells can always restore it from there. No-op when the identity is already
		# set or the configuration carries none (Update-Repositories stashes with an ephemeral
		# identity as the last line of defense).
		$globalGitName = git config --global user.name 2>$null
		$globalGitEmail = git config --global user.email 2>$null
		$gitUserName = Get-ConfigSetting -Path 'GitConfig.UserName'
		$gitUserEmail = Get-ConfigSetting -Path 'GitConfig.UserEmail'
		if ([string]::IsNullOrWhiteSpace($globalGitName) -and -not [string]::IsNullOrWhiteSpace($gitUserName)) {
			Invoke-LoggedCommand { git config --global user.name "$gitUserName" 2>&1 }
			if ($LASTEXITCODE -eq 0) {
				Write-LogWarning "Global git user.name was not set - restored from configuration => [$gitUserName]"
			}
			else {
				Write-LogError "Global git user.name is not set and could not be restored from configuration => [$gitUserName]"
			}
		}
		if ([string]::IsNullOrWhiteSpace($globalGitEmail) -and -not [string]::IsNullOrWhiteSpace($gitUserEmail)) {
			Invoke-LoggedCommand { git config --global user.email "$gitUserEmail" 2>&1 }
			if ($LASTEXITCODE -eq 0) {
				Write-LogWarning "Global git user.email was not set - restored from configuration => [$gitUserEmail]"
			}
			else {
				Write-LogError "Global git user.email is not set and could not be restored from configuration => [$gitUserEmail]"
			}
		}

		# Clone/update the repositories this machine defines. WHICH ones is config-driven via
		# BootstrapConfig.RepositoryUpdateScope (machine type -> "All" or one or more group names,
		# with a "Default" fallback; absent => "All", so a fork pulls every repo it defines).
		# WHETHER it runs at all is Steps.RepositoryUpdate, opt-in like every other step that
		# reaches outside this repository the moment it runs.
		# Update-Repositories is idempotent (clones if missing, fast-forwards if present).
		# -Quiet: one line per repository and a totals line; a clone still shows what git prints.
		if ($steps.RepositoryUpdate) {
			$repositoryScope = Resolve-RepositoryUpdateScope
			if ($repositoryScope.All) { Update-Repositories -All -Quiet }
			else { Update-Repositories -Group $repositoryScope.Groups -Quiet }
		}
		else {
			Write-LogWarning "Repository update skipped - opt in via BootstrapConfig.Steps.RepositoryUpdate"
		}

		if ($steps.ExecutionPolicy) { Set-CustomExecutionPolicy } else { Write-LogWarning "Execution policy skipped (BootstrapConfig.Steps.ExecutionPolicy)" }
		if ($steps.DeveloperMode) { Enable-DeveloperMode } else { Write-LogWarning "Developer Mode skipped - opt in via BootstrapConfig.Steps.DeveloperMode" }
		if ($steps.ClassicContextMenu) { Enable-ClassicContextMenu } else { Write-LogWarning "Classic context menu skipped - opt in via BootstrapConfig.Steps.ClassicContextMenu" }

		if ($steps.PowerPlan) { Set-PowerPlan -Auto } else { Write-LogWarning "Power plan skipped (BootstrapConfig.Steps.PowerPlan)" }
		if ($steps.PowerButtonActions) { Set-PowerButtonActions -Auto } else { Write-LogWarning "Power button actions skipped (BootstrapConfig.Steps.PowerButtonActions)" }
		if ($steps.AutoLock) { Set-AutoLock -Auto } else { Write-LogWarning "Automatic lock skipped (BootstrapConfig.Steps.AutoLock)" }
		if ($steps.WindowsUpdate) { Set-WindowsUpdate -Auto } else { Write-LogWarning "Windows Update skipped (BootstrapConfig.Steps.WindowsUpdate)" }

		if ($steps.SystemTheme) { Set-SystemTheme -Auto -KeepTerminalOpen } else { Write-LogWarning "System theme skipped (BootstrapConfig.Steps.SystemTheme)" }

		# Each language setting has its own Windows mechanism, so no two steps write the same thing.
		# The keyboard step is the one language list write and runs first, so nothing it may reset
		# (the culture's formats, the display language override) is set before it. The sign-in
		# screen copy comes last and copies what the three steps before it left.
		if ($steps.KeyboardLayouts) { Set-KeyboardLayouts -LayoutSet (Get-ConfigSetting -Path 'DefaultKeyboardLayoutSet') } else { Write-LogWarning "Keyboard layouts skipped (BootstrapConfig.Steps.KeyboardLayouts)" }
		if ($steps.Locale) { Set-Locale -Locale (Get-ConfigSetting -Path 'DefaultLocale') } else { Write-LogWarning "Locale skipped (BootstrapConfig.Steps.Locale)" }
		if ($steps.DisplayLanguage) { Set-DisplayLanguage -Language (Get-ConfigSetting -Path 'DefaultDisplayLanguage') } else { Write-LogWarning "Display language skipped (BootstrapConfig.Steps.DisplayLanguage)" }
		if ($steps.SystemLanguageSettings) { Copy-LanguageSettingsToSystem } else { Write-LogWarning "Sign-in screen language settings skipped - opt in via BootstrapConfig.Steps.SystemLanguageSettings" }
		Display-SystemLanguageSettings

		if ($steps.NerdFont) { Configure-NerdFont -FontName (Get-ConfigSetting -Path 'DefaultNerdFont') } else { Write-LogWarning "Nerd Font skipped (BootstrapConfig.Steps.NerdFont)" }
		if ($steps.PowerShellModules) { Install-PowerShellModules } else { Write-LogWarning "PowerShell modules skipped (BootstrapConfig.Steps.PowerShellModules)" }

		if ($steps.SpecialFolders) { Set-SpecialFolders } else { Write-LogWarning "Special folders skipped (BootstrapConfig.Steps.SpecialFolders)" }

		Restart-Explorer

		# WSL provisioning is config-driven via Steps.WSL. Nothing else in Bootstrap depends on
		# WSL, so minimal profiles (fresh test VMs) skip the Ubuntu
		# download, the interactive first-launch account setup, and the reboot it needs.
		if ($steps.WSL) {
			$answer = $answers['Configure-WSL'] ?? @{}
			Configure-WSL @answer
		}
		else {
			Write-LogWarning "WSL setup disabled for machine type [$global:MachineType] (BootstrapConfig.Steps.WSL) - skipping Configure-WSL, Initialize-WSLEnvironment, Configure-WSLSSH"
		}

		# Which package managers this machine actually uses: listed in PackageManagers AND holding at
		# least one app for this machine type (see Resolve-PackageManagers, which reports the ones it
		# drops). A manager with nothing to install is never installed just to sit there managing
		# nothing - the base Scoop and Chocolatey lists ship empty, so a vanilla bootstrap installs
		# WinGet alone. The step toggles remain the per-invocation override on top of that.
		$managers = @(Resolve-PackageManagers)

		# What the package steps did, app by app, shown as one summary at the end of the run.
		$packageResults = @()

		if ($steps.WinGetApps -and $managers -contains "WinGet") {
			Install-WinGetPackageManager
			$packageResults += @(Install-WinGetApps -PassThru)
		}
		elseif (-not $steps.WinGetApps) {
			Write-LogWarning "WinGet apps skipped (BootstrapConfig.Steps.WinGetApps)"
		}

		if ($steps.ScoopApps -and $managers -contains "Scoop") {
			Install-ScoopPackageManager
			Install-ScoopApps
		}
		elseif (-not $steps.ScoopApps) {
			Write-LogWarning "Scoop apps skipped (BootstrapConfig.Steps.ScoopApps)"
		}

		if ($steps.ChocolateyApps -and $managers -contains "Chocolatey") {
			Install-ChocolateyPackageManager
			$packageResults += @(Install-ChocolateyApps -PassThru)
		}
		elseif (-not $steps.ChocolateyApps) {
			Write-LogWarning "Chocolatey apps skipped (BootstrapConfig.Steps.ChocolateyApps)"
		}

		# The managers resolved above are handed over rather than resolved a second time: same answer,
		# one set of skip warnings per run, and the upgrade provably covers exactly what was installed.
		if ($steps.UpgradeAll -and $managers.Count -gt 0) {
			$packageResults += @(Upgrade-All -PackageManager $managers -PassThru)
		}
		elseif (-not $steps.UpgradeAll) {
			Write-LogWarning "Package upgrade skipped - opt in via BootstrapConfig.Steps.UpgradeAll"
		}

		# An installer writes its folder to the registry PATH only, and this session was started
		# before that. In registry order, so an older copy elsewhere on PATH does not win.
		Update-SessionPath -RegistryOrder | Out-Null

		# Fork-defined optional install steps (BootstrapConfig.PersonalSteps) - the base config
		# ships an empty list, so a vanilla WinuX bootstrap runs nothing here. Entries are plain
		# function names, machine-gated hashtables or external commands; see Invoke-PersonalSteps.
		# A failing entry does not stop the run: its name comes back and is reported at the end.
		$failedPersonalSteps = @(Invoke-PersonalSteps -Answers $answers)
		Update-SessionPath -RegistryOrder | Out-Null

		if ($steps.DotnetEf) { Install-DotnetEf } else { Write-LogWarning "dotnet-ef skipped (BootstrapConfig.Steps.DotnetEf)" }

		if ($steps.EnvironmentVariables) { Set-EnvironmentVariables -Auto } else { Write-LogWarning "Environment variables skipped (BootstrapConfig.Steps.EnvironmentVariables)" }

		$answer = $answers['Create-CondaEnvironments'] ?? @{}
		if ($steps.CondaEnvironments) { Create-CondaEnvironments @answer } else { Write-LogWarning "Conda environments skipped (BootstrapConfig.Steps.CondaEnvironments)" }
		$answer = $answers['Configure-NuGetConfig'] ?? @{}
		if ($steps.NuGetConfig) { Configure-NuGetConfig @answer } else { Write-LogWarning "NuGet config skipped - opt in via BootstrapConfig.Steps.NuGetConfig" }
		$answer = $answers['Configure-NpmConfig'] ?? @{}
		if ($steps.NpmConfig) { Configure-NpmConfig @answer } else { Write-LogWarning "npm config skipped - opt in via BootstrapConfig.Steps.NpmConfig" }

		if ($steps.Taskbar) { Configure-Taskbar -FromBootstrap } else { Write-LogWarning "Taskbar pins skipped (BootstrapConfig.Steps.Taskbar)" }

		# Config-driven (TaskbarSettings); no-op unless the fork opts in. Applies the
		# Settings > Personalisation > Taskbar page, auto-hide included.
		Set-TaskbarSettings

		# Config-driven (VisualEffects); no-op unless the fork opts in. Applies the
		# Performance Options visual-effects profile (registry + SystemParametersInfo).
		Set-VisualEffects

		if ($steps.WSL) {
			Initialize-WSLEnvironment
		}

		if ($steps.SymbolicLinks) { SymbolicLinkMaker } else { Write-LogWarning "Symbolic links skipped (BootstrapConfig.Steps.SymbolicLinks)" }

		# Startup tasks (Startup.Tasks) - registers the scheduled tasks that run them at sign-in,
		# unlock and wake, and removes the ones nothing needs any more. The base lists no startup
		# task, so on a vanilla configuration this registers nothing.
		if ($steps.StartupTasks) { Set-StartupTasks } else { Write-LogWarning "Startup tasks skipped (BootstrapConfig.Steps.StartupTasks)" }

		# Login items (LoginItems) - adds the listed apps to the user's Run key so they start at
		# sign-in; never removes one. The base lists none, so on a vanilla configuration this adds nothing.
		if ($steps.LoginItems) { Set-LoginItems } else { Write-LogWarning "Login items skipped (BootstrapConfig.Steps.LoginItems)" }

		# Machine-global AI artifacts (docs/winux/ai/artifacts.md) - links the skills, mods, rules, prompts
		# and agents under AiArtifacts.Root into the apps AiArtifacts.Deploy names, on Windows and in WSL.
		# The base deploys into no app, so this is opt-in.
		if ($steps.AiArtifacts) { Deploy-AiArtifacts } else { Write-LogWarning "AI artifacts skipped - opt in via BootstrapConfig.Steps.AiArtifacts" }

		# Claude Code plugin marketplaces (docs/winux/ai/mods.md) - registers every marketplace under
		# AiMarketplaces.Marketplaces in the user settings, seeds the plugins' options and installs the
		# plugins through the CLI. The base names no marketplaces, so this is opt-in as well.
		if ($steps.AiMarketplaces) { Deploy-AiMarketplaces } else { Write-LogWarning "AI marketplaces skipped - opt in via BootstrapConfig.Steps.AiMarketplaces" }

		# MCP servers (docs/winux/ai/mcp-servers.md) - adds every server under AiMcpServers.Servers to the
		# apps AiMcpServers.Deploy names (Claude Code through its CLI, Codex in its config.toml), on
		# Windows and in WSL. The base names no servers, so this is opt-in as well.
		if ($steps.AiMcpServers) { Deploy-AiMcpServers } else { Write-LogWarning "AI MCP servers skipped - opt in via BootstrapConfig.Steps.AiMcpServers" }

		# The sign-ins an AI profile needs (the Claude login of its Plan, gh, the OAuth MCP servers)
		# happen in the tools themselves and wait at the terminal, so the step that walks them is
		# opt-in: without it a run stays unattended and only names Initialize-AiProfile. It comes
		# after the AI steps, so the Plan pin is deployed before the Claude login is checked.
		$aiProfile = Resolve-AiProfile
		if ($steps.AiProfileInit) {
			if ($aiProfile.Enabled) { Initialize-AiProfile }
			else { Write-LogWarning "AI profile sign-ins skipped - no AI profile is active (AiProfiles)" }
		}
		elseif ($aiProfile.Enabled) {
			Write-LogWarning "AI profile [$($aiProfile.Name)] sign-ins skipped - run Initialize-AiProfile once on this machine, or opt in via BootstrapConfig.Steps.AiProfileInit"
		}

		# Obsidian's command line interface toggle is per-machine app state ("cli": true in
		# %APPDATA%\obsidian\obsidian.json), never carried by a synced vault - Open-Obsidian cannot
		# load workspaces until it is set. -CreateIfMissing readies a machine Obsidian has not
		# started on yet. Opt-in: it edits another application's settings file.
		if ($steps.ObsidianCli) { Enable-ObsidianCli -CreateIfMissing } else { Write-LogWarning "Obsidian CLI skipped - opt in via BootstrapConfig.Steps.ObsidianCli" }

		# VS Code profiles (docs/winux/configuration/guides/application/Deploy-VSCodeProfiles.md) - links
		# the profile files of every catalogue entry VSCodeProfiles.Deploy names for this machine
		# type and installs their extensions. Runs after the package managers so VS Code is
		# installed. The base catalogue is empty, so this is opt-in as well.
		if ($steps.VSCodeProfiles) { Deploy-VSCodeProfiles } else { Write-LogWarning "VS Code profiles skipped - opt in via BootstrapConfig.Steps.VSCodeProfiles" }

		if ($steps.WSL) {
			Configure-WSLSSH
		}

		if ($steps.LockedStartLayout) {
			try {
				$explorerPolicyRegistryPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer"
				Set-ItemProperty -Path $explorerPolicyRegistryPath -Name "LockedStartLayout" -Value 1 -Type DWord -Force
				Write-LogSuccess "Taskbar layout locked to prevent future modifications!"
			}
			catch {
				Write-LogWarning "Could not lock taskbar layout => $($_.Exception.Message)"
			}
		}
		else {
			Write-LogWarning "Taskbar layout lock skipped - opt in via BootstrapConfig.Steps.LockedStartLayout"
		}

		Restart-Explorer

		Show-PackageSummary -Result $packageResults

		# The apps no package manager carries (ManualApps) that are missing here, each with its link.
		# Config-driven: the base lists none, so on a vanilla configuration this prints nothing.
		Show-ManualApps

		if ($failedPersonalSteps.Count -gt 0) {
			Write-LogError "Bootstrap completed with failed personal steps => $($failedPersonalSteps -join ', ') - rerun them with Invoke-PersonalSteps"
		}
		else {
			Write-LogSuccess "Bootstrap completed"
		}

		# A Yes from the start does not hold after a failed step: a restart would hide the failure above,
		# so the question is asked again.
		$answer = $answers['Restart-Machine'] ?? @{}
		if ($failedPersonalSteps.Count -gt 0 -and $answer['Selection'] -eq 'Yes') { $answer = @{} }
		Restart-Machine @answer
	}
	catch {
		Write-LogError "Bootstrap failed => $($_.Exception.Message)" -Exception $_
		if ($_.InvocationInfo -and $_.InvocationInfo.ScriptName) {
			Write-Host -ForegroundColor DarkGray ("   at {0}:{1}  =>  {2}" -f (Split-Path -Leaf $_.InvocationInfo.ScriptName), $_.InvocationInfo.ScriptLineNumber, $_.InvocationInfo.Line.Trim())
		}
		throw
	}
	finally {
		if ($global:startTime) {
			Stop-Logging
		}
	}
}
