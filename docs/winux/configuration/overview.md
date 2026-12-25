# Configuration Overview

The `Configuration.psd1` file is the **central hub** for the entire WinuX system. This single file controls all aspects of bootstrap, system configuration, application management, and workflow automation.

## Empty by Default

The base `Configuration.psd1` ships every user-specific section **empty**: themes, wallpapers, locales, keyboard layouts, display languages, power settings, taskbar pins, Wake-on-LAN targets, personal executable paths, personal symlinks, and so on. Every consumer function no-ops with a "not configured" warning when its section is empty, so a vanilla bootstrap applies nothing personal. You opt in per feature by setting values in `Configuration.local.psd1`, a gitignored sibling file that is deep-merged over the base at load time - the base file is never edited, so pulling upstream never conflicts on your configuration. The examples throughout these docs show the shapes to copy into that override.

## File Location

```
WinuX/
└── Windows/
    └── PowerShell/
        └── Configuration.psd1    ← Central configuration file
```

## Architecture

The configuration uses a hierarchical structure designed to eliminate duplication while supporting multiple machines from a single file:

```
┌───────────────────────────────────────────────────────────────────────┐
│                    Configuration.psd1                                 │
├───────────────────────────────────────────────────────────────────────┤
│  Universal Constants     │  Machine-independent values                │
│  (paths, URLs, exe)      │  Same across all machines                  │
├──────────────────────────┼────────────────────────────────────────────┤
│  BasePaths               │  Root directories per machine type         │
│  (Dev, User)             │  {Dev} → "C:\Users\You\Development\GitHub" │
├──────────────────────────┼────────────────────────────────────────────┤
│  PathTemplates           │  Common paths using placeholders           │
│  (Projects, SymLinks)    │  "{Dev}\Project" → expanded                │
├──────────────────────────┼────────────────────────────────────────────┤
│  MachineOverrides        │  Machine-specific differences              │
│  (rarely needed)         │  Only store what can't be templated        │
└──────────────────────────┴────────────────────────────────────────────┘
```

## Complete Section Reference

The tables below map the main sections to the functions that read them. Every key, including the
AI, logging, backup, terminal-greeting and window-sizing sections not listed here, is documented in
the [Configuration Reference](configuration-reference.md).

### System Configuration

| Section                    | Purpose                          | Consumer Function               |
| -------------------------- | -------------------------------- | ------------------------------- |
| `GitConfig`                | Git username, email, package ID  | `Install-Git`                   |
| `Locales`                  | Regional settings (de-DE, en-US) and optional date and time `Formats` | `Set-Locale`                    |
| `DisplayLanguages`         | UI language settings             | `Set-DisplayLanguage`           |
| `KeyboardLayouts`          | Keyboard layout codes            | `Set-KeyboardLayouts`           |
| `SystemLanguageSettings`   | Sign-in screen and new-user copy of the language settings | `Copy-LanguageSettingsToSystem` |
| `NerdFonts`                | Font configurations              | `Configure-NerdFont`            |
| `ExplorerOptions`          | Windows Explorer settings        | `Set-ExplorerOptions`           |
| `VisualEffects`            | Visual effects (Performance tab) | `Set-VisualEffects`             |
| `AutoEnvironmentVariables` | Environment variables            | `Set-EnvironmentVariables`      |
| `PathTemplates.NuGetConfig` | NuGet source/destination        | `Configure-NuGetConfig`         |
| `NpmRegistries`, `PathTemplates.NpmConfig` | npm registries and the user npmrc | `Configure-NpmConfig` |
| `Themes`                   | Dark/Light per machine           | `Set-SystemTheme`               |
| `PowerButtonActions`       | Button & lid actions per machine | `Set-PowerButtonActions`        |
| `AutoLock`                 | Lock and sign-in per machine     | `Set-AutoLock`                  |
| `WindowsUpdate`            | Update install and restart       | `Set-WindowsUpdate`             |
| `WallpaperStyles`          | Fill, Fit, Stretch, etc.         | `Set-Wallpaper`                 |
| `WallpaperDarkSettings`    | Dark wallpaper per machine       | `Set-Wallpaper`                 |
| `WallpaperLightSettings`   | Light wallpaper per machine      | `Set-Wallpaper`                 |
| `TaskbarConfiguration`     | Pinned apps configuration        | `Configure-Taskbar`, `Unpin-TaskbarApps`, `Clear-TaskbarPins` |
| `PowerPlans`               | Power plan per machine           | `Set-PowerPlan`                 |
| `SpecialFolders`           | Special folder redirections      | `Set-SpecialFolders`            |
| `DefaultWSLDistribution`   | Default WSL distribution         | `Configure-WSL`                 |
| `DefaultWSLUsername`       | Non-interactive WSL account      | `Configure-WSL`                 |

### Path & Repository Management

| Section               | Purpose                    | Consumer Function                              |
| --------------------- | -------------------------- | ---------------------------------------------- |
| `BasePaths`           | Dev/User paths per machine | `Expand-ConfigPaths`                           |
| `PathTemplates`       | All templated paths        | All path-dependent functions                   |
| `PathTemplates.SymbolicLinks` | Source → Target mappings | `SymbolicLinkMaker`                     |
| `RepositoryGroups`    | Git repos grouped by type  | `Update-Repositories`, `Initialize-Repository` |

### Project & Workflow Management

| Section                    | Purpose                         | Consumer Function       |
| -------------------------- | ------------------------------- | ----------------------- |
| `ProjectActions`           | Every project and what opening it does (ordered - this is the menu) | `Open-Project`          |
| `ProjectTerminals`         | Terminal tabs per project       | `Open-ProjectTerminals` |
| `RunnableProjectMappings`  | Every runnable project and its per-path run commands (ordered - this is the menu) | `Run-Project`           |
| `VisualStudioSolutions`    | VS solutions (name + path)      | `Open-VisualStudio`     |
| `VSCodeProjects`           | VS Code projects (name + path)  | `Open-VSCode`           |
| `DotnetProjectsSearchPath` | .NET project search root (currently read as `PathTemplates.DotnetProjectsSearchPath`, see the reference) | `Determine-DotnetDependencies` |
| `DotnetEFVersion`          | EF Core tools version           | `Install-DotnetEf`      |
| `CondaUpdateBase`          | Update conda in base before a full run (off) | `Create-CondaEnvironments` |

### Workspace Management

| Section            | Purpose                      | Consumer Function |
| ------------------ | ---------------------------- | ----------------- |
| `DefaultWorkspace` | Workspace opened by `[Enter]` | `Open-Workspace`  |
| `WorkspaceActions` | Every workspace and what opening it does (ordered - this is the menu; optional groups) | `Open-Workspace`  |
| `Startup` | Startup tasks: commands the machine runs on its own at sign-in, unlock, wake or when a terminal opens, with the conditions they wait for (`Tasks` ships empty) | `Invoke-StartupTasks`, `Invoke-StartupTask`, `Set-StartupTasks` |
| `LoginItems` | Apps that start when the user signs in, added to the user's Run key and never removed (ships empty) | `Set-LoginItems` |
| `ManualApps` | Apps to install by hand, each with its link; the missing ones are named at the end of `Bootstrap` (ships empty) | `Show-ManualApps` |

### Application Configuration

| Section            | Purpose                 | Consumer Function |
| ------------------ | ----------------------- | ----------------- |
| `BrowserGroups`    | Hierarchical URL groups | `Open-Browser`    |
| `AcrobatPdfGroups` | PDF groups and their files (ordered - this is the menu) | `Open-Acrobat`    |

### Bootstrap Process

| Section           | Purpose                     | Consumer Function                |
| ----------------- | --------------------------- | -------------------------------- |
| `PackageManagers` | Opted-in package managers   | `Resolve-PackageManagers`        |
| `ExternalTools`   | Tools a command installs on demand: the mode and the catalog | `Confirm-ExternalTool` (via `Get-ExternalToolSettings`, `Resolve-ExternalToolPackage`) |
| `BootstrapConfig` | Step toggles, personal steps, repository scope, log files, external scripts | `Bootstrap` (via `Resolve-BootstrapSteps`, `Invoke-PersonalSteps`, `Resolve-RepositoryUpdateScope`) |

### Machine Type Detection

| Section                 | Purpose                  | Consumer Function      |
| ----------------------- | ------------------------ | ---------------------- |
| `ValidMachineTypes`     | Allowed types (ships `Test`) | `DetermineMachineType`, `Test-MachineTypeScope` |
| `HostnameToMachineType` | Hostname → type mapping  | `DetermineMachineType` |
| `DefaultMachineType`    | Fallback machine type    | `DetermineMachineType` |
| `LaptopChassisTypes`    | Chassis types for laptop | `Test-PowerPlan`       |

### UI & Visual Configuration

| Section                         | Purpose                        | Consumer Function      |
| ------------------------------- | ------------------------------ | ---------------------- |
| `ListFunctionsColors`           | Function list colors           | `List-Functions`       |
| `ShowFunctionDetailsColors`     | Function detail colors         | `Show-FunctionDetails` |
| `LoadingSpinners`               | Spinner animations             | `Loading-Spinner`      |
| `DefaultSpinner`                | Default spinner style          | `Loading-Spinner`      |
| `MenuPageSize`                  | Menu options shown at a time   | `Resolve-Selection`    |
| `MenuOpenLevels`                | Levels open in a nested menu   | `Resolve-Selection`    |
| `FunctionDiscrepancyExclusions` | Functions excluded from checks | `List-Functions`       |

### Window Management & FancyZones

| Section                  | Purpose                    | Consumer Function           |
| ------------------------ | -------------------------- | --------------------------- |
| `SimpleLayoutWorkspaces` | Fullscreen-only workspaces | `Set-WorkspaceWindowLayout` |
| `LayoutNumbers`          | Layout to hotkey mapping   | `Apply-FancyZones`, `Test-FancyZonesConfiguration` |
| `ZoneNameMappings`       | Zone names to indices      | `Get-FancyZone`, `Test-FancyZonesConfiguration`    |

### Network & Wake-on-LAN

| Section                   | Purpose                               | Consumer Function                      |
| ------------------------- | ------------------------------------- | -------------------------------------- |
| `WakeOnLanConfig`         | WOL target machines, their MAC/broadcast/port and ping `Address` (ordered - this is the menu) | `Send-WakeOnLan`, `Test-MachineOnline` |
| `DefaultWakeOnLanMachine` | Default WOL target                    | `Send-WakeOnLan`                       |
| `KeyboardLayoutSets`      | Named keyboard layout sets            | `Set-KeyboardLayouts`                  |

## Configuration Loading

When PowerShell profile loads or Bootstrap runs:

```powershell
Load-PathConfiguration -RepoRoot "C:\Users\You\Development\GitHub\WinuX"
```

This triggers the following process:

```
┌────────────────────────────────────────────────────────────────┐
│  1. Read Configuration.psd1 + merge Configuration.local.psd1   │
├────────────────────────────────────────────────────────────────┤
│  2. Resolve machine type                                       │
│     └─→ Hostname looked up in HostnameToMachineType            │
│     └─→ Unmapped hostname → DefaultMachineType fallback        │
├────────────────────────────────────────────────────────────────┤
│  3. Expand-ConfigPaths()                                       │
│     └─→ Replace {Dev} with BasePaths.PC.Dev                    │
│     └─→ Replace {User} with BasePaths.PC.User                  │
│     └─→ Replace {MachineType} with "PC"                        │
│     └─→ Replace {RepoRoot} with WinuX path                     │
│     └─→ Replace {AppData} with %APPDATA%                       │
├────────────────────────────────────────────────────────────────┤
│  4. Set Global Variables                                       │
│     └─→ $global:Configuration = Raw config                     │
│     └─→ $global:MachineSpecificPaths = Expanded paths          │
│     └─→ $global:MachineType = "PC"                             │
└────────────────────────────────────────────────────────────────┘
```

## Quick Reference: Common Customizations

### Add a New Machine

1. Add hostname mapping in `HostnameToMachineType`
2. Add base paths in `BasePaths`
3. Add theme in `Themes`
4. Add wallpaper settings in `WallpaperDarkSettings`/`WallpaperLightSettings`
5. Create layout files in `Layouts/{MachineType}/`

→ See [Add New Machine Guide](guides/bootstrap/add-new-machine.md)

### Add a New Project

1. Add paths in `PathTemplates.Projects`
2. Add a `ProjectActions` entry - it defines what opening does AND puts the project in the menu
3. Optionally add to `VSCodeProjects`, `VisualStudioSolutions`, `RunnableProjectMappings`

→ See [Add New Project Guide](guides/workflow/add-new-project.md)

### Add a New Repository

1. Add URL in `Universal.GitHub.Private` or `Universal.GitHub.YourGroup`
2. Add a repository entry in `RepositoryGroups`

→ See [Add New Repository Guide](guides/git/add-new-repository.md)

### Add a Symbolic Link

1. Add entry in `PathTemplates.SymbolicLinks`
2. Run `SymbolicLinkMaker` or `Bootstrap`

→ See [Add Symbolic Link Guide](guides/system/add-symbolic-link.md)

### Add a Workspace

1. Add a `WorkspaceActions` entry - it defines what opening does AND puts the workspace in the menu
2. Create layout file in `Layouts/{MachineType}/`

→ See [Add New Workspace Guide](guides/workflow/add-new-workspace.md)

## Example: Full Project Configuration

```powershell
# ═══════════════════════════════════════════════════════════════
# Adding "MyProject" - Complete Example
# ═══════════════════════════════════════════════════════════════

# 1. Add GitHub URL (if new repo)
Universal = @{
    GitHub = @{
        Private = @{
            MyProject = "/YourUsername/MyProject.git"
        }
    }
}

# 2. Add project paths in PathTemplates.Projects
PathTemplates = @{
    Projects = @{
        MyProject = @{
            Root     = "{Dev}\MyProject"
            Solution = "{Dev}\MyProject\MyProject.sln"
            Api      = "{Dev}\MyProject\src\Api"
            Ui       = "{Dev}\MyProject\ui"
        }
    }
}

# 3. Add repository entry
RepositoryGroups = @(
    @{ Private = @(
            @{ Name = "MyProject"; UrlPath = "Universal.GitHub.Private.MyProject"; LocalPath = "Projects.MyProject.Root" }
        )
    }
)

# 4. Define the project - the entry is what puts it in the Open-Project menu
ProjectActions = @(
    @{ MyProject = @(
            @{ Action = "Open-VisualStudio"; Parameters = @{ Solution = "MyProject" } }
            @{ Action = "Open-VSCode"; Parameters = @{ Folder = "MyProject" } }
            @{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "MyProject" } }
        )
    }
)

# 5. Add to VS Code projects (optional)
VSCodeProjects = @(
    @{ Name = "WinuX"; Path = "Projects.Self.Root" }
    @{ Name = "MyProject"; Path = "Projects.MyProject.Root" }
)

# 6. Add to Visual Studio solutions (optional)
VisualStudioSolutions = @(
    @{ Name = "MyProject"; Solution = "Projects.MyProject.Solution" }
)

# 7. Add terminal configuration (optional)
ProjectTerminals = @(
    @{ Name = "WinuX"; BasePath = "Projects.Self"; Paths = @("ROOT", "DOCS") }
    @{ Name = "MyProject"; BasePath = "Projects.MyProject"; Paths = @("API", "UI") }  # Opens 2 terminal tabs
)

# 8. Add runnable project (optional) - the entry is what puts it in the Run-Project menu
RunnableProjectMappings = @(
    @{ Name = "MyProject"; Commands = @{ API = "dnr"; UI = "nir" } }  # keyed by ProjectTerminals path
)
```

## Configuration Sections Detail

### Universal Constants

```powershell
Universal = @{
    # Executable paths
    FirefoxExe      = "C:\Program Files\Mozilla Firefox\firefox.exe"
    DbeaverExe      = "{User}\AppData\Local\DBeaver\dbeaver.exe"

    # Browser configurations
    Browsers = @{
        Firefox = @{
            Exe          = "C:\Program Files\Mozilla Firefox\firefox.exe"
            PrivateArg   = "-private-window"
            NewWindowArg = "-new-window"
        }
    }

    # GitHub repository URLs
    GitHub = @{
        Base    = "https://YourUsername@github.com"
        Private = @{
            WinuX = "/YourUsername/WinuX.git"
            Obsidian = "/YourUsername/Obsidian.git"
        }
    }
}
```

### Machine-Specific Settings

These sections ship empty in the base - set them in `Configuration.local.psd1`:

```powershell
# Theme per machine
Themes = @{
    "PC"     = "Dark"
    "Laptop" = "Dark"
    "Work"   = "Dark"
}

# Wallpaper per machine (supports multi-monitor)
WallpaperDarkSettings = @{
    "PC" = @{
        Monitors = @(
            @{ File = "Space1.jpg"; Style = "Stretch" }
            @{ File = "Space2.jpg"; Style = "Stretch" }
        )
    }
    "Laptop" = @{ File = "Black.jpg"; Style = "Fill" }
}
```

## Next Steps

- Learn about the [Placeholder System](placeholder-system.md)
- Understand [Machine Types](machine-types.md)
- Follow the [How-To Guides](guides/workflow/add-new-project.md) for step-by-step tutorials
