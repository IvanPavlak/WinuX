# | ------------------------------ < Minimal Bootstrap > ------------------------------ | #

# The configuration file (parsed below, inside the Core stage, and passed to Load-PathConfiguration
# to avoid a second parse)
$ConfigFile = Join-Path $PSScriptRoot "Configuration.psd1"
if (-not (Test-Path -Path $ConfigFile)) {
	Write-Host -ForegroundColor Red "`n=> Configuration file not found: $ConfigFile"
	return
}

# Resolve this repo from the profile's own Configuration.psd1. On a provisioned machine the profile
# and Configuration.psd1 are symlinked beside each other inside the repo, so resolving the config to
# its real on-disk path locates the repo (and its Modules) no matter where it was cloned or what the
# root folder is named - nothing is hardcoded. Load-PathConfiguration (below) then performs the
# machine-type detection and the Configuration.local.psd1 deep-merge for the full configuration.
$ConfigItem = Get-Item -LiteralPath $ConfigFile -Force
$RealConfigFile = if ($ConfigItem.Target) { @($ConfigItem.Target)[0] } else { $ConfigFile }

# Derive every repo path from the config's real location via the shared Get-RepositoryPath helper.
# The profile runs before any module is imported, so dot-source the helper's single dependency-free
# file directly rather than relying on module autoload. -StartPath anchors the walk on the resolved
# PowerShell dir, so nothing here counts folder levels by hand.
$PowerShellDir = Split-Path -Path $RealConfigFile -Parent
. (Join-Path $PowerShellDir "Modules\Helper\Functions\Get-RepositoryPath.ps1")
$RepoPaths = Get-RepositoryPath -StartPath $PowerShellDir
$ModulesPath = $RepoPaths.Modules
$RepoRoot = $RepoPaths.Repo

if (-not (Test-Path $ModulesPath)) {
	Write-Host -ForegroundColor Red "`n=> Modules path not found [$ModulesPath]"
	return
}

# Every startup stage below is wrapped in a guard pair so it can be timed and, for one shell start,
# left out: `if (Test-StartupStage X) { ...; Complete-StartupStage }`. WINUX_STARTUP_SKIP names the
# stages to skip (or All), WINUX_STARTUP_TRACE a file the per-stage times are appended to, and
# $WinuXStartupTimings holds them for the running shell. Measure-ShellStartup drives both to build
# the strip-everything-then-add-one-stage-at-a-time table. Dot-sourced like Get-RepositoryPath
# because no module is imported yet. Core - the configuration parse and the imports everything else
# reads - is Required: it runs whatever the skip list says, but is still timed.
#
# Get-ConfigSetting and Test-ConfigValue ride along for a different reason: they are the only two
# Helper functions anything before the first prompt calls, and calling either through autoload would
# import the whole Helper module (80+ files, measured at 330-500 ms) plus PowerShell's module
# discovery on top. Dot-sourced, the shell reaches its prompt without importing Helper at all; the
# first Helper command typed afterwards autoloads the module as before, and the module's copies
# simply replace these. Resolve-WorkspaceTemplate and Expand-WorkspaceTemplates ride along for the
# same reason: Load-PathConfiguration expands the workspace templates (and the Schema stage reads
# the result) before the first prompt. Restore-ShellPrompt rides along so the work queued for after
# the prompt (below) can draw the prompt again without importing Helper from idle time: the
# startup tasks' -RedrawPrompt and the deferred-failure report call it. Get-WinuXCachePath rides
# along for the workspace template cache below.
#
# Every group of function files the profile dot-sources goes through Get-FunctionFileBundle
# (Helper), the way the module loaders do: one cached bundle file per group instead of one file at a
# time, each file costing about 7-8 ms on its own. It hands back the files themselves when the cache
# cannot be used (or WINUX_NO_MODULE_CACHE is 1), so the profile works without it. One bundle per
# stage keeps each stage's cost in its own stage, and a skipped stage loads nothing.
. (Join-Path $ModulesPath "Helper\Functions\Get-FunctionFileBundle.ps1")
$coreFiles = @("Test-StartupStage", "Complete-StartupStage", "Get-ConfigSetting", "Test-ConfigValue", "Resolve-WorkspaceTemplate", "Expand-WorkspaceTemplates", "Restore-ShellPrompt", "Get-WinuXCachePath").ForEach({ Join-Path $ModulesPath "Helper\Functions\$_.ps1" })
foreach ($stageFile in (Get-FunctionFileBundle -File $coreFiles -Name "ProfileCore" -Source $ModulesPath)) {
	. $stageFile
}
$null = Test-StartupStage -Name "Core" -Required

try {
	$global:Configuration = Import-PowerShellDataFile -Path $ConfigFile
}
catch {
	Write-Host -ForegroundColor Red "`n=> Failed to load Configuration file => $_"
	return
}

$CurrentModulePath = $env:PSModulePath -split ';'
if ($CurrentModulePath -notcontains $ModulesPath) {
	$env:PSModulePath = $ModulesPath + ';' + $env:PSModulePath
}

# Import the Logging module first so every module (including Bootstrap's Start-Logging /
# Stop-Logging and all Write-Log* output) can use unified logging from the very start.
try {
	Import-Module -Name Logging -Force -ErrorAction Stop -Global | Out-Null
}
catch {
	Write-Host -ForegroundColor Red "`n=> Failed to import Logging module => $_"
}

# Import Bootstrap module only
try {
	$WarningPreference = "SilentlyContinue"
	Import-Module -Name Bootstrap -Force -ErrorAction Stop -Global | Out-Null
}
catch {
	Write-Host -ForegroundColor Red "`n=> Failed to import Bootstrap module => $_"
	return
}

# Let Bootstrap handle the rest (configuration, paths, module imports). The workspace template
# expansion goes through a cache file of this checkout (Expand-CachedWorkspaceTemplates): expanding
# was measured at 230-330 ms on every start, reading the cached result back at about 40 ms.
$workspaceTemplateCache = Get-WinuXCachePath -Name "WorkspaceTemplates.psd1" -Source $RepoRoot
if (-not (Load-PathConfiguration -RepoRoot $RepoRoot -Configuration $global:Configuration -WorkspaceTemplateCache $workspaceTemplateCache -Quiet)) {
	Write-Host -ForegroundColor Red "`n=> Failed to load path configuration!"
	return
}
Complete-StartupStage

# Validate the loaded configuration against the required-key schema (warning-only, so a degraded
# config still starts the shell). -WarningAction Continue surfaces issues even though startup
# warnings are muted during the Bootstrap import above. Dot-sourced with its one helper so the
# check does not autoload the Configuration module before the prompt. The check runs only when the
# configuration files or the checking code changed; otherwise Test-CachedConfigurationSchema repeats
# the warnings it gave last time (the first call of the check costs about 40 ms).
if (Test-StartupStage -Name "Schema") {
	$schemaFiles = @("Test-ConfigurationKeyPath", "Test-ConfigurationSchema", "Test-CachedConfigurationSchema").ForEach({ Join-Path $ModulesPath "Configuration\Functions\$_.ps1" })
	foreach ($stageFile in (Get-FunctionFileBundle -File $schemaFiles -Name "ProfileSchema" -Source $ModulesPath)) {
		. $stageFile
	}
	$schemaSources = @("Configuration.psd1", "Configuration.local.psd1").ForEach({ Join-Path $RepoRoot "Windows\PowerShell\$_" })
	Test-CachedConfigurationSchema -CacheFile (Get-WinuXCachePath -Name "ConfigurationSchema.psd1" -Source $RepoRoot) -SourceFile $schemaSources -WarningAction Continue
	Complete-StartupStage
}

# | ------------------------------ < Enhance Console Experience > ------------------------------ | #

# The terminal greeting: clear, the fastfetch system info panel, and - inside a git repository, when
# TerminalGreeting.Onefetch.Enabled is on - the onefetch repository panel. Each step skips itself
# silently when its binary is not installed yet, so a freshly cloned machine starts without an error
# at the prompt.
#
# -NoResize skips the font auto-fit: a fresh shell has nothing on screen to redraw, and the Ctrl+0 /
# Ctrl+Minus round trips would only delay the first prompt. `c` (Show-TerminalGreeting) does fit.
#
# Dot-sourced like Initialize-PSReadLine below, because this runs before the System and Git modules
# are imported. Ten files: the orchestrator, its three steps, the settings resolver, the onefetch
# restyler the all-hosts profile's wrapper calls, the three the all-hosts profile's fastfetch
# wrapper calls for the image logo (which would otherwise autoload the whole System module - 80+
# files, 350-500 ms - before the first prompt), and the repository test the onefetch step is gated
# on.
if (Test-StartupStage -Name "Greeting") {
	$greetingFiles = @("Resolve-TerminalGreetingSettings", "Invoke-Clear", "Invoke-Fastfetch", "Invoke-Onefetch", "Format-OnefetchPanel", "Show-TerminalGreeting", "Get-FastfetchLogoArgument", "Get-TerminalCellSize", "New-SixelImage").ForEach({ Join-Path $ModulesPath "System\Functions\$_.ps1" })
	$greetingFiles += Join-Path $ModulesPath "Git\Functions\Test-GitRepository.ps1"
	foreach ($stageFile in (Get-FunctionFileBundle -File $greetingFiles -Name "ProfileGreeting" -Source $ModulesPath)) {
		. $stageFile
	}
	Show-TerminalGreeting -NoResize
	Complete-StartupStage
}

# Import the PSReadLine module for enhanced command-line features if we're in the console host
if (Test-StartupStage -Name "PSReadLine") {
	if ($host.Name -eq "ConsoleHost") {
		Import-Module PSReadLine
	}
	Complete-StartupStage
}

# Spectre.Console - Configuring the Windows Terminal For Unicode and Emoji Support
[console]::InputEncoding = [console]::OutputEncoding = [System.Text.UTF8Encoding]::new()

# Work that has to happen in this session but not before the first prompt is queued here and run by
# the single PowerShell.OnIdle subscription registered at the end of this file, which fires once the
# prompt is rendered and the shell has been idle ~300 ms. Each entry is a hashtable with the stage's
# Name and its Action scriptblock; the subscription runs them in order, each in its own try/catch, so
# one failing never stops the next, and reports a failure under the stage's name.
$deferredStartup = [System.Collections.Generic.List[hashtable]]::new()

# Import the Terminal-Icons module (if installed) for displaying icons in the console - on the first
# listing, not at startup. The import was measured at 500-700 ms and the icons are only needed once
# something is listed, and imported at the first OnIdle it held up typing in every new shell for
# that long. Register-TerminalIconsLazyImport points the listing aliases (ls, dir, gci - and so `l`)
# at Invoke-TerminalIconsFirstListing, which restores them, imports the module through
# Import-TerminalIcons (System: Import-Module -Global, plus the repair of the module's theme cache
# when a torn cache file is what stops the import - two shells importing at the same instant race on
# the module's rewrite of that cache) and then lists, so the first listing already has its icons.
# Get-ChildItem itself is never redirected, so module code that lists files never pays the import;
# the accepted difference is a listing typed as `Get-ChildItem` in full before any alias was used,
# which shows no icons yet. The five function files are dot-sourced (the three the import needs only
# when the first listing runs), so the System module is not autoloaded for them, and their paths are
# resolved HERE rather than when the listing runs: Reload-PowerShellProfile dot-sources this file
# from a System module function, where $ModulesPath is the loader's own System\Functions.
if (Test-StartupStage -Name "Terminal-Icons") {
	$lazyIconsFiles = @("Register-TerminalIconsLazyImport", "Invoke-TerminalIconsFirstListing").ForEach({ Join-Path $ModulesPath "System\Functions\$_.ps1" })
	foreach ($stageFile in (Get-FunctionFileBundle -File $lazyIconsFiles -Name "ProfileTerminalIcons" -Source $ModulesPath)) {
		. $stageFile
	}
	$iconsImportFiles = @("Import-TerminalIcons", "Repair-TerminalIconsThemeCache", "Test-TerminalIconsCacheFile").ForEach({ Join-Path $ModulesPath "System\Functions\$_.ps1" })
	Register-TerminalIconsLazyImport -ImportFile (Get-FunctionFileBundle -File $iconsImportFiles -Name "TerminalIconsImport" -Source $ModulesPath)
	Complete-StartupStage
}

# PSReadLine interactive options (edit mode, key handlers, history limits, predictions) come from
# Configuration.PSReadLine and are applied by Initialize-PSReadLine, which owns the ordering rules
# (-EditMode first, since it resets every earlier binding; the prediction options last and guarded,
# since they throw on consoles without virtual-terminal support). Forks tune them in
# Configuration.local.psd1, not here. Dot-sourced like Initialize-OhMyPosh below so it is available
# before the System module is imported.
if (Test-StartupStage -Name "PSReadLineOptions") {
	. (Join-Path $ModulesPath "System\Functions\Initialize-PSReadLine.ps1")
	Initialize-PSReadLine
	Complete-StartupStage
}

# Oh-My-Posh - binary resolution + init live in Initialize-OhMyPosh. Dot-invoked so the
# prompt it defines lands in this scope. On provisioned machines (AutoPathAdditions puts
# the install locations on the User PATH) this is effectively the classic one-liner.
#
# MUST stay below the PSReadLine block. A theme carrying a `transient_prompt` object makes the
# init script bind Enter to OhMyPoshEnterKeyHandler; an -EditMode call after it resets Enter to
# AcceptLine and the transient prompt then silently never fires.
if (Test-StartupStage -Name "OhMyPosh") {
	. (Join-Path $ModulesPath "System\Functions\Initialize-OhMyPosh.ps1")
	. Initialize-OhMyPosh
	Complete-StartupStage
}

# | ------------------------------ < Aliases > ------------------------------ | #

if (Test-StartupStage -Name "Aliases") {

	# | --------------- < Git Aliases > --------------- | #

	New-Alias -Name gb -Value GitBranch -Force -Option AllScope

	New-Alias -Name gbd -Value GitBranchDeleteAndPrune -Force -Option AllScope

	New-Alias -Name gwd -Value GitWorktreeRemoveAndPrune -Force -Option AllScope

	New-Alias -Name gsw -Value GitSwitch -Force -Option AllScope

	New-Alias -Name gp -Value GitPull -Force -Option AllScope

	New-Alias -Name gmm -Value GitMergeM -Force -Option AllScope

	New-Alias -Name gs -Value GitStatus -Force -Option AllScope

	# | --------------- < Miscellaneous Aliases > --------------- | #

	New-Alias -Name w -Value Open-Workspace -Force

	New-Alias -Name cw -Value Close-Workspace -Force

	New-Alias -Name c -Value Show-TerminalGreeting -Force

	New-Alias -Name l -Value ls -Force

	New-Alias -Name dnr -Value DotnetRun -Force -Option AllScope

	New-Alias -Name dnbr -Value DotnetBuildAndRun -Force -Option AllScope

	New-Alias -Name dnp -Value DotnetPublish -Force -Option AllScope

	New-Alias -Name nir -Value NpmInstallAndStart -Force -Option AllScope

	New-Alias -Name efm -Value EfCoreMigrationWizard -Force -Option AllScope

	New-Alias -Name rp -Value Run-Project -Force -Option AllScope

	New-Alias -Name t -Value Open-Terminal -Force

	New-Alias -Name gdf -Value Git-Diff -Force

	New-Alias -Name b -Value Invoke-Browser -Force

	New-Alias -Name translate -Value Invoke-GoogleTranslate -Force

	Complete-StartupStage
}

# | ------------------------------ < Startup Checks > ------------------------------ | #

if (Test-StartupStage -Name "PowerPlan") {
	$powerPlanFiles = @("Get-ChassisType", "Test-PowerPlan").ForEach({ Join-Path $ModulesPath "System\Functions\$_.ps1" })
	foreach ($stageFile in (Get-FunctionFileBundle -File $powerPlanFiles -Name "ProfilePowerPlan" -Source $ModulesPath)) {
		. $stageFile
	}
	Test-PowerPlan
	Complete-StartupStage
}

# Background log maintenance - prunes session logs and stale test-run artifacts at most once per
# Configuration.Logging.Maintenance.IntervalHours. Deferred to the first idle moment after the prompt. On
# already-swept days the fired action hits the stamp-file check inside Invoke-LogMaintenance and
# returns in ~1ms.
if (Test-StartupStage -Name "LogMaintenance") {
	$deferredStartup.Add(@{ Name = "LogMaintenance"; Action = { Invoke-LogMaintenance } })
	Complete-StartupStage
}

# Startup tasks of a newly opened terminal - every Configuration.Startup.Tasks entry with the
# TerminalOpen trigger, each run inline by Invoke-StartupTasks when its Frequency says it is due
# (the automatic repository update is one: once a day). Deferred like LogMaintenance, and queued
# after it, so the prompt is already drawn when they run; what a task prints lands below the
# prompt, typing waits until it is done, and -RedrawPrompt draws the prompt again under the output
# (without it PSReadLine waits on a blank line). With no such task, or none due, the fired action
# prints nothing and redraws nothing. Register-StartupTaskPromptCheck wraps the prompt when a
# TerminalOpen task runs once per day, so a shell that stays open into the next day - a machine
# woken from sleep - runs it at its first prompt then. It is registered first: a task whose
# command asks for Administrator privileges stops the action it runs in, and must not take the
# prompt check with it.
#
# Invoke-StartupTasks lives in the Workflow module, whose import pulls in Helper as well (measured
# at 1.0-1.7 s), and on most terminals of a day there is nothing to run. So the four Workflow
# functions the check needs are dot-sourced here, like the Helper ones at the top, and the module
# is imported only when Test-StartupTaskPending says Invoke-StartupTasks has something to do: a
# task that is due, or a task that is not valid (which it reports in every new terminal). The
# prompt wrapper Register-StartupTaskPromptCheck installs calls Invoke-StartupTaskPromptCheck,
# which is why that one rides along too: otherwise the first command typed would pay the import.
if (Test-StartupStage -Name "StartupTasks") {
	$startupTaskFiles = @("Get-StartupTaskDefinitions", "Test-StartupTaskDue", "Test-StartupTaskPending", "Register-StartupTaskPromptCheck", "Invoke-StartupTaskPromptCheck").ForEach({ Join-Path $ModulesPath "Workflow\Functions\$_.ps1" })
	foreach ($stageFile in (Get-FunctionFileBundle -File $startupTaskFiles -Name "ProfileStartupTasks" -Source $ModulesPath)) {
		. $stageFile
	}
	$deferredStartup.Add(@{
			Name   = "StartupTasks"
			# Under WINUX_STARTUP_DRAIN (Measure-ShellStartup -IncludeDeferred) the tasks run as a
			# rehearsal: the same definitions and due checks are timed, but no task is started.
			Action = {
				Register-StartupTaskPromptCheck
				if (Test-StartupTaskPending -Trigger TerminalOpen) {
					Invoke-StartupTasks -Trigger TerminalOpen -RedrawPrompt -WhatIf:($env:WINUX_STARTUP_DRAIN -eq "1")
				}
			}
		})
	Complete-StartupStage
}

# The one PowerShell.OnIdle subscription that runs the deferred work. Registering the engine event
# costs well under a millisecond, and the action fires only AFTER the prompt is rendered and the
# shell has been idle ~300ms - so shell launch pays nothing. The queue travels as a global variable
# because the action runs in a scope of its own - NOT as -MessageData: Register-EngineEvent with
# -Action silently drops it ($Event.MessageData arrives $null), so the loop would run over nothing
# and every deferred entry would quietly never happen. An entry that throws is reported, never
# swallowed: Write-LogError puts the exception in the session log and, with its stack trace, in the
# error log, prints the one red line under the prompt, and Restore-ShellPrompt draws the prompt
# again below it (an import that fails silently leaves nothing that points at the cause). The
# action's pipeline output goes to the event system, never the console. -SupportEvent keeps the
# subscription and its event job out of Get-Job / Get-EventSubscriber.
#
# It fires at most once per session through -MaxTriggerCount 1: the engine stops taking new OnIdle
# events once the action is triggered and removes the subscription itself, AFTER the action has
# returned. The action must NEVER call Unregister-Event on its own subscription: when a second
# OnIdle is queued while the action runs (PSReadLine raises one every ~300 ms of idle time, and the
# queue is slow when a workspace starts several shells at once), Unregister-Event drains the
# subscriber's pending actions by sleeping until the executing action finishes - which is the
# caller itself - so the shell's main thread polls forever, PSReadLine never reads another key
# and the tab ignores typing and Ctrl+C. The queue is taken and cleared first, so even an event
# that slipped in before the trigger count ran out finds nothing to run.
#
# WINUX_STARTUP_DRAIN=1 (set by Measure-ShellStartup -IncludeDeferred) runs the queue inline here
# instead, each entry timed as a Deferred-<Name> stage, and registers no subscription: a measuring
# child exits with -Command before OnIdle could fire, and the queue is part of the time until the
# shell accepts typing.
if ($deferredStartup.Count -gt 0 -and $env:WINUX_STARTUP_DRAIN -eq "1") {
	foreach ($deferredEntry in $deferredStartup) {
		$null = Test-StartupStage -Name "Deferred-$($deferredEntry.Name)" -Required
		try {
			# Pipeline output is dropped, as the event system drops it in the OnIdle action.
			$null = & $deferredEntry.Action
		}
		catch {
			Write-LogError "Deferred startup [$($deferredEntry.Name)] failed => $($_.Exception.Message)" -Exception $_
		}
		Complete-StartupStage
	}
}
elseif ($deferredStartup.Count -gt 0) {
	$global:WinuXDeferredStartup = $deferredStartup
	Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -SupportEvent -MaxTriggerCount 1 -Action {
		$deferredQueue = $global:WinuXDeferredStartup
		Remove-Variable -Name WinuXDeferredStartup -Scope Global -ErrorAction SilentlyContinue
		foreach ($deferredEntry in $deferredQueue) {
			try {
				& $deferredEntry.Action
			}
			catch {
				try {
					Write-LogError "Deferred startup [$($deferredEntry.Name)] failed => $($_.Exception.Message)" -Exception $_
					$null = Restore-ShellPrompt
				}
				catch { }
			}
		}
	}
}

# Integrity checks are intentionally NOT run at startup (they add ~200ms+ and shell launch
# must stay fast). Run them on-demand instead:
#   List-Functions -ListDiscrepancies   - functions loaded vs documented in docs/winux/modules
#   Test-ManifestCompleteness           - function files on disk vs each module's FunctionsToExport
#   Run-Tests -TestName "Infrastructure" - the hermetic CI versions of both, plus documentation
#                                          links and the per-function configuration guides
