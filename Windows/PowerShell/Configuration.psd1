# ==============================================================================
# OVERVIEW
# ==============================================================================
# This file is the central configuration hub for the entire PowerShell system.
# It controls all aspects of the bootstrap process, system configuration,
# application management, and workflow automation.
#
# EMPTY-BY-DEFAULT PHILOSOPHY:
# The base WinuX configuration is intentionally EMPTY for everything user-specific.
# A vanilla install (WinuX.exe or the irm one-liner) changes NOTHING personal: no
# theme, wallpaper, locale, keyboard layout, display language, Wake-on-LAN targets,
# power settings, taskbar pins, personal symlinks, or personal registry tweaks.
# Every consumer function no-ops with a "not configured" warning when its section
# is empty, so an enabled bootstrap step on the empty base applies nothing.
#
# You opt in per feature by setting values in Configuration.local.psd1, which is
# deep-merged over this file at load (hashtables merge per key; arrays and scalars
# replace wholesale - see Merge-Hashtable). This file stays the generic tracked
# base; never edit it in a fork.
#
# What DOES run on a vanilla bootstrap: repository update, execution policy
# (Process scope), the framework apps in WinGetApps.csv (PowerShell, Windows
# Terminal, PowerToys), PowerShell modules, and the framework symlinks (the
# PowerShell profile that persists WinuX into new shells, plus the FancyZones
# files backing the window machinery). WinGet is the only package manager
# installed, because it is the only one the base has apps for - Scoop and
# Chocolatey ship empty lists and are skipped entirely (see PackageManagers).
# Individual bootstrap steps are toggleable
# via BootstrapConfig.Steps (see that section); invasive steps such as
# MicrosoftActivationScripts, Win11Debloat, DeveloperMode, ClassicContextMenu, NuGetConfig,
# NpmConfig, UpgradeAll, AiArtifacts, AiMarketplaces, AiMcpServers, AiProfileInit, ObsidianCli and LockedStartLayout are OFF
# until you opt in. A vanilla run
# therefore installs the framework apps but upgrades nothing else already
# on the machine.
#
# The configuration uses a hierarchical structure with path templates and machine-specific overrides
# to eliminate duplication while supporting any number of machines
# from a single configuration file.
#
# ORDERING RULE - "order is where you write it":
# Every section whose entries become a menu is an ORDERED LIST: an array of single-key
# hashtables, one per entry, where the key is the entry name and the value is the entry.
#
#   WorkspaceActions = @(
#       @{ Default = @( <actions> ) }
#       @{ WinuX   = @( <actions> ) }
#   )
#
# The menu follows the order they are written here, and an entry is defined exactly once -
# there is no separate name list to keep in sync with the definitions. A plain hashtable cannot
# carry the order: Import-PowerShellDataFile returns a System.Collections.Hashtable,
# and key order is lost at load time. Sections shaped this way: BrowserGroups,
# RepositoryGroups, ProjectActions, WorkspaceActions, AcrobatPdfGroups,
# WakeOnLanConfig, Locales, KeyboardLayoutSets and NerdFonts. RunnableProjectMappings is
# an ordered record list (each record carries its own Name) and reads the same way.
#
# GROUPS (optional):
# The entries of a menu section can be put inside named groups, to any depth, next to entries
# without one:
#
#   WorkspaceActions = @(
#       @{ Default = @( <actions> ) }
#       @{ Work    = @(
#               @{ MyProject = @{ Template = "Project" } }
#               @{ MyOrg     = @( <actions> ) }
#           )
#       }
#   )
#
# An entry is a group when everything in its list is itself an entry, @{ Name = <entry> }. The
# menu shows a group closed (MenuOpenLevels) and Right or Enter opens it. In a menu that takes
# several picks a group stands for everything in it, by its name as well (Open-Workspace Work).
# Every entry keeps its own name, and a name is used once in a section, group names included.
# Works in every ordered section above but BrowserGroups and RepositoryGroups, which have groups
# of their own, and in the lists of records with a Name: VSCodeProjects, VisualStudioSolutions,
# ProjectTerminals, RunnableProjectMappings, DockerCleanupActions.
# → Flattened at load by Expand-MenuGroups; the menus read the groups from MenuGroups
#
# Plain hashtables stay plain where order means nothing - a lookup table keyed by machine
# type (Themes, PowerPlans) or by name (KeyboardLayouts, DisplayLanguages).
#
# ARCHITECTURE:
# - BasePaths: Root directories per machine type (e.g., C:\Users\Name\Dev, etc.)
# - PathTemplates: Common paths using placeholders ({Dev}, {User}, {MachineType})
# - MachineOverrides: Machine-specific differences (rarely needed due to templates, but available)
# - Expand-ConfigPaths: Runtime function that expands placeholders into actual paths
#
# PLACEHOLDER SYSTEM:
# - {Dev}          → BasePaths.Dev for the current machine (e.g., "C:\Users\User\Development")
# - {User}         → BasePaths.User for the current machine (e.g., "C:\Users\You")
# - {MachineType}  → Current machine type (ships with "Test"; add your own)
# - {RepoRoot} → Resolved WinuX repository root path
# - {AppData}      → User's AppData\Roaming folder (e.g., "C:\Users\You\AppData\Roaming")
#
# USAGE:
# This configuration is automatically loaded during:
# 1. Bootstrap process (Install-Bootstrap.ps1 → Bootstrap.ps1 → Load-PathConfiguration)
# 2. PowerShell profile initialization (Microsoft.PowerShell_profile.ps1)
# 3. Manual load via: Load-PathConfiguration -RepoRoot "C:\Path\To\WinuX"
#
# After loading, configuration is available globally:
# - $global:Configuration (Universal configuration and templates)
# - $global:MachineSpecificPaths (Paths with placeholders expanded for current machine)
# - $global:MachineType (Current machine type → ships with "Test"; add your own)
#
# CONFIGURATION SECTIONS AND THEIR CONSUMERS:
#
# System Configuration:
# → GitConfig                           : Install-Git
# → Locales, DisplayLanguages           : Set-Locale, Set-DisplayLanguage
# → KeyboardLayouts                     : Set-KeyboardLayouts
# → SystemLanguageSettings              : Copy-LanguageSettingsToSystem
# → NerdFonts, DefaultNerdFont          : Configure-NerdFont
# → ExplorerOptions                     : Set-ExplorerOptions
# → VisualEffects                       : Set-VisualEffects
# → TaskbarSettings                     : Set-TaskbarSettings
# → AutoEnvironmentVariables            : Set-EnvironmentVariables
# → DotnetProjectsSearchPath            : Determine-DotnetDependencies
# → NuGetConfig                         : Configure-NuGetConfig
# → NpmConfig, NpmRegistries            : Configure-NpmConfig
# → Themes                              : Set-SystemTheme
# → SystemTheme.Steps                    : Resolve-SystemThemeSteps → Set-SystemTheme
# → PowerButtonActions                  : Set-PowerButtonActions
# → PowerPlans                          : Set-PowerPlan
# → AutoLock                            : Set-AutoLock
# → WindowsUpdate                       : Set-WindowsUpdate
# → WallpaperStyles, SetWallpaper*Settings : Set-Wallpaper
# → TaskbarConfiguration*               : Configure-Taskbar, Unpin-TaskbarApps, Clear-TaskbarPins
#
# Path & Repository Management:
# → BasePaths, PathTemplates     : Expand-ConfigPaths, all path-dependent functions
# → SymbolicLinks                : SymbolicLinkMaker
# → RepositoryGroups             : Update-Repositories, Initialize-Repository
# → GitHub URLs                  : All git clone/update operations
#
# Project & Workflow Management:
# → ProjectActions                : Open-Project
# → ProjectTerminals              : Open-ProjectTerminals, Run-Project, Resolve-ProjectPath
# → RunnableProjectMappings       : Run-Project
# → RunProject.Steps              : Run-Project (optional steps, e.g. Docker)
# → PublishProject                : Publish-Project, DotnetPublish, NpmRunBuild (deployment packages)
# → DockerComposeFiles            : Start-Containers, Resolve-ProjectDockerCompose (Run-Project)
# → DockerTimeouts                : DockerWizard
# → DockerCleanupActions          : Docker-Cleanup
# → DockerCleanupStartMode        : Docker-Cleanup (starts Docker through DockerWizard)
# → VisualStudioSolutions         : Open-VisualStudio
# → VSCodeProjects                : Open-VSCode
#
# Workspace Management:
# → WorkspaceActions, DefaultWorkspace, WorkspaceBenchmark : Open-Workspace
# → WorkspaceActions Machine / LayoutMachine / Project scopes and MachineParameters / LayoutMachineParameters / ProjectParameters tables : Resolve-WorkspaceActions (for Open-Workspace, Measure-WorkspaceOpen)
# → WorkspaceTemplates, templated WorkspaceActions entries : Resolve-WorkspaceTemplate (expanded at load by Expand-WorkspaceTemplates)
#
# Application Configuration:
# → BrowserGroups                   : Open-Browser, Test-BrowserGroupAlreadyOpen
# → AcrobatPdfGroups                : Open-Acrobat
# → Universal executable paths      : Open-* functions (DBeaver, VirtualBox, etc.)
#
# Bootstrap Process:
# → PackageManagers              : Resolve-PackageManagers → Bootstrap, Upgrade-All
# → ExternalTools                : Get-ExternalToolSettings, Resolve-ExternalToolPackage → Confirm-ExternalTool (Get-VideoTranscript)
# → BootstrapConfig              : Bootstrap, Install-Bootstrap
#
# Machine Type Detection:
# → ValidMachineTypes            : DetermineMachineType, Test-MachineTypeScope
# → HostnameToMachineType        : DetermineMachineType
# → DefaultMachineType           : DetermineMachineType
# → LaptopChassisTypes           : Test-PowerPlan (WMI chassis type detection)
#
# UI & Visual Configuration:
# → ListFunctionsColors             : List-Functions
# → ShowFunctionDetailsColors       : Show-FunctionDetails
# → LoadingSpinners, DefaultSpinner : Loading-Spinner
# → MenuPageSize, MenuOpenLevels    : Resolve-Selection
# → FunctionDiscrepancyExclusions   : List-Functions
# → DefaultTranslateLanguages       : Invoke-GoogleTranslate
# → Transcript                      : Get-VideoTranscript, Get-TranscriptSettings
#
# Window Management & FancyZones:
# → LayoutNumbers                : Apply-FancyZones (keyboard shortcut mapping)
# → FancyZonesApplyMethod        : Apply-FancyZones (applied-layouts.json write or hotkeys)
# → WorkspaceLayoutPipelining    : Set-WorkspaceWindowLayout (position and snap each desktop as it is ready)
# → WorkspaceLayoutPrepareEarly  : Open-Workspace (desktops and zone layouts before the launch actions)
# → ZoneNameMappings             : Get-FancyZone (human-readable zone names to indices)
# → Layout files in Layouts/*/   : Set-WorkspaceWindowLayout, Visualize-Layouts
# → SmallDisplayMachineType      : Get-LayoutMachineType (layout set for a small display)
# → LayoutMachineTypeOverrides   : Get-LayoutMachineType (manual per-machine layout set)
# → ResetAllWindowsDefaults      : Reset-Windows (per-machine consolidation target)
#
# CUSTOMIZATION GUIDE:
# Common customizations and where to make them:
#
# 1. Add a new machine (all in Configuration.local.psd1):
#    - Add hostname → machine type mapping in HostnameToMachineType
#    - Add base paths in BasePaths section
#    - Opt in to a machine-specific theme in Themes (empty by default)
#    - Opt in to wallpaper settings in WallpaperDarkSettings/WallpaperLightSettings (empty by default)
#    - Add taskbar apps (optional) in TaskbarConfiguration* (empty by default)
#    - Create layout files in Layouts/{MachineType}/ folder
#
# 2. Change development directory:
#    - Update BasePaths.Dev for your machine type
#    - All paths using {Dev} placeholder will automatically adjust
#
# 3. Add a new project:
#    - Add project path entry in PathTemplates.Projects
#    - Add a repository entry in RepositoryGroups (with Name, UrlPath, LocalPath)
#    - Add project actions in ProjectActions (defines what happens when project opens)
#    - Optionally add to VSCodeProjects for Open-VSCode
#    - Optionally add to VisualStudioSolutions for Open-VisualStudio
#    - Optionally add to ProjectTerminals for Open-ProjectTerminals
#    - Optionally add to RunnableProjectMappings for Run-Project
#
# 4. Add a new repository:
#    - Add URL in Universal.GitHub.Private or Universal.GitHub.YourDefinedGroup
#    - Add a repository entry to a group in RepositoryGroups with:
#      * Name: Repository name used for selection and by-name updates
#      * UrlPath: Dot-notation path to URL in Universal.GitHub (e.g., "Universal.GitHub.Private.MyRepo")
#      * LocalPath: Dot-notation path to local directory (e.g., "Projects.MyProject.Root")
#      * Group: the group key the entry lives under ("Private", "Work", ... - freely configurable)
#
# 5. Configure new application:
#    - Add to WinGetApps.csv, ScoopApps.csv, or ChocolateyApps.csv in Bootstrap/Data/
#    - CSV format for WinGetApps: App,Version,Scope,Interactive,Source,Machine
#      * Version: "Latest" or specific version
#      * Scope: "d" (default), "m" (machine-wide), "u" (user)
#      * Interactive: "y" (yes), "n" (no)
#      * Source: "w" (winget), "s" (msstore)
#      * Machine: "All", "Test", or your own types, combinable like "PC/Laptop"
#    - CSV format for ScoopApps: App,Version,Global,Machine
#    - CSV format for ChocolateyApps: App,Version,Params,Force,Machine
#
# 6. Add symbolic link:
#    - Add entry in PathTemplates.SymbolicLinks with Path and Target
#    - Path: Where the symlink will be created
#    - Target: What the symlink points to (source file/folder in WinuX)
#    - Use placeholders for machine-independent configuration
#    - Nested symlinks supported: PowerToys = @{ Settings = @{ Path = ...; Target = ... } }
#
# 7. Add workspace:
#    - Configure actions in WorkspaceActions with array of action configs
#    - Or stamp out a WorkspaceTemplates entry: @{ MyProject = @{ Template = "Project" } }
#    - Optionally point DefaultWorkspace at it to make it the [Enter] default in the menu
#    - Each action: @{ Action = "FunctionName"; Parameters = @{ Param1 = "Value" } }
#    - Create layout file in Layouts/{MachineType}/{WorkspaceName}_{MachineType}.psd1
#    - Run Visualize-Layouts -Layout "{WorkspaceName}_{MachineType}" -Update to add visualization
#
# 8. Add Browser URL group:
#    - Add group to BrowserGroups with hierarchical structure
#    - Simple: @{ GroupName = @( "https://url1.com", "https://url2.com" ) }
#    - Named: @{ GroupName = @( @{ Name = "UrlName"; Url = "https://url.com" } ) }
#    - Nested: @{ Parent = @( @{ Child = @( @{ Name = "..."; Url = "..." } ) } ) }
#    - Names must be unique across all groups (used for direct access)
#
# 9. Configure window layout for workspace:
#    - Create .psd1 file in Layouts/{MachineType}/ folder (e.g., MyWorkspace_PC.psd1)
#    - Define Monitors section with VirtualDesktopLayouts (maps desktop index to layout name)
#    - Define Layout array with window placement rules:
#      * ProcessName: Process name (e.g., "Code", "firefox")
#      * WindowTitle: Title pattern with wildcards (e.g., "*Visual Studio Code")
#      * DesktopNumber: Virtual desktop index (1-based)
#      * Zone: Zone name from ZoneNameMappings (e.g., "Left", "Top-Right")
#      * Monitor: "Primary" or "Secondary"
#    - Run: Visualize-Layouts -Layout "MyWorkspace_PC" -Update
#
# For detailed documentation on each section, see the comment blocks below.
# For usage examples, refer to the documentation.
#
# ==============================================================================

@{
	# ==========================================================================
	# Universal Constants (Machine-Independent)
	# ==========================================================================
	# Constants that remain the same across all machines.
	# These are typically system paths, executable locations, or shared URLs.
	#
	# Example:
	#   Desktop             = $null  # Auto-resolved to user's desktop
	#   FirefoxExe          = "C:\Program Files\Mozilla Firefox\firefox.exe"
	#   GitHub.Base         = "https://YourUsername@github.com"
	#   GitHub.Private.*    = Repository paths for private projects
	# ==========================================================================
	Universal                     = @{
		Desktop                  = $null
		Fonts                    = "C:\Windows\Fonts"
		TaskbarPinFolder         = "{AppData}\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"
		IconCacheDb              = "{User}\AppData\Local\IconCache.db"
		IconCacheFolder          = "{User}\AppData\Local\Microsoft\Windows\Explorer"
		OhMyPoshThemeFile        = "{User}\.config\oh-my-posh\WinuX.omp.json"

		# OPT-IN. An image fastfetch renders instead of the text logo, in the terminals that can
		# display one - WezTerm and Windows Terminal. Read by Get-FastfetchLogoArgument, which the
		# all-hosts profile (Windows\PowerShell\profile.ps1, itself an opt-in symbolic link)
		# wires into a global `fastfetch` function. $null keeps the text logo everywhere. WinuX
		# ships its own logo at Windows\WinuX\WinuXLogoTransparent.png to point this at:
		#   FastFetchImageLogo = "{RepoRoot}\Windows\WinuX\WinuXLogoTransparent.png"
		#
		# A hashtable keyed by machine type gives each machine its own image. A machine with no
		# entry gets none, so adding one never turns the feature on for the others:
		#   FastFetchImageLogo = @{
		#       PC   = "{RepoRoot}\Windows\WinuX\WinuXLogoTransparent.png"
		#       Work = "{RepoRoot}\FastFetch\Windows\CompanyLogo.png"
		#   }
		FastFetchImageLogo       = $null
		FirefoxExe               = "C:\Program Files\Mozilla Firefox\firefox.exe"
		OutlookLauncherExe       = "C:\Windows\explorer.exe"
		DockerExe                = "C:\Program Files\Docker\Docker\frontend\Docker Desktop.exe"
		WindowsTerminalHome      = "{User}"

		# Application executable paths consumed by Start-Application (Open-* functions).
		# These ship empty - an unconfigured path makes its Open-* function warn (Open-Steam
		# logs an error) and return instead of launching anything.
		# Set the ones you use in
		# Configuration.local.psd1, e.g.:
		#   SteamExe            = "C:\Program Files (x86)\Steam\steam.exe"
		#   DbeaverExe          = "{User}\AppData\Local\DBeaver\dbeaver.exe"
		#   TeamViewerExe       = "C:\Program Files\TeamViewer\TeamViewer.exe"
		#   NotepadPlusPlusExe  = "C:\Program Files\Notepad++\notepad++.exe"
		#   VisualStudio2026Exe = "C:\Program Files\Microsoft Visual Studio\18\Community\Common7\IDE\devenv.exe"
		#   VirtualBoxExe       = "C:\Program Files\Oracle\VirtualBox\VirtualBox.exe"
		SteamExe                 = ""
		DbeaverExe               = ""
		TeamViewerExe            = ""
		NotepadPlusPlusExe       = ""
		VisualStudio2026Exe      = ""
		VirtualBoxExe            = ""

		# Process Cleanup
		# → Consumer: Terminate-AllProcessesByName (via Kill-All)
		# Process names force-terminated by Terminate-AllProcessesByName. The base ships a
		# minimal example list - keep your real cleanup targets in Configuration.local.psd1
		# (the override replaces this array wholesale on merge). Docker is intentionally not
		# listed: DockerWizard stops it before this function runs.
		TerminateProcessNames    = @(
			"Code"
		)

		# → Consumer: Terminate-AllProcessesWithVisibleWindows (via Kill-All)
		# Process names never force-killed by Terminate-AllProcessesWithVisibleWindows. Browser
		# processes from Browsers below are excluded automatically (Terminate-AllBrowserProcesses
		# closes those windows gracefully instead). The PowerToys entries are load-bearing:
		# killing only the visible PowerToys.Settings window leaves the supervisor in a "running
		# but FancyZones absent" half-state that breaks subsequent workspace layout application
		# and forces an expensive Start-FancyZones -ForceRestart. Never remove them.
		# An entry may also be @{ Name = "<process>"; Machine = "PC/Work" } to apply only on
		# those machine types (Resolve-VisibleWindowExclusions); the base ships none.
		# Kill-All -Everything closes these too, except the names in KillAll.EverythingExclusions.
		VisibleWindowExclusions  = @(
			"WindowsTerminal"
			"Docker Desktop"
			"PowerToys"
			"PowerToys.FancyZones"
			"PowerToys.Settings"
		)

		# Browser Configuration
		# Maps browser names to their executable paths and command-line arguments
		# Used by Open-Browser to support multiple browsers, and by Resolve-LayoutTokens to
		# expand the "Browser" token in window-layout files to every browser listed here
		#
		# TabAware = $true makes Open-Browser and the workspace layout read every tab of the
		# browser's windows (UI Automation) instead of only the window title, which shows just the
		# active tab: a group already open is found even behind another tab, a partial group gets
		# its missing tabs opened in its window, its tabs are put first in config order, and the
		# tab a layout entry's WindowTitle names is made active. Off ($false) keeps the title
		# check. NewTabArg is the argument that opens a URL as a new tab of the last active window
		# (empty: the URL alone does that). Checked with Firefox, Chrome and Edge.
		Browsers                 = @{
			Firefox = @{
				Exe          = "C:\Program Files\Mozilla Firefox\firefox.exe"
				PrivateArg   = "-private-window"
				NewWindowArg = "-new-window"
				NewTabArg    = "-new-tab"
				TabAware     = $false
			}
			Chrome  = @{
				Exe          = "C:\Program Files\Google\Chrome\Application\chrome.exe"
				PrivateArg   = "--incognito"
				NewWindowArg = "--new-window"
				NewTabArg    = ""
				TabAware     = $false
			}
			Edge    = @{
				Exe          = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
				PrivateArg   = "-inprivate"
				NewWindowArg = "--new-window"
				NewTabArg    = ""
				TabAware     = $false
			}
			# For Brave to work with Open-Browser as expected, check Settings > On startup > New tab page option
			Brave   = @{
				Exe          = "{User}\AppData\Local\BraveSoftware\Brave-Browser\Application\brave.exe"
				PrivateArg   = "--incognito"
				NewWindowArg = "--new-window"
				NewTabArg    = ""
				TabAware     = $false
			}
		}

		# Ships empty - Open-Browser and the workspace/project browser actions warn and
		# return until you pick one. Set it in Configuration.local.psd1, e.g.
		# DefaultBrowser = "Firefox" (any key from Browsers above).
		DefaultBrowser           = ""

		# GitHub repository URLs. Base is combined with each path below to form a clone
		# URL, e.g. "https://github.com" + "/YourUsername/WinuX.git". List YOUR repositories
		# here, then reference them in RepositoryGroups (see the
		# "Add a new repository" guide in the docs).
		GitHub                   = @{
			Base    = "https://github.com"
			Private = @{
				# The WinuX repository itself - the worked example. List YOUR repositories here
				# as "<Name>" = "/<owner>/<repo>.git". A fork renames this to its own repo name.
				WinuX = "/YourUsername/WinuX.git"
				# Add your own repositories here, for example:
				# ExampleProject = "/YourUsername/ExampleProject.git"
			}
		}
	}

	# ==========================================================================
	# WSL Configuration
	# ==========================================================================
	# Ships empty - WSL provisioning (Configure-WSL, Initialize-WSLEnvironment,
	# Configure-WSLSSH), Open-WSLTab, and WSL symlinks all no-op until a
	# distribution is configured. Opt in via Configuration.local.psd1, e.g.
	# DefaultWSLDistribution = "Ubuntu".
	DefaultWSLDistribution        = ""

	# Optional WSL account username (lowercase). When set, Configure-WSL creates the
	# account non-interactively on first installation and makes it the distribution's
	# default user via /etc/wsl.conf; only the sudo password is still prompted -
	# passwords never live in configuration. Ships empty - the distribution's
	# interactive first-launch account setup runs instead. Opt in via
	# Configuration.local.psd1, e.g. DefaultWSLUsername = "alice".
	DefaultWSLUsername            = ""

	# ==========================================================================
	# Wake-on-LAN Configuration
	# ==========================================================================
	# Wake-on-LAN machine configurations. Used by Send-WakeOnLan and Test-MachineOnline.
	#
	# An ordered list of machines: one single-key hashtable per machine, the key being the
	# machine name (quote names that contain spaces, e.g. "Backup Server"). The menu
	# follows this order, and Send-WakeOnLan appends its own "All" and "None" options - they
	# are not machines, so they are not configured here.
	#
	# The optional 'Address' (IP or hostname) makes Wake-on-LAN reliable: Send-WakeOnLan
	# pings it to skip machines that are already on, and to confirm a machine actually
	# woke up after the packet is sent. Leave it as "" for fire-and-forget (no checks).
	#
	# Example:
	#   WakeOnLanConfig = @(
	#       @{ Server = @{
	#               MacAddress                     = "AA-BB-CC-DD-EE-FF"
	#               SubNetSpecificBroadcastAddress = "192.168.1.255"
	#               Address                        = "192.168.1.10"
	#               Port                           = 9
	#           }
	#       }
	#   )
	#   DefaultWakeOnLanMachine = "Server"
	# ==========================================================================
	# Both ship empty - Send-WakeOnLan and Test-MachineOnline no-op until you
	# configure your machines (see the example block above) in Configuration.local.psd1.
	WakeOnLanConfig               = @()

	DefaultWakeOnLanMachine       = ""

	# ==========================================================================
	# PSReadLine (Interactive Shell Options)
	# ==========================================================================
	# Every editing, history and prediction option the profile applies to PSReadLine,
	# in one place. Consumed by Initialize-PSReadLine (System module), which the
	# profile calls on every interactive shell start - BEFORE Initialize-OhMyPosh,
	# because EditMode installs a whole key map and would reset a theme's Enter binding.
	#
	# Every key is optional. $null (or a missing key) means "do not touch it" and
	# PSReadLine keeps its own default. The base ships the framework behaviour the
	# profile always had (Windows edit mode, prefix-search arrows, history predictions
	# in a list) and leaves the history limits alone; a fork raises them in
	# Configuration.local.psd1:
	#
	#   PSReadLine = @{ MaximumHistoryCount = 32767 }
	#
	# MaximumHistoryCount sets BOTH the PSReadLine recall cap (arrow keys, Ctrl+R) and
	# the session $MaximumHistoryCount (Get-History), the latter clamped to its 32767
	# ceiling. PSReadLine never trims its history file; this is what is recallable,
	# not what is stored. HistoryNoDuplicates hides repeated commands during recall
	# only - every invocation is still written to the file. HistorySavePath accepts
	# %ENV% variables. KeyHandlers merges per key: a fork adds a binding by adding a
	# key and drops a base binding by setting that key to $null. Colors sets the
	# prediction list, each a colour name, 0-255 or #RRGGBB:
	#
	#   PSReadLine = @{ Colors = @{ ListPrediction = "#1E90FF"; ListPredictionSelected = 238; Emphasis = "red" } }
	#
	# ListPrediction colours only a row's > and its source name, not the command.
	# ==========================================================================
	PSReadLine                    = @{
		Colors              = $null
		EditMode            = "Windows"
		KeyHandlers         = @{
			UpArrow   = "HistorySearchBackward"
			DownArrow = "HistorySearchForward"
		}
		MaximumHistoryCount = $null
		HistorySavePath     = $null
		HistoryNoDuplicates = $true
		PredictionSource    = "History"
		PredictionViewStyle = "ListView"
	}

	# ==========================================================================
	# Terminal Greeting (startup and the `c` alias)
	# ==========================================================================
	# What a shell greets you with, and what `c` (Show-TerminalGreeting, System
	# module) redraws. Three steps, each its own function and each switchable on
	# its own:
	#
	#   Clear      Clear-Host.                                   Ships on.
	#   Fastfetch  The fastfetch system info panel, font-fitted.  Ships on.
	#   Onefetch   The onefetch repository panel.                 Ships OFF.
	#
	# Onefetch is opt-in: it is only meaningful inside a git repository, and not
	# every machine has the binary. Turned on, it is still skipped silently
	# outside a repository, so there is no directory where the greeting errors.
	# Every step skips itself silently when its binary is missing; a verbose log
	# (Set-LogLevel Verbose { c }) says why.
	#
	#   Clear.Enabled              Whether the screen is cleared.
	#   Fastfetch.Enabled          Whether the system info panel is shown.
	#   Onefetch.Enabled           Whether the repository panel is shown.
	#   Onefetch.IncludeInAutoFit  Whether onefetch's height counts towards the
	#                              font fit, so both panels are fitted together.
	#                              Off fits fastfetch alone, and onefetch then
	#                              scrolls the top of the panel away when the two
	#                              do not both fit.
	#   Onefetch.InProjectTerminals  Whether Open-ProjectTerminals appends
	#                              Invoke-Onefetch to each project tab. The greeting
	#                              cannot cover those tabs - a tab runs its profile
	#                              BEFORE the Set-Location that moves it into the
	#                              repository - so the append is the only way they
	#                              get the panel. -InvokeOnefetch wins per call.
	#   Onefetch.Arguments         Extra arguments for the onefetch binary, for
	#                              example @("--no-art") or @("--no-merges"). This
	#                              is onefetch's ONLY configuration surface: it
	#                              has no config file, so unlike fastfetch there
	#                              is nothing to symlink and this array is where
	#                              its whole appearance lives.
	#   Onefetch.Style             What the command line cannot say, rewritten in
	#                              onefetch's output afterwards by
	#                              Format-OnefetchPanel. Ships off, so the panel
	#                              is onefetch's own unless a fork asks otherwise.
	#     Style.Enabled            Whether the panel is restyled at all.
	#     Style.Separator          Replaces the hardcoded ":" after each field
	#                              name, which no onefetch flag can - in
	#                              --text-colors "colon" is a COLOR slot, not a
	#                              string. " -> " reads like a fastfetch
	#                              separator. "" keeps the colon.
	#     Style.Colors             Maps an ANSI index onefetch was told to use
	#                              onto the SGR parameters to paint it with
	#                              instead. The only route to a true color:
	#                              --text-colors takes 0-15 and rejects anything
	#                              above, so "38;2;30;144;255" cannot be passed
	#                              to the binary at all. For example, to turn the
	#                              bright blue of `--text-colors 12 ...` into
	#                              exact dodger blue and its red into neon red:
	#                                Colors = @{
	#                                    "12" = "38;2;30;144;255"
	#                                    "9"  = "38;2;255;0;0"
	#                                }
	#                              Applied by the global `onefetch` wrapper in
	#                              the all-hosts profile, so it needs
	#                              PathTemplates.SymbolicLinks.PowerShell.AllHostsProfile
	#                              linked - and a terminal that renders a true
	#                              color, which is the same guard the fastfetch
	#                              image logo sits behind.
	#
	# Fastfetch.AutoFit is how the panel is fitted into the Windows Terminal
	# window. The function resets the font to the profile default, then presses
	# Ctrl+Minus one step at a time - waiting for the terminal to reflow after
	# each - until the panel fits, MaxShrinkSteps steps have been taken, or the
	# terminal stops shrinking (its minimum font). Nothing here is per machine:
	# the fit is measured against the live window on every call, so a small
	# laptop display or a high DPI scale needs no value of its own.
	#
	#   Enabled                   Whether the font is fitted at all. Off shows
	#                             the panel at whatever font the tab is on.
	#   MaxShrinkSteps            Ctrl+Minus steps allowed below the default font
	#                             (0-50). 0 resets and never shrinks.
	#   ReflowTimeoutMilliseconds How long to wait for the window to change after
	#                             a keystroke before assuming it will not. Any
	#                             positive integer, no upper bound - this is the
	#                             knob to tweak and test per terminal and machine.
	#                             Too short and a shrink step reads the old size
	#                             before the terminal has reflowed and the loop
	#                             stops early ("cannot shrink further" in the
	#                             verbose log); the reset wait runs to this value
	#                             when the font is already at the default.
	#   PromptReserve             Rows kept free below the panel for the prompt
	#                             (0-20).
	#
	# Resolved by Resolve-TerminalGreetingSettings; an explicit parameter on the
	# call beats these values for that one call. A value outside its range, or
	# not an integer, is reported with a warning and the built-in default (the
	# value shipped here) is used for that key. $null means "use the default"
	# silently, and a missing TerminalGreeting section behaves exactly like the
	# values below.
	# ==========================================================================
	TerminalGreeting              = @{
		Clear     = @{
			Enabled = $true
		}
		Fastfetch = @{
			Enabled = $true
			AutoFit = @{
				Enabled                   = $true
				MaxShrinkSteps            = 10
				ReflowTimeoutMilliseconds = 10
				PromptReserve             = 1
			}
		}
		Onefetch  = @{
			Enabled            = $false
			IncludeInAutoFit   = $true
			InProjectTerminals = $true
			Arguments          = @()
			Style              = @{
				Enabled   = $false
				Separator = ""
				Colors    = @{}
			}
		}
	}

	# ==========================================================================
	# Base Paths Per Machine Type
	# ==========================================================================
	# Defines root directories for each machine type. These paths are used to
	# expand {Dev} and {User} placeholders throughout the configuration.
	#
	# Example:
	#   PC     = @{ Dev = "E:\Development";              User = "C:\Users\John" }
	#   Laptop = @{ Dev = "C:\Users\John\Projects";      User = "C:\Users\John" }
	#   Work   = @{ Dev = "D:\Work\Development";         User = "C:\Users\John" }
	#
	# The Expand-ConfigPaths function replaces {Dev} with the Dev path and
	# {User} with the User path for the current machine type.
	# ==========================================================================
	BasePaths                     = @{
		# Per-machine root dirs. Placeholders for the public template; your real paths are
		# written here at first run (see Initialize-Configuration) from your install input.
		Test    = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
		Machine = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
	}

	# ==========================================================================
	# Common Path Templates
	# ==========================================================================
	# Path templates use placeholders that are expanded at runtime:
	#   {Dev}         - Replaced with BasePaths.Dev for the machine type
	#   {User}        - Replaced with BasePaths.User for the machine type
	#   {MachineType} - Replaced with the machine type (Test, Machine)
	#
	# Example:
	#   Development = "{Dev}"
	#   Projects.MyApp.Root = "{Dev}\MyApp"
	#   SymbolicLinks.Profile.Target = "{Dev}\WinuX\profile_{MachineType}.ps1"
	#
	# The Expand-ConfigPaths function processes these templates to create
	# machine-specific paths.
	# ==========================================================================
	PathTemplates                 = @{
		# Personal path templates ship empty - the functions that consume them warn and
		# return until you set them in Configuration.local.psd1, e.g.:
		#   ObsidianDirectory       = "{Dev}\Obsidian"
		#   Manuals                 = @{ ExampleManual = "{User}\Documents\Manuals\ExampleManual.pdf" }
		ObsidianDirectory       = ""
		# Machine-local destination for the generated taskbar layout XML (the StartLayoutFile the
		# Explorer Group Policy points at). Written directly by Configure-Taskbar / Unpin-TaskbarApps;
		# never versioned in the repo. Each machine keeps its own copy under C:\ProgramData.
		TaskbarLayoutFile       = "C:\ProgramData\provisioning\taskbar_layout.xml"
		DockerDirectory         = "{RepoRoot}\Docker"

		NuGetConfig             = @{
			SourcePath      = "{RepoRoot}\NuGet\nuget.config"
			DestinationPath = "{AppData}\NuGet\nuget.config"
		}

		# The user npmrc Configure-NpmConfig writes the registry tokens of NpmRegistries into.
		NpmConfig               = "{User}\.npmrc"

		# Projects Configuration
		# Defines paths for each project. These are used by multiple functions:
		# - Open-VSCode (via VSCodeProjects)
		# - Open-VisualStudio (via VisualStudioSolutions)
		# - Open-ProjectTerminals (via ProjectTerminals)
		# - Run-Project (via RunnableProjectMappings)
		# - Update-Repositories (via RepositoryGroups)
		#
		# Common keys:
		# - Root: Main project directory
		# - Solution: .sln file path for Visual Studio
		# - Api: Backend API directory
		# - Ui: Frontend UI directory
		# - Backend: Backend root (alternative to Api for some projects)
		Projects                = @{
			# This repository itself. The engine references it by the name-neutral key "Self"
			# (resolved to the real repo root via {RepoRoot}); its display name is "WinuX",
			# used in GitHub.Private, VSCodeProjects, ProjectTerminals and RepositoryGroups.
			Self           = @{
				Root             = "{RepoRoot}"
				Docs             = "{RepoRoot}\docs"
				Modules          = "{RepoRoot}\Windows\PowerShell\Modules"
				Wallpapers       = "{RepoRoot}\Wallpapers"
				Layouts          = "{RepoRoot}\Windows\PowerShell\Modules\Window\Layouts"
				# Folder holding *.code-workspace files for the -VSCodeWorkspace override
				# (Open-VSCodeWorkspace / Open-Workspace). See DefaultVSCodeWorkspaces below.
				VSCodeWorkspaces = "{RepoRoot}\VSCode\Workspaces"
			}
			# A worked example of a multi-part project (backend + UI). Replace it with your
			# own projects, or add more entries following the same shape. Keys like Root,
			# Solution, Api, Backend and Ui are consumed by VSCodeProjects,
			# VisualStudioSolutions, ProjectTerminals, ProjectActions and RunnableProjectMappings.
			ExampleProject = @{
				Root     = "{Dev}\ExampleProject"
				Solution = "{Dev}\ExampleProject\ExampleProject.sln"
				Api      = "{Dev}\ExampleProject\src\Api"
				Ui       = "{Dev}\ExampleProject-UI"
			}
		}

		# Symbolic Links Configuration
		# Defines source → target mappings for symbolic links.
		# Used by SymbolicLinkMaker to create links during bootstrap.
		#
		# HOW SYMBOLIC LINKS WORK:
		# - Path: Location where the symlink will be created (on your system)
		# - Target: What the symlink points to (file in WinuX repository)
		# - Result: Changes to the original file in WinuX are reflected everywhere
		#
		# HOW TO ADD A SYMBOLIC LINK:
		# 1. Add entry here with Path and Target
		# 2. Run Bootstrap or SymbolicLinkMaker to create the links
		# 3. For nested links, use hashtable nesting:
		#    PowerToys = @{
		#        Settings = @{ Path = "..."; Target = "..." }
		#        Layouts  = @{ Path = "..."; Target = "..." }
		#    }
		#
		# Example:
		#   Git = @{
		#       Path   = "{User}\.gitconfig"              # Created here (symlink)
		#       Target = "{RepoRoot}\Git\.gitconfig"  # Points to this (real file)
		#   }
		# The base ships FRAMEWORK links only:
		# - PowerShell.Profile is what persists WinuX into new shells (without it the
		#   install is session-only - nothing else wires the profile).
		# - PowerShell.Configuration exposes this file next to the profile.
		# - The PowerToys FancyZones trio backs the window/workspace layout machinery.
		# Everything else is opt-in: copy an example below into Configuration.local.psd1
		# once its target exists in your fork (SymbolicLinkMaker skips missing targets
		# with a warning, so a dangling entry is harmless but noisy).
		SymbolicLinks           = @{
			PowerShell = @{
				Profile       = @{
					Path   = "{User}\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
					Target = "{RepoRoot}\Windows\PowerShell\Microsoft.PowerShell_profile.ps1"
				}
				Configuration = @{
					Path   = "{User}\Documents\PowerShell\Configuration.psd1"
					Target = "{RepoRoot}\Windows\PowerShell\Configuration.psd1"
				}
			}
			PowerToys  = @{
				Settings      = @{
					Path   = "{User}\AppData\Local\Microsoft\PowerToys\FancyZones\settings.json"
					Target = "{RepoRoot}\Windows\FancyZones\settings.json"
				}
				CustomLayouts = @{
					Path   = "{User}\AppData\Local\Microsoft\PowerToys\FancyZones\custom-layouts.json"
					Target = "{RepoRoot}\Windows\FancyZones\custom-layouts.json"
				}
				LayoutHotkeys = @{
					Path   = "{User}\AppData\Local\Microsoft\PowerToys\FancyZones\layout-hotkeys.json"
					Target = "{RepoRoot}\Windows\FancyZones\layout-hotkeys.json"
				}
			}
			# Opt-in examples for the payloads WinuX ships - add the ones you use to
			# Configuration.local.psd1:
			#   PowerShell.AllHostsProfile (nest it inside the PowerShell entry above) = @{
			#       Path   = "{User}\Documents\PowerShell\profile.ps1"
			#       Target = "{RepoRoot}\Windows\PowerShell\profile.ps1"
			#   }
			#   Loads BEFORE the host profile and carries the fastfetch image logo; inert until
			#   Universal.FastFetchImageLogo is set.
			#   Git = @{
			#       Path   = "{User}\.gitconfig"
			#       Target = "{RepoRoot}\Git\.gitconfig"
			#   }
			#   FastFetch = @{
			#       Configuration = @{
			#           Path   = "{User}\.config\fastfetch\config.jsonc"
			#           Target = "{RepoRoot}\FastFetch\Windows\config_{MachineType}.jsonc"
			#       }
			#       Logo          = @{
			#           Path   = "{User}\.config\fastfetch\FastFetchLogo_{MachineType}.txt"
			#           Target = "{RepoRoot}\FastFetch\Windows\FastFetchLogo_{MachineType}.txt"
			#       }
			#   }
			#   CondaFastFetch = @{
			#       Configuration = @{
			#           Path   = "{User}\.config\fastfetch\config_Conda.jsonc"
			#           Target = "{RepoRoot}\FastFetch\Windows\Conda\config_Conda_{MachineType}.jsonc"
			#       }
			#       Logo          = @{
			#           Path   = "{User}\.config\fastfetch\FastFetchLogo_Conda.txt"
			#           Target = "{RepoRoot}\FastFetch\Windows\Conda\FastFetchLogo_Conda.txt"
			#       }
			#   }
			#   OhMyPosh = @{
			#       Path   = "{User}\.config\oh-my-posh\WinuX.omp.json"
			#       Target = "{RepoRoot}\Oh-My-Posh\WinuX_{MachineType}.omp.json"
			#   }
			#   WindowsTerminal = @{
			#       Settings  = @{
			#           Path   = "{User}\AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
			#           Target = "{RepoRoot}\Windows\WindowsTerminal\settings_{MachineType}.json"
			#       }
			#       CondaLogo = @{
			#           Path   = "{User}\AppData\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\CondaLogo.png"
			#           Target = "{RepoRoot}\Windows\WindowsTerminal\CondaLogo.png"
			#       }
			#   }
			#   LazyGit = @{
			#       Path   = "{User}\AppData\Local\lazygit\config.yml"
			#       Target = "{RepoRoot}\LazyGit\config.yml"
			#   }
			#   LazyDocker = @{
			#       Path   = "{AppData}\lazydocker\config.yml"
			#       Target = "{RepoRoot}\LazyDocker\config.yml"
			#   }
			# SSH config symlinking is a natural fit for WinuX, but no example ssh/config
			# ships in the public repo (it would expose private hosts). To manage your own,
			# add an entry pointing at a config file you keep in your fork, e.g.:
			#   SSH = @{ Path = "{User}\.ssh\config"; Target = "{RepoRoot}\.ssh\config" }
			# No taskbar symlink: the layout is generated per-machine and written straight to its
			# machine-local path (PathTemplates.TaskbarLayoutFile) by Configure-Taskbar /
			# Unpin-TaskbarApps, so there is nothing in the repo to link to.
			# Example - Obsidian vault settings (payload not shipped by the template):
			#   Obsidian = @{
			#       Path   = "{Dev}\Obsidian\.obsidian"
			#       Target = "{RepoRoot}\Obsidian\.obsidian"
			#   }
			# Example - TranslucentTB settings (payload not shipped by the template):
			#   TranslucentTB = @{
			#       Settings = @{
			#           Path   = "{User}\AppData\Local\Packages\28017CharlesMilette.TranslucentTB_v826wp6bftszj\RoamingState\settings.json"
			#           Target = "{RepoRoot}\Windows\TranslucentTB\settings.json"
			#       }
			#   }
		}
	}

	# ==========================================================================
	# AI Artifacts (see docs/winux/ai/artifacts.md)
	# ==========================================================================
	# → Consumers: Deploy-AiArtifacts, Update-AiArtifacts, List-AiArtifacts (through
	#   Resolve-AiArtifactsConfig)
	#
	# The skills, mods, rules, prompts and agents Deploy-AiArtifacts (opt in via
	# BootstrapConfig.Steps.AiArtifacts) links into the AI apps of AiHarnesses below. They live
	# under Root, kind first: <Root>\<Kind>\<source>\<item>, Kind one of Skills, Mods, Rules,
	# Prompts, Agents. A source folder is `own` (your own items, read first, so it wins a name
	# clash, with a warning), `winux` (the skills WinuX ships), `example` (the example rules) or
	# a Sources entry (vendored by Update-AiArtifacts); any other folder is not read. Only
	# {RepoRoot}, {User} and {AppData} expand here.
	#
	# Root    : the artifacts root
	# Sources : one entry per vendored upstream; Update-AiArtifacts copies it into
	#           <Root>\<Kind>\<name>\:
	#             Repository  owner/name on GitHub
	#             Ref         branch, tag or commit to pin (default main)
	#             Skills, Mods, Rules, Prompts, Agents
	#                         the upstream folders holding items of that kind, "." for the
	#                         repository root (no kind key: Skills = @("skills"))
	#             Exclude     items not to vendor
	#             SkipPaths   top-level entries of an item not to copy (default .git, .github,
	#                         tests, design, docs)
	# Exclude : items not to deploy, "skills/tdd" (every source) or "rules/example/CoreAiRules"
	#           (one source); an entry may be @{ Item = "skills/tdd"; Machine = "Work" }
	# Use     : per kind, the item a File destination takes (the rules linked as
	#           ~\.claude\CLAUDE.md, ~\.codex\AGENTS.md, ...); without one such a destination
	#           links nothing. A value may be per machine type: @{ Default = "A"; Work = "B" }
	# Deploy  : per machine type, the AiHarnesses entries it deploys into; Default covers any
	#           machine type not listed (none: nothing is deployed)
	# Checkouts : one entry per local repository whose items are linked straight from its
	#           working tree (never copied, no UPSTREAM.md); read right after `own`:
	#             Path        the repository folder ({Dev}, {User}, {RepoRoot} expand)
	#             Skills, Mods, Rules, Prompts, Agents
	#                         its folders holding items of that kind (no kind key:
	#                         Skills = @("skills"))
	# Manifests : one entry per manifest file (tab-separated: name, kind, scope, source, ref,
	#           path, install - docs/winux/ai/artifacts.md#manifest-sources) whose pinned rows are
	#           cloned once into %LOCALAPPDATA%\WinuX\ai-manifests\<owner>\<repo>\<ref>\ and
	#           linked from there; read last. @{ Path = "..." }
	# With an AI profile (AiProfiles below) its Rules, Deploy, Include and Exclude win over or
	# join Use.Rules, Deploy and Exclude here.
	#
	# Ships deploying nothing - a fork turns harnesses on in Configuration.local.psd1, e.g.:
	#   AiArtifacts = @{
	#       Sources = @{
	#           mattpocock = @{ Repository = "OWNER/skills"; Skills = @("skills/engineering") }
	#       }
	#       Checkouts = @{ my-skills = @{ Path = "{Dev}\MySkills"; Skills = @("skills") } }
	#       Manifests = @{ my-skills = @{ Path = "{Dev}\MySkills\third-party\manifest.tsv" } }
	#       Exclude = @("rules/example/CoreAiRules")
	#       Deploy  = @{ Default = @("claude-code", "codex"); Work = @("claude-code") }
	#   }
	AiArtifacts                   = @{
		Root      = "{RepoRoot}\AI"
		Sources   = @{}
		Checkouts = @{}
		Manifests = @{}
		Exclude   = @()
		Use       = @{
			Rules = "CoreAiRules"
		}
		Deploy    = @{
			Default = @()
		}
	}

	# ==========================================================================
	# AI Profiles (see docs/winux/ai/profiles.md)
	# ==========================================================================
	# → Consumers: Resolve-AiProfile, and through it Deploy-AiArtifacts, Deploy-AiMcpServers,
	#   Deploy-AiMarketplaces, List-AiArtifacts, Test-AiProfile, Initialize-AiProfile,
	#   Switch-AiProfile
	#
	# One AI profile per machine: which rules, which Plan the managed settings pin, which apps,
	# artifacts, MCP servers and marketplaces, whether unattended runs are allowed, and which
	# repositories it owns. Picked once per command: the WINUX_AI_PROFILE environment variable,
	# then the profile Switch-AiProfile set on this machine, then this host's Hosts entry, then
	# Default. With no profile (the base) profiles are off and every AI function behaves as
	# before, scoped by machine type.
	#
	# Hosts        : hostname -> profile name
	# Default      : the profile of a host Hosts does not name
	# Profiles     : one entry per profile:
	#     Rules        the rules item (AI/Rules/<source>/<item>); wins over AiArtifacts.Use.Rules
	#     Plan         @{ Name = "Max"; OrgUuid = "<uuid>" } or an array of them; the deployed
	#                  managed settings pin it through forceLoginOrgUUID
	#     Deploy       the AiHarnesses it deploys into; wins over AiArtifacts.Deploy
	#     Include      artifacts it takes, "skills/tdd" or "skills/<source>/*": a kind named here
	#                  deploys only the matching items (empty: everything)
	#     Exclude      artifacts it leaves out, added to AiArtifacts.Exclude
	#     McpServers   the AiMcpServers.Servers it registers (left out: all; @(): none)
	#     Marketplaces the AiMarketplaces.Marketplaces it registers (left out: all; @(): none)
	#     Unattended   $true when unattended agent runs are allowed on its machines
	#     Owns         origin patterns of the repositories it owns ("github.com/my-org/*")
	#     Autonomous   origin patterns of its repositories agents may work on unattended; a
	#                  synonym of Policies.autonomous
	#     Policies     the repository policy: level -> origin patterns, the levels being
	#                  autonomous (also merge a PR whose CI checks all passed), branch (commit,
	#                  push a feature branch, open PRs), draft (draft PRs only), edit (file
	#                  edits outside .git, no shell, so no git), readonly (no shell, no file
	#                  edits) and blocked (no work at all). Where patterns of
	#                  several levels match a repository, the least trusting one wins
	#     DefaultPolicy the level of a repository no pattern matches (default "branch")
	#     MergeWithoutChecks  origin patterns of autonomous repositories that may merge a PR
	#                  with no CI check reported (left out: a merge needs passing checks)
	#     EnvVars      environment variable names its tools need (Initialize-AiProfile checks
	#                  they are set; values never go in the repository)
	# Shared       : origin patterns every profile may work on
	# DefaultOwner : the profile owning a repository no pattern matches (empty: Default)
	# Patterns match the origin remote as host/owner/name, lowercase, no scheme, no user, no .git.
	#
	# Ships with no profile - a fork defines them in Configuration.local.psd1, e.g.:
	#   AiProfiles = @{
	#       Hosts    = @{ "WORKSTATION-01" = "Work" }
	#       Default  = "Personal"
	#       Profiles = @{
	#           Personal = @{ Rules = "MyRules"; Plan = @{ Name = "Max"; OrgUuid = "00000000-0000-0000-0000-000000000000" }
	#                         Unattended = $true; Policies = @{ autonomous = @("github.com/MyUser/MyProject") } }
	#           Work     = @{ Rules = "MyWorkRules"; Plan = @{ Name = "Team"; OrgUuid = "11111111-1111-1111-1111-111111111111" }
	#                         McpServers = @(); Owns = @("github.com/my-org/*"); DefaultPolicy = "readonly" }
	#       }
	#       Shared   = @("github.com/MyUser/MyFork")
	#   }
	AiProfiles                    = @{
		Hosts        = @{}
		Default      = ""
		Profiles     = @{}
		Shared       = @()
		DefaultOwner = ""
	}

	# ==========================================================================
	# AI Harnesses (see docs/winux/ai/artifacts.md)
	# ==========================================================================
	# → Consumers: Deploy-AiArtifacts, List-AiArtifacts (through Resolve-AiArtifactsConfig)
	#
	# The apps Deploy-AiArtifacts can deploy into. The catalogue is inactive: AiArtifacts.Deploy
	# turns a harness on. A fork defines another app with an entry of its own (a same-named
	# entry deep-merges, so Destinations, an array, replaces the base list wholesale).
	#
	# Per harness:
	#   WSL           $true: every destination under {User} has a WSL twin under
	#                 /home/<DefaultWSLUsername>, deployed in one `wsl` call per destination
	#                 (none without a WSL distribution or DefaultWSLUsername)
	#   Destinations  one entry per destination:
	#     Kind        Skills, Mods, Rules, Prompts or Agents
	#     Placement   Each: Path is a folder, one link per item; Copy: the same, copied (for an
	#                 app that does not follow links); File: Path is one file, linked to the
	#                 item AiArtifacts.Use names
	#     Files       what to take from an item folder, the first one the item has: "." is the
	#                 folder itself (linked as <item>), a file name is that file (linked as
	#                 <item> plus the file's extension: claude.md as <item>.md); an item with
	#                 none of them is left out of this destination
	#     Hooks       built-in steps: claude-plugin-dirs lists the links in
	#                 env.CLAUDE_CODE_PLUGIN_DIRS of the Claude Code settings.json and validates
	#                 them with `claude plugin validate`; managed-settings makes the WSL twin as
	#                 root (a root-owned path)
	#     Path        the Windows destination
	#     WSLPath     the WSL twin, when it is not derived from a {User} path
	#     Machine     optional machine scope ("PC/Work"); absent = every machine type
	#
	# A destination two harnesses name ({User}\.agents\skills) is filled once. T3 Code has no
	# entry: it drives the agents installed on the machine, which read their own folders.
	AiHarnesses                   = @{
		"claude-code" = @{
			WSL          = $true
			Destinations = @(
				@{ Kind = "Skills"; Placement = "Each"; Files = @("."); Path = "{User}\.claude\skills" }
				@{ Kind = "Mods"; Placement = "Each"; Files = @("."); Hooks = @("claude-plugin-dirs"); Path = "{User}\.claude\mods" }
				@{ Kind = "Rules"; Placement = "File"; Files = @("RULES.md"); Path = "{User}\.claude\CLAUDE.md" }
				@{ Kind = "Rules"; Placement = "File"; Files = @("managed-settings.json"); Hooks = @("managed-settings"); Path = "C:\Program Files\ClaudeCode\managed-settings.json"; WSLPath = "/etc/claude-code/managed-settings.json" }
				@{ Kind = "Prompts"; Placement = "Each"; Files = @("claude.md", "PROMPT.md"); Path = "{User}\.claude\commands" }
				@{ Kind = "Agents"; Placement = "Each"; Files = @("claude.md", "AGENT.md"); Path = "{User}\.claude\agents" }
			)
		}
		codex         = @{
			WSL          = $true
			Destinations = @(
				@{ Kind = "Skills"; Placement = "Each"; Files = @("."); Path = "{User}\.agents\skills" }
				@{ Kind = "Rules"; Placement = "File"; Files = @("RULES.md"); Path = "{User}\.codex\AGENTS.md" }
				@{ Kind = "Prompts"; Placement = "Each"; Files = @("codex.md", "PROMPT.md"); Path = "{User}\.codex\prompts" }
				@{ Kind = "Agents"; Placement = "Each"; Files = @("codex.toml"); Path = "{User}\.codex\agents" }
			)
		}
		"gemini-cli"  = @{
			WSL          = $true
			Destinations = @(
				@{ Kind = "Skills"; Placement = "Each"; Files = @("."); Path = "{User}\.agents\skills" }
				@{ Kind = "Rules"; Placement = "File"; Files = @("RULES.md"); Path = "{User}\.gemini\GEMINI.md" }
				@{ Kind = "Prompts"; Placement = "Each"; Files = @("gemini.toml"); Path = "{User}\.gemini\commands" }
				@{ Kind = "Agents"; Placement = "Each"; Files = @("gemini.md", "AGENT.md"); Path = "{User}\.gemini\agents" }
			)
		}
		copilot       = @{
			WSL          = $true
			Destinations = @(
				@{ Kind = "Skills"; Placement = "Each"; Files = @("."); Path = "{User}\.agents\skills" }
				@{ Kind = "Rules"; Placement = "File"; Files = @("copilot.md", "RULES.md"); Path = "{User}\.copilot\copilot-instructions.md" }
				@{ Kind = "Agents"; Placement = "Each"; Files = @("copilot.agent.md"); Path = "{User}\.copilot\agents" }
			)
		}
	}

	# ==========================================================================
	# AI Marketplaces (see docs/winux/ai/mods.md)
	# ==========================================================================
	# Claude Code plugins published through a plugin marketplace (a repository carrying
	# .claude-plugin\marketplace.json) are installed per machine with `claude plugin install
	# <plugin>@<marketplace>` and kept updated by Claude Code itself. Deploy-AiMarketplaces (opt
	# in via BootstrapConfig.Steps.AiMarketplaces) registers every marketplace named here in the
	# user's ~\.claude\settings.json (extraKnownMarketplaces, every other setting kept), writes
	# the variables its plugins need into that file's env block (Claude Code reads its own
	# environment from there in every session), writes the plugins' options beneath
	# pluginConfigs.<plugin>@<marketplace>, and, when the CLI is on PATH, adds the marketplaces
	# it does not know yet and installs the listed plugins. The same plugin loaded from a folder
	# (an AiArtifacts mod) and installed from a marketplace would run twice: give each plugin
	# one path. Marketplaces are not an artifact kind: their plugins install through the CLI.
	# Ships with no marketplaces - Deploy-AiMarketplaces no-ops until a fork adds one in
	# Configuration.local.psd1, e.g.:
	#   Marketplaces = @{
	#       "my-marketplace" = @{
	#           Repository = "MyOrg/MyMarketplace"   # owner/name on GitHub; the marketplace is named by the key
	#           Plugins    = @("my-plugin")          # installed as <plugin>@<key>
	#           Env        = @{ CLAUDE_CODE_ENABLE_FUNCTION_HOOKS = "1" }   # written to env.<name>; strings
	#       }
	#   }
	#   PluginConfigs = @{
	#       "my-plugin" = @{ options = @{ theme = "dark" } }   # written beneath pluginConfigs.my-plugin@my-marketplace
	#   }
	# PluginConfigs is what every machine seeds. MachinePluginConfigs (ships empty) holds the
	# differences per machine type (Resolve-AiPluginConfigs): rows keyed by machine scope ("PC",
	# "Laptop/Work", "All"), each shaped like PluginConfigs and merged over it on the machine
	# types it covers, nested hashtables key by key; $null drops an option there, e.g.:
	#   MachinePluginConfigs = @{
	#       "PC" = @{ "my-plugin" = @{ options = @{ theme = "light" } } }
	#   }
	AiMarketplaces                = @{
		Marketplaces         = @{}
		PluginConfigs        = @{}
		MachinePluginConfigs = @{}
	}
	# ==========================================================================
	# AI MCP Servers (see docs/winux/ai/mcp-servers.md)
	# ==========================================================================
	# MCP servers live in each app's own configuration, not in a folder Deploy-AiArtifacts could
	# link: Claude Code keeps them in the user's ~\.claude.json, Codex in ~\.codex\config.toml.
	# Deploy-AiMcpServers (opt in via BootstrapConfig.Steps.AiMcpServers) adds every server named
	# here to the apps Deploy names for this machine type, on Windows and in WSL: to Claude Code at
	# user scope through `claude mcp add --scope user` (a server carried with another definition
	# is removed and added again), and to Codex as its [mcp_servers.<name>] table, every other line
	# of config.toml kept. Servers are added and updated, never removed.
	# Deploy  : the apps, per machine type with a Default fallback (or one array for every type):
	#           "claude-code", "codex".
	# Servers : one entry per server, keyed by its name (letters, digits, - and _). Either
	#           Url (an HTTP server; Transport = "sse" for an SSE one, which Codex cannot read) with
	#           optional Headers and BearerTokenEnvVar, or Command (a stdio server) with optional
	#           Args and Env. Machine = "PC/Work" scopes it to some machine types.
	# Never put a secret here: BearerTokenEnvVar names the environment variable holding the token
	# (Claude Code gets an `Authorization: Bearer ${VAR}` header, Codex bearer_token_env_var). A
	# server that signs in with OAuth needs the sign-in once per machine: /mcp in Claude Code,
	# `codex mcp login <name>` in Codex.
	# Ships with no servers - Deploy-AiMcpServers no-ops until a fork adds one in
	# Configuration.local.psd1, e.g.:
	#   Deploy  = @{ Default = @("claude-code", "codex") }
	#   Servers = @{
	#       "my-remote" = @{ Url = "https://mcp.example.com/mcp" }                     # OAuth sign-in
	#       "my-keyed"  = @{ Url = "https://api.example.com/mcp"; BearerTokenEnvVar = "MY_API_KEY"
	#                        Headers = @{ "X-Project" = "MyProject" } }
	#       "my-local"  = @{ Command = "npx"; Args = @("-y", "my-mcp-server"); Env = @{ LOG_LEVEL = "info" }
	#                        Machine = "PC/Work" }
	#   }
	AiMcpServers                  = @{
		Deploy  = @{}
		Servers = @{}
	}

	# ==========================================================================
	# Machine-Specific Overrides (Only Store Differences!)
	# ==========================================================================
	# Contains paths or settings that differ between machines and cannot be
	# templated with {Dev}/{User} placeholders. Use sparingly.
	#
	# Example:
	#   PC = @{
	#       ObsidianDirectory = "E:\Obsidian"
	#       NotesDirectory    = "E:\Notes"
	#   }
	#   Laptop = @{
	#       ObsidianDirectory = "C:\Users\John\Obsidian"
	#       NotesDirectory    = "C:\Users\John\Documents\Notes"
	#   }
	# ==========================================================================
	MachineOverrides              = @{
		Test    = @{}
		Machine = @{}
	}

	# ==========================================================================
	# Git Configuration
	# ==========================================================================
	# Global Git settings configured during bootstrap by Install-Git function.
	#
	# Example:
	#   UserName        = "JohnDoe"
	#   UserEmail       = "john.doe@example.com"
	#   WingetPackageId = "Git.Git"
	# ==========================================================================
	# UserName/UserEmail are set automatically at first run (see Initialize-Configuration)
	# from your install-time input - they are intentionally left blank here so no personal
	# email is ever committed. Fill them in only in your own private fork if you prefer.
	GitConfig                     = @{
		UserName        = ""
		UserEmail       = ""
		WingetPackageId = "Git.Git"
	}

	# ==========================================================================
	# Git Status Arguments
	# ==========================================================================
	# → Consumer: GitStatus (alias gs)
	# The arguments GitStatus passes to `git status` when it is called with none. One array
	# element per git argument; an empty array runs a plain `git status`. Arguments given on
	# the call (`gs -v -v -u`) replace these entirely. An array replaces wholesale in
	# Configuration.local.psd1, so supply the whole list there.
	#
	# Example (the verbose output GitStatus used before it became configurable):
	#   GitStatusArguments = @('-v', '-v', '-u')
	# ==========================================================================
	GitStatusArguments            = @('--short')

	# ==========================================================================
	# Package Managers Configuration
	# ==========================================================================
	# → Consumers: Resolve-PackageManagers (and through it Bootstrap and Upgrade-All)
	#
	# The opt-in list of package managers WinuX uses. A manager absent from this list is
	# never installed by Bootstrap and never touched by Upgrade-All.
	#
	# Being listed is necessary but not sufficient: Resolve-PackageManagers also drops a
	# listed manager whose effective app list has no entries for the current machine type
	# (overlay included), because installing a package manager that then manages nothing is
	# a download, a PATH entry and a shim directory bought for no apps. So the list and the
	# CSVs cannot drift into that state - emptying an overlay is enough to stop installing
	# its manager.
	#
	# The base ships WinGet alone: it carries the framework apps (PowerShell, Windows
	# Terminal, PowerToys), while ScoopApps.csv and ChocolateyApps.csv ship empty. Add a
	# manager here in Configuration.local.psd1 when your overlay gives it apps, e.g.
	#   PackageManagers = @("WinGet", "Scoop")
	# Valid values: "WinGet", "Scoop", "Chocolatey" (anything else is reported as unknown).
	PackageManagers               = @(
		"WinGet"
	)

	# ==========================================================================
	# External Tools Configuration
	# ==========================================================================
	# A command that needs an external tool does not need that tool in an app list: it
	# checks for it when it is called (Confirm-ExternalTool) and, when the tool is missing,
	# asks whether to install it now. On Yes it is installed and the command carries on.
	#
	# Mode   "Ask"   - offer the install (Enter means No).
	#        "Never" - never offer; a missing tool is reported with its install command.
	# Tools  the catalog: the executable name, and the package id in each package manager
	#        that has one (WinGet, Scoop, Chocolatey). The manager used is the first one in
	#        PackageManagers above that has an id here and is installed on the machine.
	#        An optional Hint replaces the install command shown for a missing tool; an entry
	#        with a Hint and no id is reported, never offered.
	#
	# The catalog lists every external tool a command of this repository calls, so each one
	# can be offered on demand; the base app lists install almost none of them. An entry does
	# nothing until a command asks for its tool with Confirm-ExternalTool.
	#
	# A tool installed this way is the latest version, is never pinned and is added to no app
	# list. A tool you want version-locked or installed by Bootstrap belongs in your app list.
	# With no question possible (redirected input, an unattended run) nothing is installed.
	# → Consumers: Get-ExternalToolSettings, Resolve-ExternalToolPackage, Confirm-ExternalTool
	#
	# Example (Configuration.local.psd1):
	#   ExternalTools = @{
	#       Mode  = "Never"
	#       Tools = @{
	#           'yt-dlp' = @{ Scoop = 'yt-dlp' }                    # merged into the base entry
	#           'mytool' = @{ Hint = 'see https://example.com/mytool' }
	#       }
	#   }
	# ==========================================================================
	ExternalTools                 = @{
		Mode  = "Ask"
		Tools = @{
			'claude'     = @{ WinGet = 'Anthropic.ClaudeCode' }                   # the Deploy-Ai* commands, Initialize-AiProfile
			'code'       = @{ WinGet = 'Microsoft.VisualStudioCode' }             # Deploy-VSCodeProfiles, Export-VSCodeProfile
			'conda'      = @{ WinGet = 'Anaconda.Miniconda3' }                    # Create-CondaEnvironments
			'docker'     = @{ WinGet = 'Docker.DockerDesktop' }                   # Start-Containers, DockerWizard, Docker-Cleanup
			'dotnet'     = @{ WinGet = 'Microsoft.DotNet.SDK.10' }                # DotnetRun, DotnetPublish, Publish-Project, Install-DotnetEf
			'dotnet-ef'  = @{ Hint = 'dotnet tool install --global dotnet-ef' }   # EfCoreMigrationWizard (Install-DotnetEf installs it)
			'fastfetch'  = @{ WinGet = 'Fastfetch-cli.Fastfetch' }                # the terminal greeting (Invoke-Fastfetch)
			'gh'         = @{ WinGet = 'GitHub.cli' }                             # Initialize-AiProfile, Update-AiArtifacts
			'git'        = @{ WinGet = 'Git.Git' }                                # the Git module, Update-Repositories
			'magick'     = @{ WinGet = 'ImageMagick.ImageMagick' }                # the image logo of the greeting (New-SixelImage)
			'npm'        = @{ WinGet = 'OpenJS.NodeJS.LTS' }                      # NpmInstallAndStart, NpmRunBuild, Publish-Project
			'obsidian'   = @{ WinGet = 'Obsidian.Obsidian' }                      # Open-Obsidian (its command line)
			'oh-my-posh' = @{ WinGet = 'JanDeDobbeleer.OhMyPosh' }                # the prompt (Initialize-OhMyPosh)
			'onefetch'   = @{ WinGet = 'o2sh.onefetch' }                          # the greeting inside a repository (Invoke-Onefetch)
			'pwsh'       = @{ WinGet = 'Microsoft.PowerShell' }                   # Set-StartupTasks, Install-Bootstrap
			'wt'         = @{ WinGet = 'Microsoft.WindowsTerminal' }              # Open-Terminal, Open-ProjectTerminals
			'yt-dlp'     = @{ WinGet = 'yt-dlp.yt-dlp' }                          # Get-VideoTranscript
		}
	}

	# ==========================================================================
	# Bootstrap Configuration
	# ==========================================================================
	# Controls bootstrap process behavior, logging, and external script URLs.
	#
	# HOW BOOTSTRAP WORKS:
	# 1. Run Install-Bootstrap.ps1 to download and set up WinuX
	# 2. Bootstrap function runs all configuration steps automatically
	# 3. Uses WithInitialSetup flag for first-time machine setup
	#
	# BOOTSTRAP STEPS (in order):
	# - Update-Repositories (clone/pull all configured repositories)
	# - Set-CustomExecutionPolicy, Enable-DeveloperMode, Enable-ClassicContextMenu
	# - Set-SystemTheme, Set-KeyboardLayouts, Set-Locale, Set-DisplayLanguage,
	#   Copy-LanguageSettingsToSystem (opt-in)
	# - Configure-NerdFont, Install-PowerShellModules
	# - Set-SpecialFolders, Restart-Explorer
	# - Configure-WSL, Install package managers and apps
	# - Upgrade-All, fork-defined PersonalSteps, Install-DotnetEF
	# - Set-EnvironmentVariables, Create-CondaEnvironments, Configure-NuGetConfig, Configure-NpmConfig
	# - Configure-Taskbar, Initialize-WSLEnvironment, SymbolicLinkMaker, Deploy-AiArtifacts (opt-in),
	#   Deploy-AiMarketplaces (opt-in), Deploy-AiMcpServers (opt-in), Initialize-AiProfile (opt-in),
	#   Enable-ObsidianCli (opt-in),
	#   Deploy-VSCodeProfiles (opt-in)
	# - Configure-WSLSSH, Lock taskbar layout, Restart-Machine
	#
	# HOW TO ADD NEW APPLICATIONS:
	# 1. Add to appropriate CSV file in Bootstrap/Data/
	# 2. WinGetApps.csv: App,Version,Scope,Interactive,Source,Machine
	# 3. ScoopApps.csv: App,Version,Global,Machine
	# 4. ChocolateyApps.csv: App,Version,Params,Force,Machine
	# ==========================================================================
	BootstrapConfig               = @{
		# Log file configuration
		LogFileLocation       = "Desktop"  # Relative to user profile or full path
		LogFilePrefix         = "BootstrapLog"

		# Which repositories Bootstrap clones/updates, by machine type (consumed by Bootstrap ->
		# Update-Repositories). Values: "All" | "<group>" | "<group>, <group>" | @("<group>", ...),
		# where <group> is any key from RepositoryGroups below. "Default" covers any machine type
		# not listed; absent => "All". Override per machine type as needed, e.g.
		# @{ Default = "All"; Test = "Private" }.
		# This says WHICH repositories, not WHETHER: the off switch is Steps.RepositoryUpdate.
		RepositoryUpdateScope = @{
			Default = "All"
		}

		# ----------------------------------------------------------------------
		# Bootstrap Step Toggles
		# ----------------------------------------------------------------------
		# Enables/disables individual Bootstrap steps (consumed by Bootstrap ->
		# Resolve-BootstrapSteps). Each step is either a plain boolean or a
		# per-machine-type hashtable with a Default fallback, e.g.:
		#   WSL = @{ Default = $true; Test = $false }
		#
		# The whole section and individual keys are optional - missing entries use
		# the built-in defaults. Most steps default on because their functions
		# no-op when their configuration section is empty, so on the empty base
		# config an enabled step applies nothing. Steps that act the moment they
		# run have no empty state to detect and default OFF - opt in here:
		# MicrosoftActivationScripts, Win11Debloat, DeveloperMode, ClassicContextMenu (overrides
		# Explorer's context menu classes for the current user and restarts Explorer),
		# SystemLanguageSettings (copies the user's language settings to the sign-in screen and new
		# users), NuGetConfig (prompts for a GitHub PAT), NpmConfig (prompts for a GitHub PAT), UpgradeAll (upgrades every package already
		# on the machine, not just WinuX's own), AiArtifacts (machine-global AI skills,
		# mods, rules, prompts and agents), AiMarketplaces
		# (Claude Code plugin marketplaces in the user settings and `claude plugin install`), AiMcpServers
		# (MCP servers added to Claude Code and Codex), AiProfileInit (walks the AI profile's
		# sign-ins at the terminal; leave it off for an unattended run), ObsidianCli
		# (edits Obsidian's per-machine app settings), VSCodeProfiles (links VS Code profile files,
		# registers profiles in VS Code's state and installs extensions), LockedStartLayout.
		#
		# Per invocation, Bootstrap -Skip <steps> forces steps off and
		# Bootstrap -Include <steps> forces them on, both overriding this config.
		#
		# Steps (in execution order; the first three run only with -WithInitialSetup):
		# - RenameMachine              : Rename-Machine (prompts; default on)
		# - MicrosoftActivationScripts : Start-MicrosoftActivationScripts (OFF by default)
		# - Win11Debloat               : Start-Win11Debloat (OFF by default)
		# - RepositoryUpdate           : Update-Repositories (OFF by default - clones/pulls the groups
		#                                RepositoryUpdateScope names for this machine)
		# - ExecutionPolicy            : Set-CustomExecutionPolicy
		# - DeveloperMode              : Enable-DeveloperMode (OFF by default)
		# - ClassicContextMenu         : Enable-ClassicContextMenu (OFF by default)
		# - PowerPlan                  : Set-PowerPlan -Auto
		# - PowerButtonActions         : Set-PowerButtonActions -Auto
		# - AutoLock                   : Set-AutoLock -Auto
		# - WindowsUpdate              : Set-WindowsUpdate -Auto
		# - SystemTheme                : Set-SystemTheme -Auto (theme + wallpapers)
		# - KeyboardLayouts            : Set-KeyboardLayouts -LayoutSet <DefaultKeyboardLayoutSet>
		#                                (the one language list write, so it runs first)
		# - Locale                     : Set-Locale
		# - DisplayLanguage            : Set-DisplayLanguage
		# - SystemLanguageSettings     : Copy-LanguageSettingsToSystem (OFF by default - copies the
		#                                user's display language, keyboards and formats to the
		#                                sign-in screen and new users as SystemLanguageSettings says;
		#                                needs administrator privileges)
		# - NerdFont                   : Configure-NerdFont
		# - PowerShellModules          : Install-PowerShellModules
		# - SpecialFolders             : Set-SpecialFolders
		# - WSL                        : Configure-WSL + Initialize-WSLEnvironment + Configure-WSLSSH
		# - WinGetApps                 : Install-WinGetPackageManager + Install-WinGetApps
		# - ScoopApps                  : Install-ScoopPackageManager + Install-ScoopApps
		# - ChocolateyApps             : Install-ChocolateyPackageManager + Install-ChocolateyApps
		# - UpgradeAll                 : Upgrade-All (OFF by default - it upgrades every WinGet, Scoop
		#                                and Chocolatey app, so it touches EVERY package
		#                                already installed, not only the ones WinuX manages)
		#
		# The three *Apps steps and UpgradeAll are additionally gated by which managers are
		# in play (PackageManagers plus a non-empty app list - see Resolve-PackageManagers).
		# The step toggle can only turn a manager OFF: enabling ScoopApps does not install
		# Scoop if PackageManagers omits it or its app list is empty for this machine.
		# - DotnetEf                   : Install-DotnetEf
		# - EnvironmentVariables       : Set-EnvironmentVariables -Auto
		# - CondaEnvironments          : Create-CondaEnvironments
		# - NuGetConfig                : Configure-NuGetConfig (OFF by default)
		# - NpmConfig                  : Configure-NpmConfig (OFF by default - asks for the token of
		#                                the NpmRegistries and writes it into PathTemplates.NpmConfig)
		# - Taskbar                    : Configure-Taskbar -FromBootstrap
		# - SymbolicLinks              : SymbolicLinkMaker
		# - StartupTasks               : Set-StartupTasks (registers the scheduled tasks behind the
		#                                SignIn / Unlock / Wake startup tasks and removes the ones no
		#                                longer needed; nothing while Startup.Tasks is empty)
		# - LoginItems                 : Set-LoginItems (adds the LoginItems apps to the user's Run
		#                                key; nothing while LoginItems is empty)
		# - AiArtifacts                : Deploy-AiArtifacts (OFF by default - links the skills, mods,
		#                                rules, prompts and agents under AiArtifacts.Root into the
		#                                AiHarnesses AiArtifacts.Deploy names, see docs/winux/ai/artifacts.md)
		# - AiMarketplaces             : Deploy-AiMarketplaces (OFF by default - registers the Claude Code
		#                                plugin marketplaces under AiMarketplaces in the user settings and
		#                                installs their plugins through the CLI, see docs/winux/ai/mods.md)
		# - AiMcpServers               : Deploy-AiMcpServers (OFF by default - adds the MCP servers under
		#                                AiMcpServers to Claude Code through its CLI and to Codex's
		#                                config.toml, see docs/winux/ai/mcp-servers.md)
		# - AiProfileInit              : Initialize-AiProfile (OFF by default - with an AI profile
		#                                active, walks its one-time sign-ins: the Claude login of its
		#                                Plan, gh, the OAuth MCP servers, its environment variables,
		#                                then Test-AiProfile; it waits at the terminal, so an
		#                                unattended run leaves it off and only names it, see
		#                                docs/winux/ai/profiles.md)
		# - ObsidianCli                : Enable-ObsidianCli -CreateIfMissing (OFF by default - sets
		#                                "cli": true in %APPDATA%\obsidian\obsidian.json, Obsidian's
		#                                per-machine app settings a synced vault never carries, so
		#                                Open-Obsidian can load workspaces on this machine)
		# - VSCodeProfiles             : Deploy-VSCodeProfiles (OFF by default - links the profile files
		#                                of the VSCodeProfiles entries this machine type deploys and
		#                                installs their extensions through the VS Code command line)
		# - LockedStartLayout          : lock the taskbar layout via registry policy (OFF by default)
		#
		# RepositoryUpdate decides WHETHER the repository step runs; WHICH groups it
		# then pulls stays RepositoryUpdateScope's job, above.
		#
		# WSL is an optional comfort layer (Ubuntu shell, fastfetch/oh-my-posh in
		# WSL, WSL SSH) - no other Bootstrap step depends on it, and `wsl --install`
		# adds a large download, an interactive first-launch account prompt, and a
		# reboot, so the minimal Test profile skips it. SymbolicLinkMaker
		# independently skips WSL symlinks when no distribution is present.
		Steps                 = @{
			# Spelled out rather than left to the built-in default: a bootstrap that silently
			# upgrades unrelated software is the kind of thing you opt into knowingly.
			UpgradeAll       = $false
			# Clones and pulls every repository RepositoryUpdateScope names for this machine.
			# Opt-in like UpgradeAll: it reaches outside this repository the moment it runs,
			# and a fresh clone has no repository list worth acting on yet. Set $true once
			# RepositoryGroups describes the machines you actually provision.
			RepositoryUpdate = $false
			WSL              = @{
				Default = $true
				Test    = $false
			}
		}

		# Fork-defined optional bootstrap steps, run right after Upgrade-All (consumed by
		# Bootstrap -> Invoke-PersonalSteps). Each entry is either the name of a function the
		# fork's modules export (runs on every machine type), or a hashtable:
		#   @{ Function = "Name"; Machine = "PC/Laptop" }
		#   @{ Command = "{Dev}\MyRepo\install.ps1"; Arguments = @("deploy"); Machine = "All" }
		# Machine gates an entry per machine type exactly like the app CSVs' Machine column ("All"
		# covers every machine; tokens are validated by Test-MachineTypeScope, so typos are reported
		# instead of silently never matching).
		# Command runs an external program or script (.ps1 in a child pwsh, .exe, .cmd, .bat):
		# a full path (placeholders and %VARIABLES% expanded, written with backslashes, absolute
		# after expansion, run in its own folder) or a bare program name found on PATH. Arguments
		# are expanded the same way (paths in them with backslashes too). Elevation = "Administrator" marks a Command entry that needs
		# administrator rights; it is announced before it runs. A Command that lives in another
		# repository needs Steps.RepositoryUpdate on (or the clone already there). Its output is
		# kept in the Bootstrap log; Interactive = $true gives it the console itself instead, for a
		# program that asks something, draws a menu or prints what must not be logged.
		# Functions or bare names that do not resolve are skipped with a warning; an invalid entry,
		# a missing path, a non-zero exit code or a function that throws fails that entry, the
		# others still run, and Bootstrap names the failed entries at the end. Every entry reruns on
		# every Bootstrap, so write steps that are safe to rerun; for a schedule, use a Startup task.
		# The base ships an empty list, so a vanilla WinuX bootstrap runs no personal steps.
		# Forks set their own list in Configuration.local.psd1, e.g.
		# PersonalSteps = @("Install-MyBackupTool") or
		# PersonalSteps = @(@{ Function = "Install-MyBackupTool"; Machine = "PC" }) or
		# PersonalSteps = @(@{ Command = "{Dev}\MyRepo\install.ps1"; Arguments = @("admin-setup"); Elevation = "Administrator"; Machine = "PC" }).
		PersonalSteps         = @()

		# External script URLs
		ExternalScripts       = @{
			MicrosoftActivationScripts = "https://get.activated.win"
		}

		# Local vendored scripts
		LocalScripts          = @{
			Win11Debloat = "{RepoRoot}\Windows\Win11Debloat\vendor\Win11Debloat.ps1"
		}

		# Package manager data files (relative to WinuX root)
		DataFiles             = @{
			WinGetApps        = "Windows\PowerShell\Modules\Bootstrap\Data\WinGetApps.csv"
			ScoopApps         = "Windows\PowerShell\Modules\Bootstrap\Data\ScoopApps.csv"
			ChocolateyApps    = "Windows\PowerShell\Modules\Bootstrap\Data\ChocolateyApps.csv"
			CondaEnvironments = "Conda\Environments"
		}
	}

	# ==========================================================================
	# Machine Type Mappings
	# ==========================================================================
	# Determines machine type from hostname. Used by DetermineMachineType
	# to configure machine-specific settings.
	#
	# Example:
	#   ValidMachineTypes = @("Test", "Machine")
	#   HostnameToMachineType = @{
	#       "DESKTOP-GAMING"  = "PC"
	#       "LAPTOP-PERSONAL" = "Laptop"
	#       "WORKSTATION-01"  = "Work"
	#   }
	#   DefaultMachineType = "Laptop"
	# ==========================================================================
	# Valid machine types. WinuX ships only the minimal "Test" profile; add your own types
	# here (plus a Layouts/<Type>/ folder and <name>_<Type> payload variants) - see
	# docs/winux/configuration/guides/bootstrap/add-new-machine.md.
	ValidMachineTypes             = @(
		"Test"
	)

	# Laptop chassis types for WMI detection (Win32_SystemEnclosure.ChassisTypes)
	# 8=Portable
	# 9=Laptop
	# 10=Notebook
	# 11=HandHeld
	# 14=SubNotebook
	# 30=Tablet
	# 31=Convertible
	# 32=Detachable
	LaptopChassisTypes            = @(8, 9, 10, 11, 14, 30, 31, 32)

	# Maps hostname to machine type
	HostnameToMachineType         = @{
		# Map each machine's hostname to a machine type. Unknown hostnames fall back to
		# DefaultMachineType. "Test" is the minimal working profile; add your own machines.
		"Test" = "Test"
		# Example second machine (first add "PC" to ValidMachineTypes and create its
		# Layouts/PC/ folder + payload variants - see docs/winux/configuration/guides/bootstrap/add-new-machine.md):
		# "YOUR-PC-HOSTNAME" = "PC"
	}

	# Default machine type if hostname not found
	DefaultMachineType            = "Test"

	# Machine type whose layout set a small (laptop-class) display uses; "" disables the override.
	SmallDisplayMachineType       = ""

	# Manual per-machine layout-set override, resolved by Get-LayoutMachineType for both
	# Set-WorkspaceWindowLayout (which Layouts/ folder to read) and Reset-Windows (which
	# ResetAllWindowsDefaults profile to apply). Maps a detected machine type to the layout machine
	# type to use INSTEAD - i.e. read layouts from Layouts/<value>/<Workspace>_<value>.psd1. Nothing
	# else keyed by machine type changes (base paths, symlinks, wallpapers, themes all keep using
	# the real type), and an absent or "" entry means "no override".
	#
	# Use it when a machine has to run on a monitor setup its layouts were not authored for (a
	# desktop moved away from its multi-monitor rig, a temporary single screen): author the new
	# geometry in its own folder, point the override at it, and clear the entry to switch back -
	# the machine's real layout set is never edited. Takes precedence over
	# SmallDisplayMachineType, so a manual choice is not second-guessed by display-size detection.
	#
	# Example (a "Temp" folder holding Example_Temp.psd1, MyWorkspace_Temp.psd1, ...):
	#   LayoutMachineTypeOverrides = @{ Test = "Temp" }
	LayoutMachineTypeOverrides    = @{
		Test = ""
	}

	# Maps machine type keys used in bootstrap/configuration
	MachinePathMappings           = @{
		"Test"    = "Test"
		"Default" = "Test"
	}

	# ==========================================================================
	# Locale & Language Settings
	# ==========================================================================
	# Regional settings for language, locale, and keyboard layouts.
	# Used by Set-Locale, Set-DisplayLanguage, Set-KeyboardLayouts and Copy-LanguageSettingsToSystem.
	# Each setting has its own owner, so no two functions write the same thing:
	# - KeyboardLayoutSets / KeyboardLayouts: Set-KeyboardLayouts owns the user language list (exactly
	#   the set's languages, in order) and the default keyboard (the set's first layout).
	# - DisplayLanguages: Set-DisplayLanguage sets the display language override, installing the
	#   language pack when it is missing; it never touches the language list.
	# - Locales: Set-Locale sets the culture (Code), the home location (GeoId) and the optional
	#   date and time Formats. Formats keys are ShortDate, LongDate, ShortTime and LongTime
	#   (written to sShortDate, sLongDate, sShortTime and sTimeFormat under
	#   HKCU:\Control Panel\International); leave a key out to keep the culture's own pattern.
	#
	# Example:
	#   Locales = @(
	#       @{ "German" = @{ Code = "de-DE"; GeoId = 94; Formats = @{ ShortDate = "dd.MM.yyyy"; LongTime = "HH:mm:ss" } } }
	#       @{ "English (US)" = @{ Code = "en-US"; GeoId = 244 } }
	#   )
	#   DefaultLocale = "German"
	#   KeyboardLayouts = @{ "German" = "00000407"; "US" = "00000409" }
	#   KeyboardLayoutSets = @(
	#       @{ "German-US" = @("German", "US") }
	#       @{ "US-German" = @("US", "German") }
	#   )
	#   DefaultKeyboardLayoutSet = "German-US"
	#   DisplayLanguages = @{
	#       "English (US)" = "en-US"
	#       "German"       = "de-DE"
	#   }
	#   DefaultDisplayLanguage = "English (US)"
	# ==========================================================================
	# All of these ship empty - Set-Locale, Set-KeyboardLayouts and Set-DisplayLanguage
	# leave the system untouched until you configure them (see the example block above)
	# in Configuration.local.psd1.
	Locales                       = @()

	DefaultLocale                 = ""

	KeyboardLayouts               = @{}

	KeyboardLayoutSets            = @()

	DefaultKeyboardLayoutSet      = ""

	DisplayLanguages              = @{}

	DefaultDisplayLanguage        = ""

	# Copies the user's display language, keyboards and formats to the sign-in screen and to new
	# user accounts (consumed by Copy-LanguageSettingsToSystem, the opt-in Bootstrap step
	# SystemLanguageSettings). Only read when that step runs or the function is called, so the
	# step switch is the off switch; once it is on, both copies happen:
	# - WelcomeScreen: the sign-in screen and system accounts get the current user's settings
	# - NewUser      : accounts created afterwards start with them
	# The copy is skipped with a warning while the language list still differs from
	# DefaultKeyboardLayoutSet.
	SystemLanguageSettings        = @{
		WelcomeScreen = $true
		NewUser       = $true
	}

	# ==========================================================================
	# Font Configuration
	# ==========================================================================
	# Nerd Font installation settings. Used by Configure-NerdFont function.
	#
	# Example:
	#   NerdFonts = @(
	#       @{ "JetBrainsMono" = @{
	#               FolderName    = "JetBrainsMonoNerdFont"
	#               SearchPattern = "*JetBrainsMono*Nerd*Font*"
	#           }
	#       }
	#   )
	#   DefaultNerdFont = "JetBrainsMono"
	# ==========================================================================
	# Ships empty - Configure-NerdFont installs nothing until you opt in (the
	# JetBrainsMonoNerdFont payload folder stays in the repo; enable it with the
	# example block above in Configuration.local.psd1).
	NerdFonts                     = @()

	DefaultNerdFont               = ""

	# ==========================================================================
	# Special Folders
	# ==========================================================================
	# Redirects system folders (Downloads, Screenshots) to the Desktop.
	# Applied by Set-SpecialFolders.
	# ==========================================================================
	# Ships empty - Set-SpecialFolders redirects nothing until you opt in via
	# Configuration.local.psd1, e.g.:
	#   SpecialFolders = @(
	#       @{
	#           Path        = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders";
	#           Name        = "{374DE290-123F-4565-9164-39C4925E467B}"; # Downloads
	#           Value       = "{User}\Desktop";
	#           Description = "Redirect Downloads to Desktop"
	#       }
	#       @{
	#           Path        = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders";
	#           Name        = "{B7BEDE81-DF94-4682-A7D8-57A52620B86F}"; # Screenshots
	#           Value       = "{User}\Desktop";
	#           Description = "Redirect Screenshots to Desktop"
	#       }
	#   )
	SpecialFolders                = @()

	# ==========================================================================
	# Explorer Options
	# ==========================================================================
	# Windows Explorer registry settings. Applied by Set-ExplorerOptions.
	#
	# Example:
	#   @{
	#       Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
	#       Name = "Hidden"
	#       Value = 1
	#       Description = "Show hidden files and folders"
	#   }
	# ==========================================================================
	# Ships empty - Set-ExplorerOptions changes nothing until you opt in via
	# Configuration.local.psd1. Win11Debloat LastUsedSettings is the source of truth
	# for ShowHiddenFolders / ShowKnownFileExt; examples for the rest:
	#   ExplorerOptions = @(
	#       @{
	#           Path        = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced";
	#           Name        = "DontPrettyPath";
	#           Value       = 1;
	#           Description = "Show full path in the title bar"
	#       }
	#       @{
	#           Path        = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer";
	#           Name        = "ShowRecent";
	#           Value       = 0;
	#           Description = "Do not show recently used files in Quick access"
	#       }
	#       @{
	#           Path        = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer";
	#           Name        = "ShowFrequent";
	#           Value       = 0;
	#           Description = "Do not show frequently used folders in Quick access"
	#       }
	#   )
	ExplorerOptions               = @()

	# ==========================================================================
	# Visual Effects
	# ==========================================================================
	# Performance Options visual effects (System Properties → Performance Options
	# → Visual Effects tab), applied by Set-VisualEffects during Bootstrap. Every
	# key mirrors one dialog checkbox one-to-one: $true = effect on (appearance),
	# $false = effect off (performance). Keys left commented out are not touched;
	# with everything commented (the shipped default) Bootstrap changes NOTHING -
	# a fork opts in via Configuration.local.psd1. When at least one effect is
	# managed, the dialog's radio button is set to "Custom" (VisualFXSetting = 3).
	# ==========================================================================
	VisualEffects                 = @{
		# AnimateControlsAndElementsInsideWindows   = $false
		# AnimateWindowsWhenMinimisingAndMaximising = $false
		# AnimationsInTheTaskbar                    = $false
		# EnablePeek                                = $false
		# FadeOrSlideMenusIntoView                  = $false
		# FadeOrSlideToolTipsIntoView               = $false
		# FadeOutMenuItemsAfterClicking             = $false
		# SaveTaskbarThumbnailPreviews              = $true
		# ShowShadowsUnderMousePointer              = $false
		# ShowShadowsUnderWindows                   = $false
		# ShowThumbnailsInsteadOfIcons              = $true
		# ShowTranslucentSelectionRectangle         = $true
		# ShowWindowContentsWhileDragging           = $true
		# SlideOpenComboBoxes                       = $false
		# SmoothEdgesOfScreenFonts                  = $true
		# SmoothScrollListBoxes                     = $false
		# UseDropShadowsForIconLabelsOnTheDesktop   = $false
	}

	# ==========================================================================
	# Taskbar Settings
	# ==========================================================================
	# The Settings → Personalisation → Taskbar page, applied by Set-TaskbarSettings
	# during Bootstrap. One key per control on that page, in page order: $true/$false
	# for the toggles and checkboxes, a named token for the dropdowns (every accepted
	# token is listed next to its key below).
	#
	# Keys left commented out are not touched; with everything commented (the shipped
	# default) Bootstrap changes NOTHING - uncomment what you want, or override the
	# section wholesale in Configuration.local.psd1.
	#
	# The values below are not placeholders. They are the taskbar the author runs on
	# every machine and the one recommended for WinuX as a whole: a quiet taskbar that
	# stays out of the way, so the window layouts and workspaces do the work instead of
	# the shell chrome. Uncomment the lot to get exactly that, or cherry-pick and change
	# to taste - none of it is load-bearing.
	#
	# Every control is an HKCU registry value that Explorer reads on startup, so one
	# Explorer restart follows when any of them changed.
	# ==========================================================================
	TaskbarSettings               = @{
		# --- Taskbar items ---
		# Search                                            = "Hide"                    # Hide | SearchIconOnly | SearchBox | SearchIconAndLabel
		# TaskView                                          = $false
		# Resume                                            = $true

		# --- System tray icons ---
		# EmojiAndMore                                      = "Never"                   # Never | WhileTyping | Always
		# PenMenu                                           = $false
		# TouchKeyboard                                     = "WhenNoKeyboardAttached"  # Never | Always | WhenNoKeyboardAttached

		# --- Taskbar behaviours ---
		# TaskbarAlignment                                  = "Centre"                  # Left | Centre (Center also accepted)
		# AutomaticallyHideTheTaskbar                       = $true
		# ShowBadgesOnTaskbarApps                           = $true
		# ShowFlashingOnTaskbarApps                         = $false
		# ShowTaskbarOnAllDisplays                          = $false
		# TaskbarAppsOnMultipleDisplays                     = "AllTaskbars"             # AllTaskbars | MainTaskbarAndTaskbarWhereWindowIsOpen | TaskbarWhereWindowIsOpen
		# ShareAnyWindowFromTaskbar                         = $true
		# SelectFarCornerToShowDesktop                      = $true
		# CombineTaskbarButtonsAndHideLabels                = "Always"                  # Always | WhenTaskbarIsFull | Never
		# CombineTaskbarButtonsAndHideLabelsOnOtherTaskbars = "Always"                  # Always | WhenTaskbarIsFull | Never
		# ShowSmallerTaskbarButtons                         = "WhenTaskbarIsFull"       # Always | Never | WhenTaskbarIsFull
	}

	# ==========================================================================
	# Environment Variables
	# ==========================================================================
	# User-level environment variables set by Set-EnvironmentVariables -Auto.
	#
	# Example:
	#   AutoEnvironmentVariables = @{
	#       "NODE_PATH"   = "C:\Program Files\nodejs\"
	#       "PYTHON_HOME" = "C:\Python312\"
	#       "MY_DEV_PATH" = "{Dev}\Tools"  # Uses placeholder
	#   }
	# ==========================================================================
	# Ships empty - Set-EnvironmentVariables -Auto writes nothing until you opt in
	# via Configuration.local.psd1, e.g.:
	#   AutoEnvironmentVariables = @{
	#       "Conda"  = "{User}\miniconda3"
	#       "Claude" = "{User}\.local\bin"
	#       "Cargo"  = "{User}\.cargo\bin\cargo.exe"
	#   }
	# The "Conda" variable also gates Create-CondaEnvironments during Bootstrap.
	AutoEnvironmentVariables      = @{}

	# ==========================================================================
	# PATH Additions
	# ==========================================================================
	# Directories appended to the User PATH by Set-EnvironmentVariables -Auto.
	# Use hardcoded paths for fixed install locations, or placeholders for
	# paths relative to {Dev}/{User}.
	#
	# Example:
	#   AutoPathAdditions = @(
	#       "C:\msys64\ucrt64\bin"
	#       "{Dev}\Tools\bin"
	#   )
	# ==========================================================================
	# Ships empty - Set-EnvironmentVariables -Auto appends nothing to PATH until you
	# opt in via Configuration.local.psd1, e.g.:
	#   AutoPathAdditions = @(
	#       "C:\msys64\ucrt64\bin"
	#       # Obsidian CLI (Obsidian.com) - Open-Obsidian loads Obsidian workspaces through it.
	#       # Registering the CLI inside Obsidian (Settings > General > Advanced > Command line interface)
	#       # adds this entry for new shells as well; persisting it here keeps every shell
	#       # consistent. Open-Obsidian also probes this folder directly, so the entry is a
	#       # convenience for calling `obsidian` yourself, not a prerequisite.
	#       "%LOCALAPPDATA%\Programs\obsidian"
	#   )
	AutoPathAdditions             = @()

	# ==========================================================================
	# .NET Configuration
	# ==========================================================================
	# .NET project search configuration for Determine-DotnetDependencies function.
	# DotnetEFVersion specifies which version of EF Core tools to install.
	# If empty or null, Install-DotnetEf will install the latest version.
	#
	# Example:
	#   DotnetProjectsSearchPath = "C:\Users\Name\Development"
	#   DotnetEFVersion          = "8.0.11"  # Specific version
	#   DotnetEFVersion          = "8.*"     # Latest specific version
	#   DotnetEFVersion          = ""        # Install latest
	# ==========================================================================
	DotnetProjectsSearchPath      = "{Dev}"
	# Ships empty = install latest; pin a version in Configuration.local.psd1 (e.g. "8.*").
	DotnetEFVersion               = ""

	# ==========================================================================
	# Conda Configuration
	# ==========================================================================
	# CondaUpdateBase: whether Create-CondaEnvironments first updates conda in the
	# base environment to the newest version, through Update-CondaBase (only on a run
	# over every environment, never with -Name). Ships off: the update reaches the defaults
	# channel, whose Terms of Service have to be accepted once (the function asks). Turn it on in
	# Configuration.local.psd1:
	#   CondaUpdateBase = $true
	# The environment files themselves: BootstrapConfig.DataFiles.CondaEnvironments.
	# → Consumer: Create-CondaEnvironments
	# ==========================================================================
	CondaUpdateBase               = $false

	# ==========================================================================
	# npm Registries
	# ==========================================================================
	# Private npm registries Configure-NpmConfig authenticates in the user npmrc
	# (PathTemplates.NpmConfig). Per entry:
	#   Url   - the registry URL (required); its token line is //<host><path>:_authToken
	#   Scope - optional package scope (e.g. "@my-org"); when set, <Scope>:registry=<Url>
	#           is written too, so that scope's packages come from this registry
	# One token (a GitHub personal access token with read:packages for GitHub Packages) is
	# asked on the terminal and used for every entry. The base ships GitHub Packages without a
	# scope - name your organization's scope in Configuration.local.psd1, e.g.:
	#   NpmRegistries = @(
	#       @{ Url = "https://npm.pkg.github.com/"; Scope = "@my-org" }
	#   )
	# ==========================================================================
	NpmRegistries                 = @(
		@{ Url = "https://npm.pkg.github.com/"; Scope = "" }
	)

	# ==========================================================================
	# Theme Settings
	# ==========================================================================
	# System theme per machine type. Used by Set-SystemTheme -Auto.
	#
	# Example:
	#   Themes = @{
	#       "PC"     = "Dark"
	#       "Laptop" = "Dark"
	#       "Work"   = "Light"
	#   }
	# ==========================================================================
	# Ships empty - Set-SystemTheme -Auto (and the wallpapers it applies) leaves the
	# system untouched until you opt in via Configuration.local.psd1 (see the example
	# above).
	Themes                        = @{}

	# ==========================================================================
	# Set-SystemTheme Step Toggles
	# ==========================================================================
	# → Consumer: Set-SystemTheme
	#
	# Enables/disables the follow-up steps Set-SystemTheme runs after writing the
	# theme registry values. Each step is either a plain boolean or a
	# per-machine-type hashtable with a Default fallback (the
	# BootstrapConfig.Steps.WSL shape), e.g.:
	#   RestartExplorer = @{ Default = $true; Work = $false }
	#
	# The whole section and individual keys are optional - missing entries use the
	# built-in defaults. Override single steps in Configuration.local.psd1 -
	# hashtables deep-merge per key, so only the steps you change need restating.
	#
	# Per invocation, Set-SystemTheme -Skip <steps> forces steps off and
	# Set-SystemTheme -Include <steps> forces them on, both overriding this config.
	#
	# Steps (in execution order):
	# - RefreshBrowserTabs     : Refresh-BrowserTabs (OFF by default; only runs when
	#                            the theme actually changed)
	# - RestartExplorer        : Restart-Explorer
	# - SetWallpaper           : Set-Wallpaper -Auto -Theme <theme>
	# - SetLockScreenWallpaper : Set-LockScreenWallpaper -Theme <theme>
	#
	# Everything defaults on except RefreshBrowserTabs. Restarting Explorer is what
	# makes the new theme visible on shell chrome (taskbar, open Explorer windows),
	# so it belongs to applying a theme rather than being collateral of it - skip it
	# and those surfaces keep the old theme until Explorer restarts on its own or
	# you sign out. The wallpaper steps are on because both functions no-op when
	# their configuration section is empty, so on the empty base config they apply
	# nothing. Reloading every browser tab is the one action with real collateral -
	# it takes focus per window and hard-reloads pages, discarding unsaved page
	# state - so it is the only opt-in step.
	#
	# RestartExplorer runs BEFORE the wallpaper steps and must stay there: restarting
	# Explorer afterwards can make Windows reload stale wallpaper cache data and
	# revert the desktop image.
	# ==========================================================================
	SystemTheme                   = @{
		Steps = @{
			RefreshBrowserTabs     = $false
			RestartExplorer        = $true
			SetWallpaper           = $true
			SetLockScreenWallpaper = $true
		}
	}

	# ==========================================================================
	# Power Button & Lid Actions
	# ==========================================================================
	# Per-machine power button, sleep button, lid close actions, and shutdown
	# settings. Used by Set-PowerButtonActions -Auto.
	#
	# Action values: "DoNothing", "Sleep", "Hibernate", "ShutDown"
	#
	# Example:
	#   PowerButtonActions = @{
	#       "PC" = @{
	#           PowerButtonOnBattery = "ShutDown"
	#           PowerButtonPluggedIn = "ShutDown"
	#           SleepButtonOnBattery = "DoNothing"
	#           SleepButtonPluggedIn = "DoNothing"
	#           LidCloseOnBattery    = "ShutDown"
	#           LidClosePluggedIn    = "DoNothing"
	#           DisableFastStartup   = $true
	#           DisableSleep         = $true
	#           DisableHibernate     = $true
	#       }
	#   }
	# ==========================================================================
	# Ships empty - Set-PowerButtonActions -Auto leaves power settings as-is until you
	# opt in via Configuration.local.psd1 (see the example above). Win11Debloat
	# LastUsedSettings is the source of truth for DisableFastStartup.
	PowerButtonActions            = @{}

	# ==========================================================================
	# Power Plan
	# ==========================================================================
	# Power plan per machine type. Used by Set-PowerPlan -Auto.
	# Valid values: "Balanced", "HighPerformance", "UltimatePerformance"
	#
	# Example:
	#   PowerPlans = @{
	#       "PC"     = "UltimatePerformance"
	#       "Laptop" = "HighPerformance"
	#       "Work"   = "Balanced"
	#   }
	# ==========================================================================
	# Ships empty - Set-PowerPlan -Auto leaves the active plan as-is until you opt in
	# via Configuration.local.psd1 (see the example above).
	PowerPlans                    = @{}

	# ==========================================================================
	# Power Timeouts
	# ==========================================================================
	# Sleep, hibernate and display timeouts per machine type, in minutes (0 = never).
	# Used by Set-PowerPlan -Auto, which writes them into every power scheme so a plan
	# switch keeps them. A key left out is not managed.
	# Keys: SleepPluggedIn, SleepOnBattery, HibernatePluggedIn, HibernateOnBattery,
	#       DisplayPluggedIn, DisplayOnBattery
	#
	# Example - a machine that runs unattended jobs: never sleeps on mains power, while
	# the display still turns off on its own timeout:
	#   PowerTimeouts = @{
	#       "PC" = @{ SleepPluggedIn = 0; HibernatePluggedIn = 0 }
	#   }
	# ==========================================================================
	# Ships empty - Set-PowerPlan -Auto changes no timeout until you opt in via
	# Configuration.local.psd1.
	PowerTimeouts                 = @{}

	# ==========================================================================
	# Automatic Lock
	# ==========================================================================
	# What locks the machine or asks for sign-in on its own, per machine type.
	# Used by Set-AutoLock -Auto. A key left out is not managed.
	# Keys:
	#   RequireSignInPluggedIn, RequireSignInOnBattery : ask for sign-in after waking from
	#       sleep ($true / $false; powercfg CONSOLELOCK in every power scheme). Both $false also
	#       sets "If you've been away" to Never on modern standby machines.
	#   ScreenSaver           : screen saver on / off ($true / $false)
	#   ScreenSaverLock       : sign-in screen on resume from the screen saver ($true / $false)
	#   InactivityLockSeconds : machine inactivity limit in seconds (0 = off, at most 599940)
	#   DynamicLock           : lock when a paired phone goes out of range ($true / $false)
	#
	# Example - a machine that must never lock or ask for sign-in on its own:
	#   AutoLock = @{
	#       "PC" = @{
	#           RequireSignInPluggedIn = $false
	#           RequireSignInOnBattery = $false
	#           ScreenSaver            = $false
	#           ScreenSaverLock        = $false
	#           InactivityLockSeconds  = 0
	#           DynamicLock            = $false
	#       }
	#   }
	# ==========================================================================
	# Ships empty - Set-AutoLock -Auto changes nothing until you opt in via
	# Configuration.local.psd1.
	AutoLock                      = @{}

	# ==========================================================================
	# Windows Update
	# ==========================================================================
	# When Windows Update installs updates and restarts the machine on its own, per
	# machine type; "Default" is used when the machine type has no entry.
	# Used by Set-WindowsUpdate -Auto (machine-wide policy under
	# HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate).
	# Keys:
	#   Mode        : "Automatic" (Windows decides; removes the values written here)
	#                 "Notify"    (says updates are waiting; nothing downloads, installs
	#                              or restarts until you start it)
	#                 "Scheduled" (installs on InstallDay at InstallHour)
	#                 "Disabled"  (no automatic checking, download or install)
	#   InstallDay  : Scheduled only - "Everyday" or "Sunday" ... "Saturday"
	#   InstallHour : Scheduled only - hour of the day, 0-23
	#   ActiveHoursStart, ActiveHoursEnd : hours (0-23) Windows never restarts in,
	#       both or neither, at most 18 hours apart; with any mode
	#
	# Example - nothing installs on its own on any machine, the Work machine
	# installs on Sundays at 03:00 and never restarts during the working day:
	#   WindowsUpdate = @{
	#       "Default" = @{ Mode = "Notify" }
	#       "Work"    = @{
	#           Mode             = "Scheduled"
	#           InstallDay       = "Sunday"
	#           InstallHour      = 3
	#           ActiveHoursStart = 7
	#           ActiveHoursEnd   = 19
	#       }
	#   }
	# ==========================================================================
	# Ships empty - Set-WindowsUpdate -Auto changes nothing until you opt in via
	# Configuration.local.psd1.
	WindowsUpdate                 = @{}

	# ==========================================================================
	# SetWallpaper Configuration
	# ==========================================================================
	# SetWallpaper settings per machine and theme. Used by Set-Wallpaper -Auto.
	# Supports multi-monitor setups with per-monitor wallpapers.
	#
	# Example:
	#   WallpaperStyles = @{
	#       "Fill"    = "10"  # Fills screen, may crop
	#       "Fit"     = "6"   # Fits image, may add bars
	#       "Stretch" = "2"   # Stretches to fill
	#   }
	#   WallpaperDarkSettings = @{
	#       "PC" = @{
	#           Monitors = @(
	#               @{ File = "Space1.jpg"; Style = "Fill" }
	#               @{ File = "Space2.jpg"; Style = "Fill" }
	#           )
	#       }
	#       "Laptop" = @{ File = "Mountain.jpg"; Style = "Fill" }
	#   }
	# ==========================================================================
	WallpaperStyles               = @{
		"Fill"    = "10"
		"Fit"     = "6"
		"Stretch" = "2"
		"Tile"    = "0"
		"Center"  = "0"
		"Span"    = "22"
	}

	# Both ship empty - Set-Wallpaper -Auto and Set-LockScreenWallpaper leave the
	# desktop and lock screen untouched until you opt in via Configuration.local.psd1
	# (see the example above; Black.jpg / White.png stay in Wallpapers\ to start from):
	#   WallpaperDarkSettings = @{
	#       "Default" = @{ File = "Black.jpg"; Style = "Fill" }
	#   }
	#   WallpaperLightSettings = @{
	#       "Default" = @{ File = "White.png"; Style = "Fill" }
	#   }
	WallpaperDarkSettings         = @{}

	WallpaperLightSettings        = @{}

	# ==========================================================================
	# Visual Studio Configuration
	# ==========================================================================
	VisualStudioSolutions         = @(
		# Example: maps a friendly name to a .sln path defined in PathTemplates.Projects.
		# Replace these with your own solutions.
		@{ Name = "ExampleProject"; Solution = "Projects.ExampleProject.Solution" }
	)

	# ==========================================================================
	# VS Code Configuration
	# ==========================================================================
	VSCodeProjects                = @(
		@{ Name = "WinuX"; Path = "Projects.Self.Root" }
		@{ Name = "ExampleProject"; Path = "Projects.ExampleProject.Root" }
	)

	# ==========================================================================
	# Project Terminal Configuration
	# ==========================================================================
	# Defines which terminal tabs to open for each project.
	# Used by Open-ProjectTerminals function.
	#
	# HOW TO ADD PROJECT TERMINALS:
	# Add an entry to ProjectTerminals with:
	#   - Name: Project name (used for display and lookup)
	#   - BasePath: Dot-notation path to project in PathTemplates.Projects
	#   - Paths: Array of subpath names (keys in the project's path definition)
	#
	# HOW PATHS WORK:
	# - BasePath "Projects.ExampleProject" points to the project config
	# - Paths @("API", "UI") opens tabs at the Api and Ui subpaths
	# - "ROOT" is special - opens at the project root path
	#
	# SPECIAL PATH TYPES:
	# - "DEFAULT": Opens a plain terminal tab at the default starting directory.
	#   No path definition needed in PathTemplates. Useful for projects that
	#   just need a shell without a specific working directory.
	# - "WSL": Opens a WSL tab using DefaultWSLDistribution, at its home directory.
	# - @{ Key = "WSL"; Path = "/mnt/c/path" }: The same WSL tab, started in that
	#   directory. Write the path as WSL sees it - "/mnt/c/..." for a Windows-mounted
	#   project, "/home/..." for a native clone.
	# - @{ Key = "Name"; Path = "C:\path" }: Opens a tab at a custom explicit path
	#   without requiring a matching entry in PathTemplates.
	# - @{ Key = "Name" }: Opens a plain tab (like DEFAULT) with a custom name.
	#
	# Example:
	#   @{ Name = "MyProject"; BasePath = "Projects.MyProject"; Paths = @("API", "UI", "Tests") }
	#   @{ Name = "Server"; BasePath = "Projects.Server"; Paths = @("DEFAULT", "WSL") }
	# ==========================================================================
	ProjectTerminals              = @(
		@{ Name = "WinuX"; BasePath = "Projects.Self"; Paths = @("ROOT", "DOCS") }
		@{ Name = "ExampleProject"; BasePath = "Projects.ExampleProject"; Paths = @("API", "UI") }
		# A no-path showcase: terminals open at the default dir + a WSL tab (no PathTemplates entry needed).
		@{ Name = "Server"; BasePath = "Projects.Server"; Paths = @("DEFAULT", "WSL") }
	)

	# ==========================================================================
	# Repository Configuration
	# ==========================================================================
	# Maps repository names to URL paths and local paths, grouped by category.
	# Used by Update-Repositories and Initialize-Repository functions.
	#
	# STRUCTURE:
	# RepositoryGroups is an ordered list of groups (like BrowserGroups). Each group is a
	# single-key hashtable whose key is the group name and whose value is the list of
	# repositories in that group. Group names are freely configurable - add, rename, or
	# remove groups as you like; the interactive menu and -All follow whatever is defined.
	#
	# HOW TO ADD A NEW REPOSITORY:
	# 1. Add the GitHub URL path to Universal.GitHub section (Private or your org group)
	# 2. Add a repository entry to the desired group here with:
	#    - Name:      Repository name used for selection and by-name updates
	#    - UrlPath:   Dot-notation path to URL (e.g., "Universal.GitHub.Private.MyRepo")
	#    - LocalPath: Dot-notation path to local directory (e.g., "Projects.MyProject.Root")
	#    - ArchiveFolder: Optional. Relative folder, any depth, the -Archive copy lands in under
	#                 RepositoryUpdate.ArchiveRoot ("Projects\Tools"). Absent => the root itself.
	#    - Shallow:   Optional. $true clones it with --depth 1 (a large history); it can still
	#                 commit and push.
	#    - Hooks:     Optional. The folder the repository tracks its git hooks in, relative to its
	#                 root (".githooks"). Update-Repositories and Initialize-Repository then point
	#                 the clone's core.hooksPath at it, and take that back once the key is removed.
	#                 Opt-in per repository: a hook is code that runs on this machine at every
	#                 commit, so a repository without the key is never touched.
	#
	# HOW TO UPDATE REPOSITORIES:
	# - Update-Repositories -Group Private          # Updates all repos in the "Private" group
	# - Update-Repositories -Group Private, Work    # Updates several groups, in that order
	# - Update-Repositories -All                    # Updates all configured repositories
	# - Update-Repositories -Repositories WinuX     # Updates specific repository by name
	# - Update-Repositories WinuX                   # Same, positionally
	# - Update-Repositories                         # Interactive menu to select repositories
	#
	# Group names are matched case-insensitively and are never known to code: -Group takes
	# whatever keys you define here, and an unknown name lists the configured ones.
	#
	# Example:
	#   RepositoryGroups = @(
	#       @{ Private = @(
	#               @{ Name = "MyProject"; UrlPath = "Universal.GitHub.Private.MyProject"; LocalPath = "Projects.MyProject.Root" }
	#           )
	#       }
	#       @{ Work = @(
	#               @{ Name = "MyWorkRepo"; UrlPath = "Universal.GitHub.MyOrg.MyWorkRepo"; LocalPath = "Projects.MyOrg.MyWorkRepo.Root" }
	#           )
	#       }
	#   )
	# ==========================================================================
	RepositoryGroups              = @(
		# The WinuX repository itself (the worked example). Name is the repo's display name;
		# LocalPath points at the name-neutral Projects.Self entry. The group key ("Private",
		# "Work", ...) is what -Group and the interactive menu select the repo by.
		@{ Private = @(
				@{ Name = "WinuX"; UrlPath = "Universal.GitHub.Private.WinuX"; LocalPath = "Projects.Self.Root" }
			)
		}
		# Add more groups/repositories, for example:
		# @{ Work = @(
		#         @{ Name = "ExampleProject"; UrlPath = "Universal.GitHub.Private.ExampleProject"; LocalPath = "Projects.ExampleProject.Root" }
		#     )
		# }
	)

	# ==========================================================================
	# Repository Update Configuration
	# ==========================================================================
	# HOW the repositories in RepositoryGroups are updated, and whether the shell refreshes them
	# on its own. RepositoryGroups says WHICH repositories exist; this section changes no list.
	# Everything ships OFF - opt in from Configuration.local.psd1 (hashtables deep-merge, so a
	# single key there is enough).
	# → Consumer: Update-Repositories (IncludeDefaultBranch), Resolve-RepositoryDefaultBranch
	#   (DefaultBranch)
	#
	# KEYS:
	# - IncludeDefaultBranch : Also fast-forward the repository's default branch when another
	#                          branch is checked out. Runs `git fetch origin <default>:<default>`,
	#                          which git refuses unless it is a fast-forward and which never
	#                          touches the working tree or the stash. A default branch that was
	#                          never checked out locally is skipped, never created.
	#                          `Update-Repositories -IncludeDefaultBranch[:$false]` overrides it
	#                          for one call. Also applies to the Bootstrap repository step.
	# - DefaultBranch        : The default branch's name. Empty => what the remote reports
	#                          (refs/remotes/origin/HEAD), then skipped with a warning. Leave it
	#                          empty when your repositories do not share one default branch.
	#                          (Replaces BootstrapConfig.DefaultBranch, removed in 0.1.86.)
	# - ArchiveRoot          : Where `Update-Repositories -Archive` lands: absolute, or relative to
	#                          the Desktop. Empty => the Desktop. -InCurrentDirectory replaces it;
	#                          an entry's ArchiveFolder (RepositoryGroups) nests below either.
	#
	# Example:
	#   RepositoryUpdate = @{
	#       IncludeDefaultBranch = $true
	#       DefaultBranch        = "master"
	#   }
	# ==========================================================================
	RepositoryUpdate              = @{
		IncludeDefaultBranch = $false
		DefaultBranch        = ""
		ArchiveRoot          = ""
	}

	# ==========================================================================
	# Startup Tasks Configuration
	# ==========================================================================
	# Commands this machine runs on its own: at sign-in, at unlock, after waking from sleep, or
	# when a terminal opens. Tasks ships EMPTY, so nothing runs until Configuration.local.psd1
	# lists a task. Hashtables deep-merge (a Conditions entry of yours is added to Network below);
	# the Tasks array replaces wholesale.
	# → Consumer: Invoke-StartupTasks and Invoke-StartupTask (run the tasks),
	#   Get-StartupTaskDefinitions (reads and validates Tasks), Test-StartupCondition (Conditions),
	#   Set-StartupTasks (the scheduled tasks behind SignIn / Unlock / Wake - run it, or Bootstrap,
	#   when the first task of one of those triggers is added), Register-StartupTaskPromptCheck
	#   (TerminalOpen tasks that run once per day)
	#
	# KEYS:
	# - Tasks         : The startup tasks, run in the order they are written. Each is a hashtable -
	#                   its keys are exactly the parameters of Invoke-StartupTask:
	#     Name          : Required, unique. Letters, digits, "-" and "_".
	#     Command       : The command line to run, as typed at a prompt (aliases work). Without
	#                     one the task just opens a terminal.
	#     Trigger       : Required. One or several of "SignIn", "Unlock", "Wake", "TerminalOpen".
	#                     Nothing runs before sign-in.
	#     Machine       : Machine scope ("PC/Laptop"), as everywhere else. Absent => every machine.
	#     Hostname      : One or several computer names. With Machine, both must match.
	#     Requires      : Names of Conditions entries the task waits for.
	#     Window        : "Tab" (default) or "Hidden". A TerminalOpen run is always inline, in the
	#                     shell that just opened.
	#     KeepOpen      : "OnFailure" (default), "Always" or "Never" - whether the task's tab stays.
	#     Parallel      : $true => start it and go on to the next task without waiting.
	#     Frequency     : "EveryTime" (default), "OncePerBoot", "OncePerDay" or "Interval", with
	#                     DayStartHour (0-23, default 6) and IntervalHours (default 24). Only a run
	#                     that succeeded counts, so a failed or skipped task is due again.
	#     Elevation     : Absent => unelevated; a command that asks for Administrator fails at once.
	#                     "Relaunch" => such a command reruns itself in an Administrator tab.
	#                     "Prompt"   => the task starts elevated (one Windows consent dialog).
	#                     "Silent"   => no dialog: Set-StartupTasks copies the command into an
	#                                   elevated scheduled task. It is a standing way to run that
	#                                   command as Administrator - use it deliberately.
	#     Timeout       : Seconds the runner waits before it moves on (default 600, 0 => no limit).
	#     Enabled       : $false parks the task.
	# - Conditions    : Named tests a task can require: Name = @{ Test; Timeout; Interval }. Test is
	#                   a command line that is met when its output is truthy, like an `if`; for a
	#                   program whose exit code is the answer, end it with `$LASTEXITCODE -eq 0`.
	#                   Timeout (default 60) and Interval (default 2) are seconds. A TerminalOpen
	#                   run tests once and never waits. Network ships as the example.
	# - FailureReport : "Tab" (default) => after a SignIn / Unlock / Wake run in which a task
	#                   failed, was skipped or timed out, one terminal tab lists them. "None" => only
	#                   the log.
	#
	# Example (Configuration.local.psd1):
	#   Startup = @{
	#       Conditions = @{
	#           MyVpn = @{ Test = 'myvpn status *> $null; $LASTEXITCODE -eq 0'; Timeout = 120 }
	#       }
	#       Tasks      = @(
	#           @{ Name = "RepositoryUpdate"; Command = "Update-Repositories -All -NoClone -Quiet"
	#              Trigger = @("SignIn", "TerminalOpen"); Frequency = "OncePerDay"
	#              Requires = @("Network"); Window = "Hidden"; Parallel = $true }
	#           @{ Name = "MyWorkspace"; Command = "Open-Workspace MyWorkspace"; Trigger = "SignIn"
	#              Hostname = "LAPTOP-PERSONAL"; Requires = @("MyVpn") }
	#       )
	#   }
	# ==========================================================================
	Startup                       = @{
		Tasks         = @()
		Conditions    = @{
			Network = @{
				Test     = '[bool](Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.IPv4Connectivity -eq "Internet" -or $_.IPv6Connectivity -eq "Internet" })'
				Timeout  = 60
				Interval = 2
			}
		}
		FailureReport = "Tab"
	}

	# ==========================================================================
	# Login Items Configuration
	# ==========================================================================
	# Apps that start when this user signs in - the Windows twin of Foundation's login-items.conf.
	# Ships EMPTY; the array replaces wholesale in Configuration.local.psd1.
	# → Consumer: Set-LoginItems (bootstrap step LoginItems)
	#
	# Set-LoginItems adds each missing app as a value of the user's Run key
	# (HKCU\Software\Microsoft\Windows\CurrentVersion\Run). Items are only added, never removed or
	# changed: an app that already starts at sign-in under the same Name (any Run key or Startup
	# folder) is left alone, and an app that is not installed is skipped with a warning.
	#
	# KEYS (per entry):
	# - Path      : Required. The executable; takes {User}, {Dev}, {MachineType} and %VARIABLES%.
	# - Arguments : Optional. Windows has no generic hidden start, so pass the app's own switch
	#               ("--tray", "--minimized", "-silent").
	# - Name      : Optional. The Run value name; defaults to the file name of Path without extension.
	# - Machine   : Optional machine scope ("PC/Laptop"), as everywhere else. Absent => every machine.
	#
	# Example (Configuration.local.psd1):
	#   LoginItems = @(
	#       @{ Path = "C:\Program Files\MyApp\MyApp.exe"; Arguments = "--minimized" }
	#       @{ Path = "{User}\AppData\Local\MyTool\MyTool.exe"; Name = "MyTool"; Machine = "PC/Laptop" }
	#   )
	# ==========================================================================
	LoginItems                    = @()

	# ==========================================================================
	# Manual Apps Configuration
	# ==========================================================================
	# Apps that are in no package manager and have to be installed by hand. Bootstrap ends by naming
	# the ones missing on this machine, each with its link; nothing is downloaded or installed.
	# Ships EMPTY; the array replaces wholesale in Configuration.local.psd1.
	# → Consumer: Show-ManualApps (called at the end of Bootstrap)
	#
	# KEYS (per entry):
	# - Name          : Required. Shown in the reminder.
	# - Url           : Required. Where to get the app.
	# - InstalledName : Optional wildcard pattern for the name the app is registered under in
	#                   Windows' installed programs ("MyVpn*"). Absent => exactly Name.
	# - DetectionPath : Optional, instead of InstalledName: a file or folder that exists when the app
	#                   is installed, for an app that registers nothing. Takes {User}, {Dev},
	#                   {MachineType}, {AppData}, {RepoRoot} and %VARIABLES%.
	# - Machine       : Optional machine scope ("PC/Laptop"), as everywhere else. Absent => every machine.
	#
	# Example (Configuration.local.psd1):
	#   ManualApps = @(
	#       @{ Name = "MyVpn"; Url = "https://example.com/download"; InstalledName = "MyVpn*"; Machine = "PC/Laptop" }
	#       @{ Name = "MyTool"; Url = "https://example.com/tool"; DetectionPath = "{User}\Tools\MyTool\MyTool.exe" }
	#   )
	# ==========================================================================
	ManualApps                    = @()

	# ==========================================================================
	# Open-Project Configuration
	# ==========================================================================
	# ==========================================================================
	# Project Actions Configuration
	# ==========================================================================
	# Defines actions to be executed when opening each project via Open-Project.
	# Each project can have multiple actions executed in sequence.
	#
	# The menu lists the entries below in the order they are written - defining a project
	# here is what puts it in the menu, there is no separate project list.
	#
	# HOW TO ADD A NEW PROJECT:
	# 1. Add paths in PathTemplates.Projects
	# 2. Add entry here defining what happens when the project opens
	#
	# Supported Action Types:
	#   - Open-VSCode                       : Opens VS Code with folder parameter (-Folder)
	#   - Open-VisualStudio                 : Opens Visual Studio with solution parameter (-Solution)
	#   - Open-ProjectTerminals-Or-RunProject : Opens terminals OR runs project based on RunApp flag
	#   - Run-Project                       : Runs project with project parameter (-Project)
	#   - Open-Browser                      : Opens Browser with group parameter (-Groups)
	#
	# Parameter Format:
	#   - For simple parameters: @{ Folder = "FolderName" }
	#   - For no parameters:     @{} or omit Parameters key
	#   - For boolean/switch:    @{ RunApp = $true }
	#
	# Special Parameters:
	#   - {ProjectName}: Automatically replaced with the current project name
	#   - This allows reusing the same action config across similar projects
	#
	# Example:
	#   "MyProject" = @(
	#       @{ Action = "Open-VisualStudio"; Parameters = @{ Solution = "{ProjectName}" } }
	#       @{ Action = "Open-VSCode"; Parameters = @{ Folder = "{ProjectName}" } }
	#       @{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "{ProjectName}" } }
	#   )
	# ==========================================================================
	ProjectActions                = @(
		# DefaultProject = @(
		# 	@{ Action = "Open-Obsidian"; Parameters = @{ Default = $true } }  # no CurrentWorkspace here, so skip the menu
		# 	@{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") } }
		# )
		@{ WinuX = @(
				@{ Action = "Open-VSCode"; Parameters = @{ Folder = "{ProjectName}" } }
				@{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "{ProjectName}" } }
			)
		}

		@{ ExampleProject = @(
				#@{ Action = "Open-VisualStudio"; Parameters = @{ Solution = "{ProjectName}" } }
				@{ Action = "Open-VSCode"; Parameters = @{ Folder = "{ProjectName}" } }
				@{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "{ProjectName}" } }
				# Bring up only the configured Docker Compose stack (no API/UI) instead:
				#@{ Action = "Start-Containers" }
			)
		}

		@{ Server = @(
				@{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "{ProjectName}" } }
			)
		}
	)

	# ==========================================================================
	# Run-Project Configuration
	# ==========================================================================
	# Defines which projects can be run and their startup commands.
	# Used by Run-Project function and Open-ProjectTerminals-Or-RunProject action.
	#
	# HOW TO ADD A RUNNABLE PROJECT:
	# 1. Add an entry to RunnableProjectMappings with a Name and its Commands
	# 2. Key each command by the ProjectTerminals path it belongs to
	#
	# The menu lists the mappings in the order they are written here - there is no
	# separate runnable-project list to keep in sync.
	#
	# HOW TO RUN A PROJECT:
	# - Run-Project                    # Interactive menu to select project
	# - Run-Project ExampleProject     # Runs specific project
	# - Open-Workspace Server ExampleProject run  # Opens workspace and runs project
	#
	# Supported Commands:
	# - "dnr"          : DotnetRun (dotnet run)
	# - "dnbr"         : DotnetBuildAndRun (dotnet build + run)
	# - "nir"          : NpmInstallAndStart (npm install + npm start)
	# - "npm run dev"  : Direct npm command
	# A path with no command in the table just gets its terminal tab, nothing run in it.
	# ==========================================================================
	DefaultDatabaseProvider       = "PostgreSQL"

	# Optional Run-Project steps, resolved like KillAll.Steps: each entry is a plain
	# boolean or a per-machine-type hashtable with a Default fallback, and
	# Run-Project -Skip / -Include override config per invocation.
	# → Docker : resolve the project's Docker Compose source and start containers
	#            before the project runs. On by default (inert unless a project
	#            mapping declares DatabaseProviders or UsesDocker); set $false if
	#            your databases run locally and Docker is not part of your setup.
	RunProject                    = @{
		Steps = @{
			Docker = $true
		}
	}

	# Docker Compose stacks by name. Used two ways:
	# - Start-Containers: the menu source. One entry = on/off switch (no menu);
	#   several = multi-select menu. Any stack qualifies, not just databases.
	# - Run-Project: database providers map onto these stacks via the provider name
	#   (Resolve-ProjectDockerCompose), so containers start before a project runs.
	# Values resolve relative to MachineSpecificPaths.DockerDirectory; absolute
	# paths are used as-is. These compose files are NOT committed to individual
	# project repos - they live in WinuX/Docker/.
	DockerComposeFiles            = @{
		PostgreSQL = "docker-compose.postgresql.yml"
	}

	# Timeouts (in seconds) for DockerWizard's polling loops. Raise StartSeconds on
	# machines where Docker Desktop takes longer to boot. Omitted keys fall back to
	# these same built-in defaults.
	DockerTimeouts                = @{
		StartSeconds   = 180 # wait for the daemon to become ready after a start
		StopSeconds    = 60  # wait for a graceful shutdown before force-cleanup escalates
		CleanupSeconds = 30  # wait for a partial-state cleanup before starting anyway
	}

	# What Docker-Cleanup does when the Docker daemon is not running:
	#   "Ask"    => ask whether to start Docker, Enter meaning Yes (default; also used
	#               for an empty or unknown value)
	#   "Always" => start Docker without asking
	#   "Never"  => warn and return without starting anything
	# Docker is started through DockerWizard, so DockerTimeouts.StartSeconds applies.
	DockerCleanupStartMode        = "Ask"

	# Docker maintenance actions offered by Docker-Cleanup. Each entry:
	# - Name                : menu label (also accepted directly: Docker-Cleanup "<Name>")
	# - Description         : optional - one sentence shown before the confirmation
	# - Command             : PowerShell command line to run
	# - PreviewCommand      : optional - command whose output lists what the action would
	#                         stop or remove; an empty list skips the action ("nothing to do")
	# - ConfirmationMessage : optional - when present, the action only runs after an
	#                         explicit "Yes" on a red confirmation prompt (Enter cancels)
	# The menu adds an "All" option that runs every entry. Selected entries always run in
	# the order listed here, so keep stops and container deletes before images and volumes.
	# Override this list wholesale in Configuration.local.psd1 to add your own actions.
	DockerCleanupActions          = @(
		@{ Name              = "Stop all containers";
			Description         = "Stops every running container.";
			Command             = 'docker ps -q | ForEach-Object { docker stop $_ }';
			PreviewCommand      = 'docker ps --format "{{.Names}} ({{.Image}})"';
			ConfirmationMessage = "Are you sure you want to stop all running containers?"
		}
		@{ Name              = "Delete all containers";
			Description         = "Force-removes every container, running or stopped.";
			Command             = 'docker ps -aq | ForEach-Object { docker rm -f $_ }';
			PreviewCommand      = 'docker ps -a --format "{{.Names}} ({{.Image}}, {{.Status}})"';
			ConfirmationMessage = "Are you sure you want to delete ALL containers?"
		}
		@{ Name              = "Delete all images";
			Description         = "Force-removes every image, including ones a container still uses.";
			Command             = 'docker images -aq | Select-Object -Unique | ForEach-Object { docker rmi -f $_ }';
			PreviewCommand      = 'docker images -a --format "{{.Repository}}:{{.Tag}} ({{.ID}}, {{.Size}})"';
			ConfirmationMessage = "Are you sure you want to delete ALL images?"
		}
		@{ Name              = "Delete all volumes";
			Description         = "Removes every volume, named and anonymous, with the data in it.";
			Command             = 'docker volume ls -q | ForEach-Object { docker volume rm $_ }';
			PreviewCommand      = 'docker volume ls --format "{{.Name}} ({{.Driver}})"';
			ConfirmationMessage = "Are you sure you want to delete ALL volumes?"
		}
		@{ Name              = "Prune networks and build cache";
			Description         = "Removes custom networks no container uses, and the whole build cache.";
			Command             = 'docker network prune -f; docker builder prune -a -f';
			PreviewCommand      = 'docker network ls --filter type=custom --format "network: {{.Name}}"; docker system df --format "{{.Type}}: {{.Size}}" | Where-Object { $_ -like "Build Cache:*" -and $_ -notlike "*: 0B" }';
			ConfirmationMessage = "Are you sure you want to prune unused networks and the build cache?"
		}
	)

	# Commands is keyed by the ProjectTerminals path the command runs in, so a command
	# lives next to the path it belongs to and no two lists have to line up by position.
	# A path that is not named here opens its terminal tab with nothing run in it.
	#
	# Both DotnetRun (dnr) and DotnetBuildAndRun (dnbr) are supported
	RunnableProjectMappings       = @(
		@{ Name   = "WinuX";
			Commands = @{ DOCS = "npx docsify-cli serve" }
		}
		@{ Name            = "ExampleProject";
			Commands          = @{ API = "dnr"; UI = "nir" };
			DatabaseProviders = @("PostgreSQL");
		}
	)

	# ==========================================================================
	# Publish-Project Configuration
	# ==========================================================================
	# Builds deployment packages: one folder per profile holding {Profile}-api.zip
	# (dotnet publish of the API) and {Profile}-ui.zip (npm build of the UI).
	# → Consumers: Publish-Project (alias pp), DotnetPublish (dnp, = -Part Api) and
	#   NpmRunBuild (nrb, = -Part Ui), through Get-PublishProjectSettings and
	#   Resolve-PublishProjectSteps.
	#
	# HOW IT FINDS THE PROJECT:
	# - Publish-Project ExampleProject : the API and UI folders come from
	#   PathTemplates.Projects.ExampleProject.Api / .Ui (a node nested under a group,
	#   Projects.<Group>.<Name>, is found by name; set BasePath = "Projects.MyOrg.MyProject"
	#   in the project's entry when the names differ).
	# - Publish-Project (no name)      : the solution around the current folder for the
	#   API, and the npm project under the current git root for the UI.
	#
	# PROFILES:
	# - API profiles are the Properties\PublishProfiles\*.pubxml names of the project.
	#   Publish profiles, appsettings.<Profile>.json and env\.env.<Profile> belong to
	#   each project - they never live here.
	# - In an All run each profile's UI builds under the same name; a profile without
	#   a UI env file packages the API only (with a warning).
	# - -Part Ui takes its profiles from the UiProfiles env files, or the build:*
	#   scripts of a UI without env files.
	#
	# Defaults (every key can be overridden per project in Projects below):
	# - OutputRoot, PackageFolder : where the package folder goes. PackageFolder must name
	#   a folder inside OutputRoot - an All run empties it before writing.
	# - Archive                   : $true writes zips; $false writes folders instead.
	# - ApiName, UiName           : part names without extension (".zip" is added when
	#   archiving). An empty name writes that part straight into the package folder; an
	#   All run with both names empty is refused.
	# - ZipLayout, ZipRoot        : "Flat" (files at the zip's top level) or "Wrapped"
	#   (everything under one ZipRoot folder).
	# - NameTransform             : "None", "Kebab" or "Lower"; applies to {Profile} in
	#   the names above only, never to the profile passed to dotnet publish or --mode.
	# - DateFormat                : the format of {Date}.
	# - UiInstall                 : run once per run ("npm ci" becomes "npm install"
	#   when the UI has no package-lock.json). An npm install is skipped when
	#   node_modules is newer than package.json and the lockfile; an "npm ci" that fails
	#   with a system error while node_modules exists is retried once as
	#   "npm install --no-save" (a lockfile out of sync still stops the run).
	# - UiBuild                   : the UI build command. Without a UiBuild of the
	#   project's own: --mode when the UI has env\.env.<Profile>, otherwise a menu of
	#   its build* scripts. A per-profile table is accepted:
	#     UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }
	# - UiOutput, UiMarker        : the build output folder and the file it must hold.
	# - UiProfiles, UiExclude     : env file globs, and folders npm discovery skips.
	# - ApiKeep, ApiPrune         : appsettings files kept / deleted in the API output.
	#   {Environment} is the EnvironmentName the profile's .pubxml sets (the profile name
	#   when it sets none), so a profile "My Client Test" publishing for "my-client-test"
	#   keeps appsettings.my-client-test.json.
	# - ApiMarker                 : the file the API output must hold.
	# - UiRequire                 : files the UI build needs, relative to the UI folder
	#   (for example "env\.env.{Profile}.local" for values baked in at build time).
	#   Checked for every selected profile before anything builds: the UI of a profile
	#   with a missing file is not built (a Ui run fails it, an All run packages the
	#   API only). Empty by default.
	#
	# Tokens: {Profile}, {Project}, {Part} (api / ui), {Date}, {Version} (the names
	# above only: the <Version> of the API project for the API part, the package.json
	# version for the UI part), {Environment} (ApiKeep, ApiMarker, UiBuild and
	# UiRequire: the EnvironmentName of the profile's .pubxml, else the profile name)
	# and the path tokens {Desktop}, {Dev}, {User}, {MachineType}, {RepoRoot},
	# {AppData}. An unknown token, or one without a value, is an error.
	#
	# Steps (each a boolean or a per-machine-type hashtable with a Default; override
	# per run with -Skip / -Include):
	# → InstallDependencies : run UiInstall before the first UI build.
	# → PruneAppSettings    : delete the ApiPrune files that ApiKeep does not name.
	# → UiRequire           : check the UiRequire files before anything builds.
	# → VerifyMarkers       : require ApiMarker / UiMarker.
	# → OpenFolder          : "Ask" prompts after the run; $true opens; $false never.
	#
	# Examples (in Configuration.local.psd1):
	#   @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}" } }        # a script-per-env UI
	#   @{ MyProject  = @{ BasePath = "Projects.MyOrg.MyProject" } }      # a nested Projects node
	#   @{ MyProject  = @{ UiRequire = @("env\.env.{Profile}.local") } }  # an untracked env file per profile
	#   @{ MyProject  = @{ ApiName = "{Profile}-api-{Version}"; UiName = "{Profile}-ui-{Version}" } }
	#   @{ MyProject  = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }
	#                                                    # the previous DotnetPublish folder layout
	# ==========================================================================
	PublishProject                = @{
		Defaults = @{
			OutputRoot    = "{Desktop}"
			PackageFolder = "{Profile}-package"
			Archive       = $true
			ApiName       = "{Profile}-api"
			UiName        = "{Profile}-ui"
			ZipLayout     = "Flat"                                  # Flat | Wrapped
			ZipRoot       = "{Profile}-{Part}"                      # used by Wrapped
			NameTransform = "None"                                  # None | Kebab | Lower
			DateFormat    = "yyyy_MM_dd"
			UiInstall     = "npm ci"
			UiBuild       = "npm run build -- --mode {Profile}"
			UiOutput      = "dist"
			UiProfiles    = @("env\.env.*", ".env.*")
			UiExclude     = @("e2e", "docs")
			ApiKeep       = @("appsettings.json", "appsettings.{Environment}.json")
			ApiPrune      = @("appsettings*.json")
			ApiMarker     = "web.config"
			UiMarker      = "index.html"
			UiRequire     = @()
		}
		Steps    = @{ InstallDependencies = $true; PruneAppSettings = $true; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask" }
		# Ordered list of single-key hashtables, one per project; an empty entry uses the
		# Defaults and the project's Projects.<Name>.Api / .Ui paths. A project missing here
		# still publishes with the Defaults when its paths are configured.
		Projects = @(
			@{ ExampleProject = @{} }
		)
	}

	# ==========================================================================
	# Workspace Configuration
	# ==========================================================================
	# Workspace opened when [Enter] is pressed with no input at the Open-Workspace menu.
	# Must name an entry in WorkspaceActions below - Open-Workspace only advertises the
	# default in its prompt when that entry exists. Set to "" to drop the offer entirely:
	# the prompt then reads "press [Enter] to cancel" and [Enter] exits without opening
	# anything. Only the interactive [Enter] uses this; a mistyped "Open-Workspace Wrkspce"
	# still exits rather than silently opening the default.
	DefaultWorkspace              = "Default"

	# ==========================================================================
	# Obsidian
	# ==========================================================================
	# → Consumers: Open-Obsidian (DefaultWorkspace, Vault), Git-Obsidian (GitEndLocation)
	# Open-Obsidian drives Obsidian through its official command line interface (Obsidian 1.12.4+;
	# enable it once per machine under Settings > General > Advanced > Command line interface or
	# with Enable-ObsidianCli, and put "%LOCALAPPDATA%\Programs\obsidian" on PATH via
	# AutoPathAdditions). Inside a workspace open it loads the Obsidian workspace named like the WinuX workspace when the vault has one;
	# `Parameters = @{ Workspace = "Name" }` on the action overrides that.
	#   DefaultWorkspace - Obsidian workspace to load on a cold start when nothing else resolves.
	#                      Empty = leave Obsidian where it was (or to plugins such as Homepage).
	#   Vault            - Vault name for the CLI. Empty = the leaf folder of
	#                      PathTemplates.ObsidianDirectory.
	#   GitEndLocation   - Where the shell ends up after Git-Obsidian:
	#                        "Current" => back in the folder it was called from (default)
	#                        "Vault"   => in the vault directory, where the git commands ran
	# Deep-merges: set only the key you need in Configuration.local.psd1.
	Obsidian                      = @{
		DefaultWorkspace = ""
		Vault            = ""
		GitEndLocation   = "Current"
	}

	# ==========================================================================
	# Workspace Benchmark (Opt-In)
	# ==========================================================================
	# → Consumer: Open-Workspace (records through Write-WorkspaceBenchmark, shows
	#   through Get-WorkspaceBenchmark -Formatted)
	#
	# Measures every workspace open: each configured action is timed, the phase
	# clock Set-WorkspaceWindowLayout publishes (Preamble, Desktops, FancyZones,
	# Wait, Normalize, Position, Snap, Verify, Retry, Save) is read back, and one
	# row per workspace is appended to WorkspaceBenchmark.csv next to the session
	# logs. Off by default - a vanilla install measures nothing and prints exactly
	# what it printed before.
	#
	#   Enabled - $true records the row and shows the result after every open.
	#   Display - what the end of an open shows:
	#               "Table" => the workspace's recent runs as a table
	#                          (Get-WorkspaceBenchmark -Workspace <name> -Formatted)
	#               "Line"  => one "Timing [Workspace] => ..." line
	#               "None"  => record only
	#   Last    - how many recent runs the Table display shows.
	#   Source  - stamped on every row written while set; leave it out. Measure-WorkspaceOpen
	#             sets it for the duration of an experiment so Get-WorkspaceBenchmark can
	#             leave the experiment's rows out of the everyday history.
	#
	# Hashtables deep-merge, so opting in from Configuration.local.psd1 needs only
	# the flag; Display and Last fall through to the values below:
	#   WorkspaceBenchmark = @{ Enabled = $true }
	# ==========================================================================
	WorkspaceBenchmark            = @{
		Enabled = $false
		Display = "Table"
		Last    = 10
	}

	# ==========================================================================
	# Default VS Code Workspace Per Workspace
	# ==========================================================================
	# Optional. Maps an Open-Workspace name to a .code-workspace file (base name, no
	# extension) under Projects.Self.VSCodeWorkspaces (<repo>\VSCode\Workspaces). When set,
	# opening that workspace opens the .code-workspace in VS Code IN PLACE OF the project
	# folder; a layout entry with ProcessName 'Code' matches the workspace window as it
	# matches the folder window. A command-line "-VSCodeWorkspace <name>" overrides this; a bare
	# "-VSCodeWorkspace" (no value) shows a Resolve-Selection menu of available workspaces.
	# Empty => plain project-folder behaviour (the default).
	#
	# Example:
	#   DefaultVSCodeWorkspaces = @{ WinuX = "MyWorkspace" }
	# ==========================================================================
	DefaultVSCodeWorkspaces       = @{}

	# ==========================================================================
	# VS Code Profiles
	# ==========================================================================
	# → Consumers: Deploy-VSCodeProfiles, Export-VSCodeProfile (through Resolve-VSCodeProfilesConfig)
	#
	# VS Code profiles kept in the repository and deployed by Deploy-VSCodeProfiles (opt in
	# via BootstrapConfig.Steps.VSCodeProfiles). Root holds one folder per Catalogue entry with
	# any of settings.json, keybindings.json (keybindings.windows.json wins on Windows when
	# present), tasks.json, snippets\ and extensions.txt (one extension id per line, `#`
	# comments, optional @version pin). Deploy links the files into the VS Code profile the
	# entry deploys onto and installs the listed extensions; Export-VSCodeProfile captures a
	# live profile back into its folder.
	#
	# Root         : the profile folders ({RepoRoot}, {User} and {AppData} expand here)
	# Extensions   : local extensions - one unpackaged extension folder (with a package.json)
	#                each, such as a colour theme of your own. Deploy links every one into
	#                VS Code's extensions folder as <publisher>.<name>-<version>, so VS Code
	#                loads it straight from the repository; it is never installed from the
	#                Marketplace and never pruned. Nothing is linked while the folder is missing.
	# UserData     : VS Code's user data folder - its root is the Default profile
	# SettingsSync : $false installs extensions with --do-not-sync, so Settings Sync leaves
	#                them alone; $true installs them normally and lets Sync carry them too
	# Prune        : $true uninstalls extensions extensions.txt does not name (-Prune per run)
	# Catalogue    : ordered entries; Target is the VS Code profile an entry deploys onto
	#                (defaults to the entry name; "Default" is VS Code's built-in profile)
	# Deploy       : per machine type, the catalogue entries it deploys; Default covers any
	#                machine type not listed
	#
	# Ships with an empty catalogue - Deploy-VSCodeProfiles no-ops until a fork adds one in
	# Configuration.local.psd1, e.g.:
	#   Catalogue = @(
	#       @{ MyProfile = @{ Target = "Default" } }
	#       @{ Writing = @{} }
	#   )
	#   Deploy = @{ Default = @("MyProfile"); Work = @("MyProfile", "Writing") }
	# ==========================================================================
	VSCodeProfiles                = @{
		Root         = "{RepoRoot}\VSCode\Profiles"
		Extensions   = "{RepoRoot}\VSCode\Extensions"
		UserData     = "{AppData}\Code\User"
		SettingsSync = $false
		Prune        = $false
		Catalogue    = @()
		Deploy       = @{
			Default = @()
		}
	}

	# ==========================================================================
	# Workspace Actions Configuration
	# ==========================================================================
	# Defines actions to be executed when opening each workspace via Open-Workspace.
	# Each workspace can have multiple actions executed in sequence.
	#
	# The menu lists the entries below in the order they are written - defining a workspace
	# here is what puts it in the menu, there is no separate workspace list.
	#
	# HOW TO ADD A NEW WORKSPACE:
	# 1. Add entry here defining what happens when the workspace opens
	# 2. Create a layout file in Layouts/{MachineType}/{WorkspaceName}_{MachineType}.psd1
	# 3. Run: Visualize-Layouts -Layout "{WorkspaceName}_{MachineType}" -Update
	#
	# HOW TO OPEN A WORKSPACE:
	# - Open-Workspace                    # Interactive menu to select workspace
	# - Open-Workspace WinuX              # Opens specific workspace
	# - Open-Workspace MyWorkspace MyProject     # Opens workspace with specific project
	# - Open-Workspace MyWorkspace MyProject run # Opens workspace and runs the project
	#
	# Supported Action Types:
	#   - Open-Obsidian               : Opens Obsidian vault
	#   - Open-Acrobat                : Opens Acrobat with PDF group parameter (-Pdf)
	#   - Open-Browser                : Opens Browser with optional group parameter (-Groups)
	#   - Open-Project                : Opens project (uses -Project, -RunApp from caller)
	#   - Open-ProjectSwagger         : Opens the active project's Swagger UI tab, if it has one
	#                                   (opt-in; declare AFTER Open-Project and Open-Browser with
	#                                   Parameters = @{ Project = "{SelectedProjects}" })
	#   - Open-DBeaver                : Opens DBeaver database tool
	#   - Open-WhatsApp               : Opens WhatsApp Desktop
	#   - Open-Outlook                : Opens Outlook email client
	#   - Open-Discord                : Opens Discord
	#   - Send-WakeOnLan              : Wakes a machine via Wake-on-LAN
	#   - Set-WorkspaceWindowLayout   : Applies window layout for the workspace
	#   - Return                      : Exits workspace processing immediately
	#
	# Parameter Format:
	#   - For simple parameters: @{ Param1 = "Value1"; Param2 = "Value2" }
	#   - For array parameters:  @{ Groups = @("Group1", "Group2") }
	#   - For no parameters:     @{} or omit Parameters key
	#   - For boolean/switch:    @{ NoMenu = $true }
	#
	# PARAMETER FORWARDING:
	#   Open-Workspace supports intelligent parameter forwarding. Any extra parameters
	#   passed on the command line are automatically forwarded ONLY to actions that
	#   accept them. Parameters are filtered using PowerShell introspection (Get-Command).
	#
	#   Example: w MyWorkspace -Machine MyServer
	#     - Send-WakeOnLan receives -Machine MyServer (has $Machine parameter)
	#     - Open-Browser does NOT receive -Machine (filtered out automatically)
	#     - No errors, no function modifications needed!
	#
	#   This allows passing action-specific parameters without modifying every function.
	#
	# PROJECT CONTEXT ({SelectedProjects} token):
	#   A parameter whose FULL value is the literal "{SelectedProjects}" resolves at runtime
	#   to the explicit -Project argument, else to the projects picked by this workspace's
	#   Open-Project action, else to the projects resolved up front. When none exists the
	#   parameter is dropped, so the consuming action (e.g. Open-ProjectSwagger) simply no-ops.
	#
	# WORKSPACE NAME ({Workspace} token):
	#   "{Workspace}" anywhere in a value is the workspace's own name - in every workspace,
	#   plain ones included (e.g. WorkspaceName = "{Workspace}" for the layout action).
	#
	# PROJECT SCOPE AND PER-PROJECT PARAMETERS (Project / ProjectParameters keys):
	#   The project(s) of an open are known before anything launches: -Project on the command
	#   line, else the project menu (shown up front when the workspace's Open-Project action has
	#   no fixed project), else the fixed Open-Project projects.
	#   - Project = "A/B"                 : the action runs only when one of those projects is
	#                                       selected ("All" or absent = always).
	#   - ProjectParameters = @{ "A/B" = @{ <parameter overrides> } }
	#                                     : rows merged over Parameters like MachineParameters,
	#                                       after the machine tables; several selected projects
	#                                       apply their rows in selection order, the later wins.
	#   Tokens must be ProjectActions names; unknown tokens are reported and never match.
	#
	# MACHINE SCOPE AND PER-MACHINE PARAMETERS (Machine / LayoutMachine / MachineParameters /
	# LayoutMachineParameters keys, resolved by Resolve-WorkspaceActions):
	#   Every key takes the scope string Test-MachineTypeScope understands ("All", "PC", "PC/Laptop").
	#   Two axes:
	#   - Machine, MachineParameters             : the detected machine type ($global:MachineType) -
	#                                              identity-shaped, e.g. a Work-only Open-Outlook.
	#                                              Tokens must exist in ValidMachineTypes.
	#   - LayoutMachine, LayoutMachineParameters : the layout set Get-LayoutMachineType resolves
	#                                              (LayoutMachineTypeOverrides, else
	#                                              SmallDisplayMachineType on a small display, else the
	#                                              detected type) - display-shaped, for window counts
	#                                              that must agree with the layout file the layout
	#                                              action reads. Tokens may also be a
	#                                              LayoutMachineTypeOverrides value or the
	#                                              SmallDisplayMachineType (e.g. "Temp").
	#   SCOPES decide whether the action runs: absent or blank = every machine; an action runs only
	#   when both match; a workspace whose every action is scoped elsewhere is reported and skipped.
	#   TABLES vary one action that runs everywhere: @{ "<scope>" = @{ <parameter overrides> } }.
	#   Parameters is the default; every row whose scope covers this machine is deep-merged over a
	#   copy of it ("All" row first, then the other matching rows alphabetically, MachineParameters
	#   before LayoutMachineParameters so the layout set wins), and a parameter set to $null by a
	#   row is removed. The configured entry is never modified.
	#   Unknown tokens are reported with the workspace and action named, and never match.
	#
	#   Example - two Google windows on the PC's own layout set, one everywhere else, and Outlook
	#   only at work:
	#     @{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") }; LayoutMachineParameters = @{ PC = @{ Instances = 2 } } }
	#     @{ Action = "Open-Outlook"; Machine = "Work" }
	#     @{ Action = "Open-Project"; Parameters = @{ Project = "Client"; RunApp = $true }; MachineParameters = @{ "Laptop/Work" = @{ RunApp = $null } } }
	#
	# Special Cases:
	#   - Fullscreen: Applies full-screen FancyZone layout to all windows
	#   - Default: Actions when no workspace is selected (null/Enter selection)
	#   - Return action: Stops processing and exits (e.g., a workspace that ends after its first actions)
	#
	# TEMPLATED ENTRIES (WorkspaceTemplates below):
	#   Instead of an action list an entry may stamp out a template under its own name - every
	#   workspace keeps its own name, layout file, tracker entry and Obsidian workspace:
	#     @{ MyProject = @{ Template = "Project" } }
	#     @{ MyRepo = @{
	#             Template  = "Project"
	#             Variables = @{ Repository = "MyRepoDocs" }
	#             Overrides = @{ "Open-Browser" = @{ Parameters = @{ Groups = @("{Repository}", "AI") } } }
	#             Add       = @( @{ Action = "Open-Obsidian"; After = "Open-VSCode" } )
	#         }
	#     }
	#   - Variables : set or replace the template's variables for this workspace.
	#   - Overrides : keyed by template action Id, else by action name (must be unique). The value
	#                 merges over that action (Parameters, Machine, LayoutMachine, MachineParameters,
	#                 LayoutMachineParameters, Project, ProjectParameters): hashtables merge key by
	#                 key, lists replace, a parameter set to $null is removed; "<Action>" = $null
	#                 drops the action.
	#   - Add       : more actions, placed just before the template's first
	#                 Set-WorkspaceWindowLayout unless they carry Before = "<Id or action>" or
	#                 After = "<Id or action>".
	#   A command-line argument named like a template variable sets it for one open and is not
	#   forwarded: Open-Workspace MyRepo -Repository OtherGroup. Errors (unknown template, missing
	#   variable, ambiguous override, unknown {placeholder}, variable cycle, bad anchor) are
	#   logged at load and by Test-ConfigurationSchema; the workspace stays in the menu and opening
	#   it opens nothing. Add-Workspace -Name MyProject -Template Project writes the one-line form.
	#
	# GROUPS (optional): @{ Work = @( <workspaces> ) } - see the top of this file. "Open-Workspace Work"
	#   opens every workspace in it, one after another.
	#
	# Example:
	#   "MyWorkspace" = @(
	#       @{ Action = "Open-Obsidian" }
	#       @{ Action = "Open-Project"; Parameters = @{ Project = "MyProject" } }
	#       @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI", "GitHub") } }
	#       @{ Action = "Open-ProjectSwagger"; Parameters = @{ Project = "{SelectedProjects}" } }
	#       @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "MyWorkspace" } }
	#   )
	# ==========================================================================
	# TODO: Add support for a "universal" param which will then be sent to every action
	WorkspaceActions              = @(
		@{ Default = @(
				@{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google", "YouTube") } }
				@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Default" } }
				@{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
				@{ Action = "Terminate-WindowsTerminalTabs"; Parameters = @{ IncludeCurrent = $true } }
			)
		}

		# A group: the menu shows Samples (3), and the three workspaces inside it once it is open
		@{ Samples = @(
				@{ Example = @(
						@{ Action = "Open-Browser"; Parameters = @{ NoMenu = $true ; Instances = 33 } }
						@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Example" } }
						@{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
					)
				}

				@{ Fullscreen = @(
						@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Fullscreen" } }
						@{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
					)
				}

				@{ Empty = @(
						@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Empty" } }
						@{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
					)
				}
			)
		}

		# WinuX development, stamped out of the Project template below: the repository's GitHub
		# page on the left, VS Code on the right (FancyZones layout "One") on virtual desktop 1.
		# The terminal tab that launched the workspace is closed last (OnlyCurrent leaves every
		# other tab alive). Another repository is one more line: @{ MyRepo = @{ Template = "Project" } }
		# plus its browser group and its layout file.
		@{ WinuX = @{ Template = "Project" } }
	)

	# ==========================================================================
	# Workspace Templates
	# ==========================================================================
	# → Consumer: Resolve-WorkspaceTemplate (expanded at load by Expand-WorkspaceTemplates,
	#   again by Open-Workspace when the command line sets a variable)
	#
	# A template is the action list several workspaces share, written once:
	#   <Name> = @{
	#       Variables = @{ <variable> = <default> }    # optional
	#       Actions   = @( <ordinary action entries> )  # each may carry an optional Id
	#   }
	# A WorkspaceActions entry @{ MyProject = @{ Template = "<Name>" } } stamps it out under its
	# own name (see TEMPLATED ENTRIES above for Variables, Overrides and Add).
	#
	# Placeholders: "{Variable}" as a whole value receives the variable's value as it is (a list,
	# a hashtable, $true); inside a longer string it is replaced by the text of a scalar value.
	# {Workspace} is built in (the entry's name); defaults may reference it and other variables.
	# Reserved, never variables: Workspace, SelectedProjects, ProjectName, Dev, User, MachineType,
	# RepoRoot, AppData. Any other unknown {X} in a templated workspace is an error.
	#
	# Configuration.local.psd1 merges template by template: a local template replaces the base
	# template of the same name whole. Templates cannot extend other templates.
	WorkspaceTemplates            = @{
		# One repository = its browser group (named like the workspace unless Repository says
		# otherwise), its VS Code folder, and its layout file <Workspace>_<MachineType>.psd1.
		Project = @{
			Variables = @{ Repository = "{Workspace}" }
			Actions   = @(
				@{ Action = "Open-Browser"; Parameters = @{ Groups = @("{Repository}") } }
				@{ Action = "Open-VSCode"; Parameters = @{ Folder = "{Workspace}" } }
				@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "{Workspace}" } }
				@{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
				@{ Action = "Terminate-WindowsTerminalTabs"; Parameters = @{ OnlyCurrent = $true } }
			)
		}
	}

	# ==========================================================================
	# Acrobat Configuration
	# ==========================================================================
	AcrobatPdfGroups              = @(
		@{ "ExampleManuals" = @("Manuals.ExampleManual") }
	)

	# ==========================================================================
	# Taskbar Configuration
	#
	# Use Get-StartApps in PowerShell to determine AppID (AUMID or Path)
	# ==========================================================================
	# Taskbar pinned applications configuration. Used by Configure-Taskbar. Order of entries
	# determines pin order on the taskbar.
	#
	# Each row may carry a Machine scope, matched against the current machine type by
	# Test-MachineTypeScope (identical to the app CSVs' Machine column): "All" pins on every
	# machine, "Test" only on Test, "PC/Laptop" on PC or Laptop. Any type used here must exist
	# in ValidMachineTypes or it is reported as an unknown token. A row without a Machine key
	# (or a blank one) defaults to "All", so one list can drive every machine.
	#
	# A Path row may also carry an Aumid key for apps that register their own AppUserModelID
	# at runtime (Eclipse/SWT apps like DBeaver, some Java/Electron apps) and therefore open
	# as a second, separate taskbar icon instead of docking onto their pin. The row is then
	# pinned through a shortcut stamped with that identity (Set-ShortcutAumid), so the pin
	# and the running window group as one. See docs/winux/configuration/configuration-reference.md
	# (Taskbar Configuration) for how to discover an app's runtime AUMID.
	#
	# Ships empty - Configure-Taskbar leaves the taskbar pins exactly as they are
	# (no clearing, no pinning) until you opt in. Keep your real, machine-tagged
	# list in Configuration.local.psd1 - it replaces this array wholesale on merge.
	# See docs/winux/configuration/guides/bootstrap/add-new-machine.md.
	#
	# Example:
	#   TaskbarConfiguration = @(
	#       @{ Name = "WindowsTerminal"; Type = "AUMID"; Value = "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App"; Machine = "All" }
	#       @{ Name = "Firefox";      Type = "AUMID"; Value = "308046B0AF4A39CB";                              Machine = "All" }
	#       @{ Name = "VSCode";       Type = "AUMID"; Value = "Microsoft.VisualStudioCode";                    Machine = "All" }
	#       @{ Name = "DBeaver";      Type = "Path";  Value = "{User}\AppData\Local\DBeaver\dbeaver.exe";      Aumid = "DBeaver"; Machine = "All" }
	#       @{ Name = "FileExplorer"; Type = "AUMID"; Value = "Microsoft.Windows.Explorer";                    Machine = "All" }
	#       @{ Name = "WorkTool";     Type = "AUMID"; Value = "Contoso.Tool";                                  Machine = "PC/Work" }
	#   )
	# ==========================================================================
	TaskbarConfiguration          = @()

	# ==========================================================================
	# Browser Group Matching
	# ==========================================================================
	# Controls how Test-BrowserGroupAlreadyOpen decides whether a browser group
	# is already open by comparing configured URLs against visible window titles.
	#
	# HOW TO USE THIS SECTION:
	# - BrowserProcessNames:
	#   Add or override entries when the browser label passed to Open-Browser
	#   does not match the real process name (a browser you add whose executable
	#   is not named after it).
	# - KeywordExtraction.GenericWords:
	#   Add words that are too generic to identify a page reliably.
	# - KeywordExtraction.GenericSubdomains:
	#   Add technical wrapper subdomains that should not be treated as product
	#   names. Example: app.slack.com should prefer Slack, not App.
	# - KeywordExtraction.SpecialHostKeywords:
	#   Add branded aliases for hosts whose titles use a product name instead of
	#   the raw hostname. Example: mail.google.com -> gmail.
	# - KeywordExtraction.IgnoredPathSegments:
	#   Add path segments that should never become matching keywords.
	# - ExactTitle.SimpleHomepagePaths:
	#   Add homepage-like paths that should use exact title matching for provider
	#   homepages such as google.com or microsoft.com.
	# - NegativeMatching.KnownServiceSubdomains:
	#   List sibling products that must be excluded when checking a provider
	#   homepage. Example: google.com should not match Gemini or Calendar.
	# - ExactTitle.BrowserTitleSuffixPatterns:
	#   Regex suffixes stripped from titles before exact homepage comparisons.
	# - Matching:
	#   Tune these thresholds only when duplicate detection is consistently too
	#   strict or too permissive across multiple browser groups.
	# → Consumer: Test-BrowserGroupAlreadyOpen
	# ==========================================================================
	BrowserGroupMatching          = @{
		# Browser label -> actual process name.
		BrowserProcessNames = @{
			Chrome  = "chrome"
			Firefox = "firefox"
			Edge    = "msedge"
			Brave   = "brave"
		}

		# Keyword extraction rules applied to URL hosts, paths, and fragments.
		KeywordExtraction   = @{
			LocalhostHosts       = @(
				"localhost"
			)
			MinimumKeywordLength = 4
			GenericWords         = @(
				"new",
				"index",
				"home",
				"main",
				"page",
				"default",
				"app",
				"www",
				"chat"
			)
			GenericSubdomains    = @(
				"www",
				"app",
				"web",
				"login",
				"api",
				"cdn",
				"static",
				"m",
				"mobile"
			)
			IgnoredPathSegments  = @(
				"index.html"
			)
			SpecialHostKeywords  = @{
				"claude.ai"            = @("claude")
				"chat.openai.com"      = @("chatgpt", "openai")
				"gemini.google.com"    = @("gemini")
				"aistudio.google.com"  = @("aistudio")
				"mail.google.com"      = @("gmail")
				"perplexity.ai"        = @("perplexity")
				"homepage.example.com" = @("server")
			}
		}

		# Exact-title rules for provider homepages where generic domain keywords
		# alone would be too permissive.
		ExactTitle          = @{
			HomepageIndicatorSubdomains = @(
				"www"
			)
			SimpleHomepagePaths         = @(
				"",
				"index.html",
				"index.htm",
				"search"
			)
			BrowserTitleSuffixPatterns  = @(
				'\s*[-—]\s*(Mozilla\s+)?Firefox\s*$',
				'\s*[-—]\s*Google\s+Chrome\s*$',
				# Edge embeds a zero-width space (U+200B) before the regular space in
				# "Microsoft Edge" - U+200B is not \s, so \W{1,2} covers both variants.
				'\s*[-—]\s*Microsoft\W{1,2}Edge\s*$',
				'\s*[-—]\s*Opera.*$',
				'\s*[-—]\s*Brave\s*$'
			)
		}

		# Shared-provider services that should be excluded when checking a naked
		# provider homepage such as google.com.
		NegativeMatching    = @{
			KnownServiceSubdomains = @{
				"google"    = @(
					"gemini",
					"drive",
					"docs",
					"sheets",
					"slides",
					"maps",
					"mail",
					"calendar",
					"photos",
					"meet",
					"chat",
					"keep",
					"translate",
					"news",
					"play",
					"aistudio",
					"colab",
					"cloud",
					"analytics",
					"adsense",
					"ads",
					"flights",
					"shopping",
					"classroom",
					"books",
					"scholar",
					"earth",
					"fonts",
					"console",
					"assistant"
				)
				"microsoft" = @(
					"outlook",
					"teams",
					"sharepoint",
					"onedrive",
					"onenote",
					"excel",
					"word",
					"powerpoint",
					"forms",
					"planner",
					"dynamics",
					"azure",
					"copilot"
				)
				"apple"     = @(
					"music",
					"icloud",
					"maps",
					"news",
					"books",
					"podcasts",
					"fitness"
				)
				"amazon"    = @(
					"prime",
					"music",
					"kindle",
					"aws",
					"photos",
					"alexa",
					"audible"
				)
			}
		}

		# Confidence thresholds and regex patterns used during title matching.
		Matching            = @{
			ProblemLoadingPagePattern          = "(?i)problem.{0,10}loading.{0,10}page"
			MinimumAcceptedScore               = 4
			WordBoundaryScoreMultiplier        = 2
			SlugScoreMultiplier                = 1
			HighConfidencePrimaryKeywordLength = 6
			MultiUrlSecondaryOnlyThreshold     = 3
		}

		# Tab-aware group check (Universal.Browsers.<Name>.TabAware = $true): Repair-BrowserGroupTab,
		# Find-BrowserTabForUrl, Sync-BrowserLayoutTab.
		TabAware            = @{
			# How long one read of a window's tab strip keeps retrying while the browser builds
			# its accessibility tree (it builds it lazily, per window).
			TabReadMilliseconds = 1000
			# How long to wait for a tab opened into a group's window to show its page title.
			NewTabLoadSeconds   = 10
			# URL prefix -> text the URL's tab title must hold, for pages of one site that only a
			# title word tells apart (two mail accounts: /mail/u/0/ and /mail/u/1/ both show
			# "Inbox"). A URL starting with a prefix matches only a tab whose title holds its text.
			# Example: "https://mail.example.com/mail/u/0/" = "you@example.com"
			TitleHints          = @{}
			# Hosts whose URLs name a repository as owner/repo. A tab matches such a URL only when
			# its title holds "owner/repo" - never on the owner or the host name alone. The first
			# path segments listed under ReservedOwners are site pages, not owners.
			RepositoryHosts     = @{
				"github.com" = @{
					ReservedOwners = @(
						"orgs",
						"settings",
						"marketplace",
						"features",
						"topics",
						"sponsors",
						"apps",
						"notifications",
						"explore",
						"search",
						"login",
						"pulls",
						"issues",
						"new",
						"codespaces",
						"dashboard",
						"trending",
						"discussions"
					)
				}
			}
		}
	}

	# ==========================================================================
	# Browser Groups
	# ==========================================================================
	# Hierarchical Browser URL group configurations. Used by Open-Browser.
	# Supports unlimited nesting depth with group → subgroup → URL structure.
	#
	# HOW TO OPEN BROWSER GROUPS:
	# - Open-Browser                      # Interactive menu to select groups
	# - Open-Browser AI                   # Opens all URLs in the AI group
	# - Open-Browser AI,GitHub            # Opens multiple groups
	# - Open-Browser ChatGPT              # Opens specific named URL directly
	# - Open-Browser -Private AI          # Opens in private/incognito mode
	#
	# NAME UNIQUENESS REQUIREMENT:
	# Names must be unique across ALL groups! If "Profile" exists in both
	# Personal and Firm subgroups, Open-Browser Profile will only open the
	# last one processed. Use unique names like "PersonalProfile", "FirmProfile".
	#
	# URL FORMATS:
	# 1. Simple string (group with raw URLs):
	#    @{ Google = @( "https://www.google.com/" ) }
	#
	# 2. Named URL (for direct access by name):
	#    @{ AI = @( @{ Name = "ChatGPT"; Url = "https://chat.openai.com/" } ) }
	#
	# 3. Nested groups (for organization):
	#    @{ GitHub = @(
	#        @{ Personal = @(
	#            @{ Name = "PersonalProfile"; Url = "https://github.com/UserName" }
	#        )}
	#        @{ Work = @(
	#            @{ Name = "WorkProfile"; Url = "https://github.com/WorkOrg" }
	#        )}
	#    )}
	#
	# 4. Mixed array (named URLs alongside nested sub-groups):
	#    @{ Server = @(
	#        @{ Name = "Homepage"; Url = "https://homepage.example.com" }
	#        @{ Name = "Hypervisor"; Url = "https://hypervisor.example.com" }
	#        @{ MediaStack = @(
	#            @{ Name = "ServiceB"; Url = "https://serviceb.example.com" }
	#            @{ Name = "ServiceA"; Url = "https://servicea.example.com" }
	#        )}
	#    )}
	#
	# Order matters for tab-aware browsers: a group's URLs are kept as its window's first tabs
	# in the order listed here, with the first URL's tab active.
	#
	# Example:
	#   BrowserGroups = @(
	#       @{ AI = @(
	#           @{ Name = "ChatGPT"; Url = "https://chat.openai.com/" }
	#           @{ Name = "Claude";  Url = "https://claude.ai/new" }
	#       )}
	#       @{ Dev = @(
	#           @{ Name = "GitHub"; Url = "https://github.com/" }
	#       )}
	#   )
	# ==========================================================================
	BrowserGroups                 = @(
		@{ Google = @(
				"https://www.google.com/"
			)
		}

		@{ AI = @(
				@{ Name = "Gemini"; Url = "https://gemini.google.com/" }
				@{ Name = "GoogleAiStudio"; Url = "https://aistudio.google.com/prompts/new_chat" }
				@{ Name = "Perplexity"; Url = "https://www.perplexity.ai/" }
				@{ Name = "ChatGPT"; Url = "https://chat.openai.com/" }
				@{ Name = "Claude"; Url = "https://claude.ai/new" }
			)
		}

		# Example self-hosted dashboard. Replace these with YOUR OWN services - public
		# reverse-proxy domains and/or LAN addresses. Demonstrates the nested DomainLinks /
		# LocalLinks structure that Open-Browser and a "Server" workspace consume.
		@{ Server = @(
				@{ DomainLinks = @(
						@{ Name = "DomainDashboard"; Url = "https://dashboard.example.com" }
						@{ Name = "DomainRouter"; Url = "http://192.168.1.1" }
					)
				}
				@{ LocalLinks = @(
						@{ Name = "LocalDashboard"; Url = "http://192.168.1.10:3000" }
						@{ Name = "LocalRouter"; Url = "http://192.168.1.1/" }
					)
				}
			)
		}

		# Example local dev API docs - adjust the port(s) to match your projects.
		# Consumed by the opt-in Open-ProjectSwagger workspace action: each entry's Name must
		# match the project name it belongs to. No Swagger group (or no entry for a project)
		# simply means no swagger behavior.
		@{ Swagger = @(
				@{ Name = "ExampleProject"; Url = "http://localhost:5000/swagger/index.html" }
			)
		}

		@{ GitHub = @(
				@{ Name = "Profile"; Url = "https://github.com/YourUsername" }
				@{ Name = "WinuX"; Url = "https://github.com/YourUsername/WinuX" }
			)
		}

		@{ YouTube = @(
				"https://www.youtube.com/"
			)
		}

		# Example of a deeply-nested group (kept small). The matching engine supports
		# arbitrary nesting; expand with your own sub-groups as needed.
		@{ Reference = @(
				@{ Docs = @(
						@{ Name = "MDN"; Url = "https://developer.mozilla.org/" }
						@{ Name = "DevDocs"; Url = "https://devdocs.io/" }
					)
				}
			)
		}
	)

	# ==========================================================================
	# List-Functions Configuration
	# ==========================================================================
	# Functions excluded from discrepancy checks by List-Functions, in BOTH directions -
	# documented but not loaded, and loaded but not documented. Anything here is not an exported
	# module function: a standalone script that is documented anyway (Install-Bootstrap), or a
	# function the profile chain defines rather than a module (the rest).
	#
	# The profile-defined ones need explaining. Reload-PowerShellProfile dot-sources the profile
	# chain from inside the System module, and PowerShell stamps the DEFINING module onto every
	# function created during that call - even one declared global: - so these report an empty
	# ModuleName in a fresh session and "System" after a reload, at which point the check would
	# flag them as undocumented System exports.
	#   fastfetch          - the all-hosts profile's image-logo wrapper (see profile.ps1)
	#   Get-PoshStackCount - defined by oh-my-posh's own init, which Initialize-OhMyPosh invokes
	#
	# Example:
	#   FunctionDiscrepancyExclusions = @(
	#       "Install-Bootstrap",
	#       "One-Time-Setup"
	#   )
	# ==========================================================================
	FunctionDiscrepancyExclusions = @(
		"Install-Bootstrap",
		"fastfetch",
		"Get-PoshStackCount"
	)

	# Color scheme for List-Functions output
	# Used for syntax highlighting different output sections
	#
	# Example:
	#   ListFunctionsColors = @{
	#       Border              = "Cyan"
	#       DiscrepancyError    = "Red"
	#       DiscrepancySuccess  = "Green"
	#   }
	ListFunctionsColors           = @{
		Border             = "DarkCyan" # Category borders and function count borders
		DiscrepancyError   = "Red"      # Discrepancy warning messages
		DiscrepancySuccess = "Green"    # Success message when no discrepancies found
	}

	# ==========================================================================
	# Show-FunctionDetails Configuration
	# ==========================================================================
	# Color scheme for Show-FunctionDetails function output.
	# Used for displaying function details with color-coded parameters.
	#
	# Example:
	#   ShowFunctionDetailsColors = @{
	#       FunctionName = "Green"
	#       Description  = "White"
	#       Parameters   = @("Cyan", "DarkCyan", "Blue", "DarkBlue")
	#   }
	# ==========================================================================
	ShowFunctionDetailsColors     = @{
		FunctionName = "DarkCyan"                                # Color for the function name
		Description  = "Gray"                                    # Color for the function description
		Parameters   = @("Cyan", "DarkCyan", "Blue", "DarkBlue") # Rotating colors for parameters
	}

	# ==========================================================================
	# Loading-Spinner Configuration
	# ==========================================================================
	# Spinner styles for Loading-Spinner function with animation symbols/delay.
	#
	# Example:
	#   LoadingSpinners = @{
	#       "Dots" = @{
	#           Symbols = @("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")
	#           Delay   = 80  # Milliseconds between frames
	#       }
	#   }
	#   DefaultSpinner = "Dots"
	# ==========================================================================
	LoadingSpinners               = @{
		"BrailleBlocks" = @{
			Symbols = @("⣾⣿", "⣽⣿", "⣻⣿", "⢿⣿", "⡿⣿", "⣟⣿", "⣯⣿", "⣷⣿",
				"⣿⣾", "⣿⣽", "⣿⣻", "⣿⢿", "⣿⡿", "⣿⣟", "⣿⣯", "⣿⣷")
			Delay   = 50
		}
		"Dots"          = @{
			Symbols = @("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")
			Delay   = 50
		}
		"Line"          = @{
			Symbols = @("|", "/", "-", "\")
			Delay   = 50
		}
		"Arrows"        = @{
			Symbols = @("←", "↖", "↑", "↗", "→", "↘", "↓", "↙")
			Delay   = 50
		}
		"Box"           = @{
			Symbols = @("▖", "▘", "▝", "▗")
			Delay   = 50
		}
		"Circle"        = @{
			Symbols = @("◐", "◓", "◑", "◒")
			Delay   = 50
		}
		"Moon"          = @{
			Symbols = @("🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘")
			Delay   = 50
		}
		"Clock"         = @{
			Symbols = @("🕐", "🕑", "🕒", "🕓", "🕔", "🕕", "🕖", "🕗", "🕘", "🕙", "🕚", "🕛")
			Delay   = 50
		}
		"Star"          = @{
			Symbols = @("✶", "✸", "✹", "✺", "✹", "✸")
			Delay   = 50
		}
		"Dot"           = @{
			Symbols = @("⠁", "⠈", "⠐", "⠠", "⢀", "⡀", "⠄", "⠂")
			Delay   = 50
		}
		"GrowingDots"   = @{
			Symbols = @("⢀⠀", "⢄⠀", "⢤⠀", "⢦⠀", "⢶⠀", "⢷⠀", "⣾⠀", "⣷⠀", "⣯⠀", "⣟⠀", "⡿⠀", "⠿⠀", "⠻⠀", "⠛⠀", "⠋⠀", "⠙⠀", "⠸⠀", "⢸⠀")
			Delay   = 50
		}
		"BlockFill"     = @{
			Symbols = @("▁", "▂", "▃", "▄", "▅", "▆", "▇", "█", "▇", "▆", "▅", "▄", "▃", "▂")
			Delay   = 50
		}
		"Pulse"         = @{
			Symbols = @("∙", "●", "◉", "○", "◉", "●")
			Delay   = 50
		}
		"Binary"        = @{
			Symbols = @("010010", "001001", "100100", "010010", "001001", "100100")
			Delay   = 100
		}
		"Triangle"      = @{
			Symbols = @("◢", "◣", "◤", "◥")
			Delay   = 50
		}
		"BarBlocks"     = @{
			Symbols = @("▉", "▊", "▋", "▌", "▍", "▎", "▏", "▎", "▍", "▌", "▋", "▊", "▉")
			Delay   = 50
		}
		"SquareCorners" = @{
			Symbols = @("◰", "◳", "◲", "◱")
			Delay   = 50
		}
		"Hamburger"     = @{
			Symbols = @("☱", "☲", "☴")
			Delay   = 50
		}
		"Arc"           = @{
			Symbols = @("◜", "◝", "◞", "◟")
			Delay   = 50
		}
	}

	# Default spinner to use if none is specified
	DefaultSpinner                = "Dots"

	# ==========================================================================
	# Logging Configuration
	# ==========================================================================
	# Palette and file-logging behavior for the Logging module (Write-Log* functions,
	# Set-LogLevel, Start-Logging / Stop-Logging). Console colors default to the documented
	# house style; structured logs are written to the module's own Logs/ folder and pruned by
	# the retention limits below so they stay detailed but small. Pinned logs (Logs/Pinned,
	# created via Protect-Log) are never pruned. Maintenance controls the automatic background
	# sweep (Invoke-LogMaintenance, fired from the profile once the shell is idle) that enforces
	# log and backup retention and clears stale test-run artifacts without adding startup time.
	# → Consumer: Initialize-LoggingState, Write-Log, Clear-OldLogs, Invoke-LogMaintenance
	#
	# Example:
	#   Logging = @{
	#       DefaultLevel = "Normal"   # Quiet | Normal | Verbose
	#       Colors       = @{ Success = "Green"; Error = "Red" }
	#       FileLogging  = @{ Enabled = $true; Retention = @{ MaxSessionFiles = 20 } }
	#       Maintenance  = @{ Enabled = $true; IntervalHours = 24 }
	#   }
	# ==========================================================================
	Logging                       = @{
		# Console verbosity at session start: Quiet | Normal | Verbose
		DefaultLevel = "Normal"

		# Per-level console colors (must be valid PowerShell console color names).
		Colors       = @{
			Title   = "DarkCyan"
			Step    = "White"
			Success = "Green"
			Warning = "Yellow"
			Error   = "Red"
			Debug   = "DarkCyan"
			Info    = "Blue"     # A color only, not a level: Write-LogStep -Style Info, Write-LogSegments
		}

		# Structured, leveled file logging mirrored from every Write-Log* call.
		FileLogging  = @{
			Enabled       = $true        # Set $false to disable file logging entirely
			Directory     = ""           # Empty => the module's own Logs/ folder (recommended; gitignored)
			ErrorFileName = "Errors.log" # Verbose error log (message + exception + stack trace)

			# Retention keeps the Logs/ folder detailed but bounded. Pinned logs are exempt.
			Retention     = @{
				MaxAgeDays         = 7   # Delete session logs older than this many days
				MaxSessionFiles    = 20  # Keep at most this many session logs (newest retained)
				MaxTotalSizeMB     = 50  # Cap combined session-log size (oldest removed first)
				MaxErrorFileSizeMB = 5   # Trim the error log to its most recent content past this size
			}
		}

		# Automatic background housekeeping (Invoke-LogMaintenance). Enforces the retention above,
		# backup retention (Backups.Retention, via Clear-OldBackups), and prunes stale
		# Tests\Results artifacts, at most once per interval, fired from the
		# profile only after the shell is idle - never during startup. No setup required; set
		# Enabled = $false to opt out and prune manually instead.
		Maintenance  = @{
			Enabled       = $true # Set $false to disable the automatic idle-time sweep
			IntervalHours = 24    # Minimum hours between sweeps (stamp file: Logs\.last-maintenance)
		}
	}

	# ==========================================================================
	# Backups Configuration
	# ==========================================================================
	# Retention limits for the unified backup sink (Backups\Windows, gitignored). Every writer
	# that replaces an existing file first copies it there via Backup-RepositoryItem, one
	# timestamped folder per replacement. The limits below keep the sink bounded; they are
	# enforced by the same idle-time maintenance sweep that prunes logs, and per-key opportunistic
	# pruning runs on every backup. THE NEWEST BACKUP OF EVERY KEY IS NEVER DELETED by any limit -
	# unlike a log, a replaced original is not regenerable. A limit of 0 disables it.
	# → Consumer: Backup-RepositoryItem, Clear-OldBackups
	#
	# Example:
	#   Backups = @{
	#       Retention = @{ MaxAgeDays = 0; MaxBackupsPerKey = 10; MaxTotalSizeMB = 500 }
	#   }
	# ==========================================================================
	Backups                       = @{
		Retention = @{
			MaxAgeDays       = 0   # Delete backups older than this many days (0 = never; replaced originals are precious)
			MaxBackupsPerKey = 10  # Keep at most this many timestamped backups per key (newest retained; 0 = unlimited)
			MaxTotalSizeMB   = 500 # Cap the whole sink's combined size (oldest removed first; 0 = uncapped)
		}
	}

	# ==========================================================================
	# Invoke-GoogleTranslate Configuration
	# ==========================================================================
	# Default output language for Invoke-GoogleTranslate (alias: translate).
	# When called without -InputLanguage, the source language is auto-detected.
	# When called without -OutputLanguage, the default below is used.
	#
	# Example:
	#   DefaultTranslateLanguages = @{
	#       OutputLanguage = "English"
	#   }
	#
	# Usage:
	#   translate wie geht es dir                                                 → "how are you"
	#   translate -InputLanguage English -OutputLanguage German -Text hello world → "hallo welt"
	# ==========================================================================
	DefaultTranslateLanguages     = @{
		OutputLanguage = "English"
	}

	# ==========================================================================
	# Get-VideoTranscript Configuration
	# ==========================================================================
	# Settings of Get-VideoTranscript (alias: transcript), which writes the transcript of a
	# video as Markdown, or prints it with -Print. Needs yt-dlp.
	# → Consumers: Get-VideoTranscript, through Get-TranscriptSettings
	#
	# - OutputRoot          : Where the transcript file lands: absolute, or relative to the
	#                         Desktop. Empty => the Desktop. Created when it does not exist.
	# - Language            : The caption language code. -Language overrides it for one call.
	#                         A manual track is preferred; the automatic track is used only in
	#                         the video's own language, never a machine translation.
	# - IncludeHeader       : Start the transcript with the title, the channel and the link.
	#                         -NoHeader turns it off for one call.
	# - ParagraphGapSeconds : A pause in speech this long starts a new paragraph. 0 => never.
	# - ParagraphMaxWords   : A paragraph ends at the first sentence end after this many words
	#                         (after one and a half times as many when no sentence end comes).
	#
	# Any other key that holds a hashtable is a site block: it is named after the site as
	# yt-dlp reports it (compared case-insensitively) and overrides any of the five keys for
	# videos of that site only. A site without a block uses the keys above.
	#
	# Example (Configuration.local.psd1):
	#   Transcript = @{
	#       OutputRoot = "Transcripts"
	#       YouTube    = @{ ParagraphMaxWords = 80 }
	#   }
	#
	# Usage:
	#   transcript https://www.youtube.com/watch?v=VIDEO_ID          => writes the file, reports where
	#   transcript https://www.youtube.com/watch?v=VIDEO_ID -Print   => outputs the text, no file
	#   transcript https://www.youtube.com/watch?v=VIDEO_ID -PassThru => also outputs the path of the file
	# ==========================================================================
	Transcript                    = @{
		OutputRoot          = ""
		Language            = "en"
		IncludeHeader       = $true
		ParagraphGapSeconds = 2
		ParagraphMaxWords   = 120
		YouTube             = @{}
	}

	# ==========================================================================
	# Test-AdminPrivileges Configuration
	# ==========================================================================
	# Functions that need Administrator privileges call Test-AdminPrivileges first. In a
	# non-elevated shell it asks "Do you want to open the Administrator PowerShell and rerun the
	# command?" and, on Yes, reruns the typed command elevated from the same directory.
	# Set AutoElevate to $true to skip that question and relaunch straight away. The Windows UAC
	# consent dialog still appears - it is raised by Windows and cannot be suppressed from here.
	# An explicit -AutoElevate / -AutoElevate:$false at a call site wins over this key.
	# → Consumer: Test-AdminPrivileges
	#
	# Example (Configuration.local.psd1):
	#   AutoElevate = $true
	# ==========================================================================
	AutoElevate                   = $false

	# ==========================================================================
	# Menu Configuration
	# ==========================================================================
	# How many options a menu shows at a time. A longer list ends with "... N more" and scrolls
	# with the arrow keys; a hidden option can still be typed. 0 shows every option.
	# MenuOpenLevels is how many levels of a nested menu (Open-Browser, or Open-Workspace with
	# groups) are open at the start: 1 shows the top groups only, 0 every level. Right opens a
	# group, Left closes it, Tab does all.
	# Where a menu cannot be driven with keys the whole list is always shown.
	# → Consumer: Resolve-Selection
	#
	# Example (Configuration.local.psd1):
	#   MenuPageSize   = 0
	#   MenuOpenLevels = 2
	# ==========================================================================
	MenuPageSize                  = 15
	MenuOpenLevels                = 1

	# ==========================================================================
	# Window Module Configuration
	# ==========================================================================
	# Configuration for the Window module which provides "Tiling Window Manager"
	# functionality using FancyZones and virtual desktops.
	#
	# HOW WINDOW LAYOUTS WORK:
	# 1. FancyZones defines up to 10 zone layouts (arbitrary names, grid or canvas,
	#    any spacing) in custom-layouts.json; each is bound to a hotkey slot 0-9
	#    via LayoutNumbers + layout-hotkeys.json
	# 2. Layout files (.psd1) in Layouts/{MachineType}/ define window placement
	# 3. Set-WorkspaceWindowLayout applies the layout when opening a workspace
	#    (after Test-FancyZonesConfiguration verifies all the pieces agree)
	# 4. Windows are positioned to zones and snapped using FancyZones hotkeys
	#
	# LAYOUT FILE STRUCTURE (Layouts/{MachineType}/{Workspace}_{MachineType}.psd1):
	#   @{
	#       Monitors = @{
	#           Primary = @{
	#               VirtualDesktopLayouts = @{
	#                   1 = "One"    # Desktop 1 uses "One" layout (2 zones: Left, Right)
	#                   2 = "Eight"  # Desktop 2 uses "Eight" layout (5 zones)
	#               }
	#           }
	#           Secondary = @{
	#               VirtualDesktopLayouts = @{
	#                   1 = "Seven"  # Desktop 1 uses "Seven" layout (4 zones)
	#               }
	#           }
	#       }
	#       Layout = @(
	#           @{
	#               ProcessName   = "Code"
	#               WindowTitle   = "*Visual Studio Code"
	#               DesktopNumber = 1
	#               Zone          = "Right"
	#               Monitor       = "Primary"
	#           }
	#       )
	#   }
	#
	# CREATING A NEW LAYOUT:
	# 1. Create .psd1 file in Layouts/{MachineType}/ (e.g., MyWorkspace_PC.psd1)
	# 2. Define Monitors with VirtualDesktopLayouts mapping
	# 3. Define Layout array with window rules
	# 4. Run: Visualize-Layouts -Layout "MyWorkspace_PC" -Update
	#
	# VISUALIZING LAYOUTS:
	# - Visualize-Layouts                           # Interactive layout selection
	# - Visualize-Layouts -Layout "WinuX_PC"     # View specific layout
	# - Visualize-Layouts -All                      # View all layouts
	# - Visualize-Layouts -All -Update              # Update all layout files with ASCII art
	# - Visualize-Layouts -DisplayAvailableLayouts  # Show all FancyZones layouts and zones
	# ==========================================================================

	# Simple Layout Workspaces
	# Workspaces that only apply FancyZones layouts without window positioning.
	# Used by Set-WorkspaceWindowLayout to determine if a workspace is "simple".
	SimpleLayoutWorkspaces        = @("Fullscreen", "Empty")

	# ==========================================================================
	# Reset-Windows Defaults (Per Machine)
	# ==========================================================================
	# Per-machine defaults for Reset-Windows, the layout-testing wrapper that
	# collapses virtual desktops, consolidates all windows onto a single desktop
	# (and optional monitor), then centers them.
	#
	# Keyed by machine type - the one Get-LayoutMachineType resolves, so a
	# LayoutMachineTypeOverrides entry (or a small primary display) picks the profile
	# that matches the monitor setup actually attached, exactly as it does for the
	# layout files. "Default" is used when that machine type has no entry. Explicit
	# -VirtualDesktop / -Monitor parameters override these.
	#
	# Keys:
	# - VirtualDesktop : 1-based desktop to consolidate all windows onto.
	# - Monitor        : Target physical monitor for Move-Windows. Accepts a
	#                    1-based index ("2"), a label ("Primary"/"Secondary"), or
	#                    a device name. Leave "" to skip monitor targeting
	#                    (windows stay on their current monitor).
	#
	# Example: the Machine profile consolidates onto monitor 2; Test does no monitor
	# targeting since they are single-monitor.
	# ==========================================================================
	ResetAllWindowsDefaults       = @{
		Test    = @{ VirtualDesktop = 1; Monitor = "" }
		Default = @{ VirtualDesktop = 1; Monitor = "" }
	}

	# ==========================================================================
	# Center-Terminal Sizing (Dynamic, Live-Monitor-Aware)
	# ==========================================================================
	# Controls how Center-Terminal sizes the Windows Terminal when it re-centers
	# it on the primary monitor (Center-Terminal => Center-Windows). Kill-All is
	# the main caller - it re-centers the surviving terminal after cleanup.
	#
	# Goal: a terminal that is the SAME PHYSICAL SIZE on every display. Rather
	# than a fixed percentage (tiny on a small laptop panel, huge on an
	# ultrawide), Center-Terminal targets a fixed on-screen pixel size and
	# computes the width/height percentages from the LIVE primary monitor's work
	# area at run time. Reading the live monitor (not $global:MachineType) means
	# a docked laptop on a big external monitor and the same laptop undocked on
	# its own panel are handled correctly even though the machine type is identical.
	#
	# Keys:
	# - TargetWidthPx / TargetHeightPx : desired on-screen terminal size in px.
	#       Anchored to the ultrawide (3440x1440 work area ~3440x1400 => 1376x700,
	#       i.e. the legacy 40% x 50%), so the ultrawide is unchanged.
	# - Max*Percent : upper clamp; set high enough NOT to bind on common laptops
	#       so they reproduce the target size, while still capping a tiny panel.
	# - Min*Percent : lower clamp; guards against a degenerate window on an
	#       unexpectedly huge work area.
	#
	# Percentages are clamped to [Min, Max] and additionally to Center-Windows'
	# [10,100] ValidateRange. If this section is absent, Center-Terminal falls
	# back to the legacy 40% x 50%.
	#
	# Shape: rows keyed by the machine type Get-LayoutMachineType resolves, plus
	# two special rows. "SmallDisplay" is checked FIRST and applies whenever the
	# live primary display is laptop-class (at most 3000 px wide) - the one state
	# a machine type cannot express, since a laptop reports the same type docked
	# and undocked. "Default" is used when nothing else matched. The per-machine
	# rows exist to TUNE the target size; they are not needed for the uniform
	# look, which the live-monitor math already provides on its own.
	#
	# The legacy FLAT shape (TargetWidthPx and friends directly in this section,
	# no rows) is still accepted and applies to every machine.
	# ==========================================================================
	CenterTerminalSizing          = @{
		Default = @{
			TargetWidthPx    = 1376
			TargetHeightPx   = 700
			MinWidthPercent  = 25
			MaxWidthPercent  = 72
			MinHeightPercent = 35
			MaxHeightPercent = 75
		}
	}

	# ==========================================================================
	# Resize-Windows Percent (Per Display)
	# ==========================================================================
	# → Consumer: Resize-Windows (via Resolve-ResizeWindowsPercent)
	#
	# The percentage Resize-Windows shrinks windows by when it is called WITHOUT
	# an explicit -Percent, which is how Set-WorkspaceWindowLayout's first-open
	# normalization and its retry passes call it. An explicit -Percent always wins.
	#
	# Rows resolve exactly like CenterTerminalSizing above: "SmallDisplay" first
	# (primary display at most 3000 px wide), then the machine type
	# Get-LayoutMachineType resolves, then "Default". A laptop panel typically
	# wants a gentler shrink than a wide monitor, and SmallDisplay is what
	# expresses that - the machine type stays "Laptop" whether the machine is on
	# its own panel or docked to a large external display.
	#
	# Valid range is 10-500. A missing section, an unmatched row, or an invalid
	# value all fall back to the built-in 70.
	# ==========================================================================
	ResizeWindowsPercent          = @{
		Default = 70
	}

	# ==========================================================================
	# Pre-Snap Inset
	# ==========================================================================
	# → Consumer: Get-WindowInsetPercent (read by Resize-Windows,
	#   Get-InsetWindowBounds, Resize-PositionedWindows, Set-WindowLayouts,
	#   Snap-AllWindows)
	#
	# Fraction of a target zone trimmed off EACH side before a window is handed
	# to FancyZones for snapping, so the snap target stays unambiguous. A single
	# source of truth for all five placement paths.
	#
	# Valid range is 0.0-0.49 (two insets of 0.5 would leave a zero-width
	# window). An invalid or missing value falls back to the built-in 0.05.
	# ==========================================================================
	SnapInsetPercent              = 0.05

	# ==========================================================================
	# Kill-All Step Toggles
	# ==========================================================================
	# → Consumer: Kill-All
	#
	# Enables/disables individual Kill-All cleanup steps. Each step is either a
	# plain boolean or a per-machine-type hashtable with a Default fallback
	# (the BootstrapConfig.Steps.WSL shape), e.g.:
	#   Docker = @{ Default = $true; Laptop = $false }
	#
	# The whole section and individual keys are optional - missing entries use
	# the built-in defaults (everything on except ReloadProfile), so an absent
	# section reproduces the classic full run. Override single steps in
	# Configuration.local.psd1 - hashtables deep-merge per key, so only the
	# steps you change need restating.
	#
	# Per invocation, Kill-All -Skip <steps> forces steps off and
	# Kill-All -Include <steps> forces them on, both overriding this config.
	# Kill-All -Everything forces on every step that closes something.
	#
	# Steps (in execution order):
	# - VirtualDesktops : Remove-VirtualDesktops
	# - Docker          : DockerWizard -Stop
	# - Browsers        : Terminate-AllBrowserProcesses
	# - VisibleWindows  : Terminate-AllProcessesWithVisibleWindows
	# - NamedProcesses  : Terminate-AllProcessesByName
	# - TerminalTabs    : Terminate-WindowsTerminalTabs
	# - CenterTerminal  : Center-Terminal (only without -IncludeCurrent)
	# - FocusTerminal   : Focus-TerminalTab (only without -IncludeCurrent)
	# - ReloadProfile   : Reload-PowerShellProfile (off by default)
	#
	# EverythingExclusions: the process names that survive even Kill-All -Everything, which
	# closes the apps in Universal.VisibleWindowExclusions too. Entries have the same shape as
	# there: a name, or @{ Name = "<process>"; Machine = "PC/Work" }. An array replaces the base
	# list wholesale, so keep the shipped names when you add one: WindowsTerminal is the shell
	# running the cleanup, and a partly killed PowerToys breaks workspace layouts (see
	# VisibleWindowExclusions). Docker Desktop is not one of them: the Docker step stops it, and
	# Kill-All -Everything -Skip Docker keeps it.
	# ==========================================================================
	KillAll                       = @{
		Steps                = @{
			VirtualDesktops = $true
			Docker          = $true
			Browsers        = $true
			VisibleWindows  = $true
			NamedProcesses  = $true
			TerminalTabs    = $true
			CenterTerminal  = $true
			FocusTerminal   = $true
			ReloadProfile   = $false
		}
		EverythingExclusions = @(
			"WindowsTerminal"
			"PowerToys"
			"PowerToys.FancyZones"
			"PowerToys.Settings"
		)
	}

	# Layout Name to Number Mappings
	# Used by Apply-FancyZones to trigger keyboard shortcuts (Ctrl+Alt+Win+0-9)
	# The number corresponds to the FancyZones layout hotkey.
	#
	# Layout names are arbitrary - they only have to match the "name" fields in
	# custom-layouts.json. Constraints (verified by Test-FancyZonesConfiguration,
	# which runs at every workspace open):
	# - values must be 0-9 and unique (the hotkey mechanism caps layouts at 10)
	# - every name here must exist in custom-layouts.json
	# - layout-hotkeys.json must bind each number to the SAME layout's uuid,
	#   otherwise Apply-FancyZones applies the wrong layout
	# Visualize-Layouts -DisplayAvailableLayouts lists layouts in this hotkey order.
	LayoutNumbers                 = @{
		"Zero"  = 0
		"One"   = 1
		"Two"   = 2
		"Three" = 3
		"Four"  = 4
		"Five"  = 5
		"Six"   = 6
		"Seven" = 7
		"Eight" = 8
		"Nine"  = 9
	}

	# ==========================================================================
	# FancyZones Apply Method
	# ==========================================================================
	# How Apply-FancyZones puts a workspace's zone layouts onto its virtual desktops.
	#   "File"    - write the entries for every desktop into FancyZones' applied-layouts.json;
	#               FancyZones watches that file and reloads it, so no desktop switching and no
	#               Win+Ctrl+Alt+[Number] shortcut per desktop. One probe shortcut on the current
	#               desktop confirms FancyZones took the change; any desktop that does not verify
	#               falls back to the shortcut pass automatically. Default.
	#   "Hotkeys" - the previous behaviour: switch to every desktop and send the shortcut there.
	#               Use it if a PowerToys update changes the file format or the file watcher.
	FancyZonesApplyMethod         = "File"

	# ==========================================================================
	# Workspace Layout Pipelining
	# ==========================================================================
	# Set-WorkspaceWindowLayout positions and snaps each virtual desktop as soon as every
	# window on it is stable, while the slower windows on other desktops are still loading,
	# instead of waiting for the slowest window of the whole workspace and doing all of it
	# afterwards. Verification stays global and the in-process retries run the full layout.
	# Set to $false to restore the strictly sequential wait -> position -> snap order (for
	# example to compare the two with Get-WorkspaceBenchmark).
	WorkspaceLayoutPipelining     = $true

	# Open-Workspace runs the layout preamble - virtual desktop resize and FancyZones zone
	# layouts (Set-WorkspaceWindowLayout -PrepareOnly) - BEFORE the launch actions, on an idle
	# machine, instead of after every application has started and is competing for the CPU.
	# The layout action then finds that work done and skips it. Set to $false to run the whole
	# layout after the launch actions as before.
	WorkspaceLayoutPrepareEarly   = $true

	# ==========================================================================
	# Zone Name Mappings by Layout
	# ==========================================================================
	# Used by Get-FancyZone to map human-readable zone names to zone indices.
	# These names are used in layout .psd1 files for the "Zone" property.
	#
	# The zone indices come from FancyZones custom-layouts.json. Multiple names can
	# map to the same index (e.g., "Left" and "Far-Left" → 0). Layouts, zones, and
	# spacing are fully arbitrary - the mappings below just have to agree with
	# custom-layouts.json, and Test-FancyZonesConfiguration (run automatically at
	# every workspace open) reports any drift: unknown layouts, out-of-range
	# indices, unnamed zones.
	#
	# HOW TO FIND ZONE INDICES (grid layouts):
	# 1. Open custom-layouts.json in Windows/FancyZones/
	# 2. Find your layout by name
	# 3. Look at the "cell-child-map" array - each number is a zone index
	# 4. Top row is first array, bottom row is second array
	#
	# CANVAS LAYOUTS: the zone index is simply the zone's position in the layout's
	# "zones" array (first zone = 0, second = 1, ...).
	#
	# Example from custom-layouts.json:
	#   cell-child-map: [
	#     [0, 1, 3],  ← TOP ROW (zones 0, 1, 3)
	#     [0, 2, 4]   ← BOTTOM ROW (zones 0, 2, 4)
	#   ]
	#
	#   This creates:
	#   ┌──────────┬──────────┬──────────┐
	#   │  Zone 0  │  Zone 1  │  Zone 3  │  ← TOP ROW
	#   │          ├──────────┼──────────┤
	#   │          │  Zone 2  │  Zone 4  │  ← BOTTOM ROW
	#   └──────────┴──────────┴──────────┘
	#      Left       Middle      Right
	#
	# Zone 0 spans both rows (tall left zone)
	# Zones 1 & 2 are stacked in middle
	# Zones 3 & 4 are stacked on right
	ZoneNameMappings              = @{
		"Zero"  = @{
			"Full"       = 0
			"Fullscreen" = 0
		}
		"One"   = @{
			"Left"  = 0
			"Right" = 1
		}
		"Two"   = @{
			"Left"   = 0
			"Middle" = 1
			"Right"  = 2
		}
		"Three" = @{
			"Far-Left"     = 0
			"Left"         = 0
			"Middle-Left"  = 1
			"Middle-Right" = 2
			"Far-Right"    = 3
			"Right"        = 3
		}
		"Four"  = @{
			"Top-Left"     = 0
			"Bottom-Left"  = 1
			"Top-Right"    = 2
			"Bottom-Right" = 3
		}
		"Five"  = @{
			"Left"  = 0
			"Right" = 1
		}
		"Six"   = @{
			"Left"         = 0
			"Top-Right"    = 1
			"Bottom-Right" = 2
		}
		"Seven" = @{
			"Left"         = 0
			"Middle"       = 1
			"Top-Right"    = 2
			"Bottom-Right" = 3
		}
		"Eight" = @{
			"Left"          = 0
			"Top-Middle"    = 1
			"Bottom-Middle" = 2
			"Top-Right"     = 3
			"Bottom-Right"  = 4
		}
		"Nine"  = @{
			"Top-Left"      = 0
			"Bottom-Left"   = 1
			"Top-Middle"    = 2
			"Bottom-Middle" = 3
			"Top-Right"     = 4
			"Bottom-Right"  = 5
		}
	}
}
