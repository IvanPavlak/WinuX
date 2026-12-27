# Configuration Reference

**`Configuration.psd1`** is the central hub for the entire WinuX system. It contains all settings, paths, and configurations that control how the PowerShell modules behave.

- **Location:** `Windows/PowerShell/Configuration.psd1`
- **Loaded during:** Bootstrap, profile initialization, manual load via `Load-PathConfiguration`
- **Global variables produced:** `$global:Configuration`, `$global:MachineSpecificPaths`, `$global:MachineType`
- **Placeholder system:** Enables machine-independent configuration via `{Dev}`, `{User}`, `{MachineType}`, `{RepoRoot}`, `{AppData}` tokens; `WorkspaceActions` also takes `{Workspace}`, `{SelectedProjects}` and [workspace template](#workspace-templates) variables; `PublishProject` names take their own tokens (see [Publish Project](#publish-project))

---

## Ordered Sections

Every section whose entries become a menu is an **ordered list**: an array of single-key
hashtables, one per entry, where the key is the entry name and the value is the entry.

```powershell
WorkspaceActions = @(
    @{ Default = @( <actions> ) }
    @{ WinuX   = @( <actions> ) }
)
```

The menu follows the order they are written in, and an entry is defined exactly once - there is no
separate name list to keep in sync with the definitions. Entries can also be put inside
[groups](#menu-groups). A plain hashtable cannot carry the order:
`Import-PowerShellDataFile` returns a `System.Collections.Hashtable`, and key order is lost at load
time, so a hashtable-shaped section renders sorted instead of following the file.
`Test-ConfigurationSchema` reports a section still written as a hashtable.

Sections shaped this way: `BrowserGroups`, `RepositoryGroups`, `ProjectActions`,
`WorkspaceActions`, `AcrobatPdfGroups`, `WakeOnLanConfig`, `Locales`, `KeyboardLayoutSets` and
`NerdFonts`; `PublishProject.Projects` is one inside its section. `RunnableProjectMappings` is an ordered record array (each
record carries its own `Name`) and reads the same way.

Plain hashtables stay plain where order means nothing - a lookup table keyed by machine type
(`Themes`, `PowerPlans`) or by name (`KeyboardLayouts`, `DisplayLanguages`).

Reading one from PowerShell:

```powershell
Get-OrderedNames $global:Configuration.WorkspaceActions            # the names, in menu order
Get-OrderedEntry $global:Configuration.WorkspaceActions "WinuX"    # one entry, by name
```

---

## Menu Groups

The entries of a menu section can be put inside named groups, to any depth, next to entries without one. Groups are optional, and only the menus know them.

**Keys:**

- [Ordered sections](#ordered-sections): `WorkspaceActions`, `ProjectActions`, `AcrobatPdfGroups`, `WakeOnLanConfig`, `Locales`, `KeyboardLayoutSets`, `NerdFonts`
- Lists of records with a `Name`: `VSCodeProjects`, `VisualStudioSolutions`, `ProjectTerminals`, `RunnableProjectMappings`, `DockerCleanupActions`

A group is `@{ <GroupName> = @( <entries> ) }`, anywhere an entry can stand:

```powershell
WorkspaceActions = @(
    @{ Default = @( <actions> ) }
    @{ Work = @(
            @{ MyProject = @{ Template = "Project" } }
            @{ Clients = @(
                    @{ MyOrg = @( <actions> ) }
                )
            }
        )
    }
)

VSCodeProjects = @(
    @{ Work = @(
            @{ Name = "MyProject"; Path = "Projects.MyProject.Root" }
            @{ Name = "MyRepo"; Path = "Projects.MyRepo.Root" }
        )
    }
    @{ Name = "MyOrg"; Path = "Projects.MyOrg.Root" }
)
```

The menu starts with its groups closed ([`MenuOpenLevels`](#menu-open-levels)). Enter or Right opens a group, and an entry is numbered by its place:

```
   [1] Default
 - [2] Work
     [2.1] MyProject
   + [2.2] Clients (1)
```

- **What makes a group.** Nothing marks one: an entry is a group when its list is not empty and everything in it is itself an entry, `@{ Name = <list or hashtable> }`, or a record with a `Name` in the record lists. `@{ Action = ... }` is an action row, so an action list is never taken for a group. An empty list is a workspace without actions.
- **A group stands for everything in it** in a menu that takes several picks. Tick it with Space, type its number or name, or name it on the command line (`Open-Workspace Work`): each entry counts once, in the order of the configuration. In a menu that takes one pick (`Set-Locale`, `Set-KeyboardLayouts`, `Configure-NerdFont`) a group cannot be picked.
- **Names stay flat.** Every entry is used by its own name (`Open-Workspace MyOrg`, `Open-VSCode MyRepo`), so moving it into a group or out of it changes nothing but the menu. That is also why every name of a section may be used once only, group names included. `Test-ConfigurationSchema` reports a name used twice; an entry goes before a group of the same name.
- **Numbers follow the menu.** Adding a group changes the numbers of the entries after it, so use the name in a script or a shortcut.
- **The local list replaces the base list whole**, groups included, as with every array.

The groups are taken out once at load, right after `Configuration.local.psd1` is merged, so `$global:Configuration.WorkspaceActions` is a flat list. The names in their groups are kept under the runtime key `MenuGroups`, and the problems found under `MenuGroupErrors`; both are written by `Expand-MenuGroups` and are not settings.

`BrowserGroups` and `RepositoryGroups` have groups of their own kind, where the group itself is what is opened or updated ([Browser Configuration](#browser-configuration), [Repository Groups](#repository-groups)).

**Consumer functions:** `Expand-MenuGroups` (through `Split-MenuSection`), `Test-ConfigurationSchema`, and the menus: `Open-Workspace` (its project menu too), `Open-Project`, `Close-Project`, `Open-Acrobat`, `Send-WakeOnLan`, `Set-Locale`, `Set-KeyboardLayouts`, `Configure-NerdFont`, `Open-VSCode`, `Open-VisualStudio`, `Open-ProjectTerminals`, `Run-Project`, `Docker-Cleanup`

---

## Universal Constants

Machine-independent settings that remain the same across all machines.

### Browser Configuration

Defines executable paths and command-line arguments for each browser.

**Keys:**

- `Browsers` - Hashtable mapping browser names to configurations
    - Each browser: `Exe` (path), `PrivateArg` (privacy mode flag), `NewWindowArg` (new window flag), `NewTabArg` (the argument that opens a URL as a new tab of the last active window: Firefox ships `-new-tab`, the Chromium browsers `""` because the URL alone does that), `TabAware` (boolean, ships `$false` for every browser)
    - `TabAware = $true` makes `Open-Browser` and the workspace layout read every tab of the browser's windows through UI Automation instead of only the window title, which shows just the active tab: a group already open is found even behind another tab, a partial group gets its missing tabs opened in its window, its tabs are put first in config order with the first one active, and the tab a layout entry's `WindowTitle` names is made active. `$false` keeps the title check. Checked with Firefox, Chrome and Edge. Tuning lives in [`BrowserGroupMatching.TabAware`](#tab-aware-browser-groups)
- `DefaultBrowser` - Browser used by `Open-Browser` when no browser specified. The base ships it
  empty; `Open-Browser` warns and returns until you set one (any `Browsers` key) in
  `Configuration.local.psd1`.

**Consumer functions:** `Open-Browser`, `Invoke-Browser`, `Resolve-LayoutTokens` (expands the `Browser` layout token from this map), `Repair-BrowserGroupTab` (`Exe`, `NewTabArg`), `Set-WorkspaceWindowLayout` (`TabAware`, handed to `Sync-BrowserLayoutTab`)

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
Browsers = @{
    Firefox = @{
        Exe          = "C:\Program Files\Mozilla Firefox\firefox.exe"
        PrivateArg   = "-private-window"
        NewWindowArg = "-new-window"
        NewTabArg    = "-new-tab"
        TabAware     = $true
    }
}
DefaultBrowser = "Firefox"
```

### GitHub Configuration

Repository URLs and authentication base.

**Keys:**

- `GitHub.Base` - Authentication base URL (e.g., `https://MyUser@github.com`)
- `GitHub.Private.*` - Private repositories (dot-notation, e.g., `Private.MyRepo`)
- `GitHub.MyOrg.*` - Work organization repositories

**Consumer functions:** `Initialize-Repository`, `Update-Repositories`, `Git-Obsidian`

### Application Executables

Paths to installed applications used by `Open-*` functions.

**Keys:**

- `FirefoxExe`, `SteamExe`, `DbeaverExe`, `TeamViewerExe`, `NotepadPlusPlusExe`, `VisualStudio2026Exe`, `VirtualBoxExe`, `DockerExe`, `OutlookLauncherExe` (what `Open-Outlook` starts the Outlook app through; ships `C:\Windows\explorer.exe`)

**Consumer functions:** `Open-DBeaver`, `Open-Docker`, `Open-NotepadPlusPlus`, `Open-Outlook`, `Open-Steam`, `Open-TeamViewer`, `Open-VirtualBox`, `Open-VisualStudio` (each through `Start-Application -ConfigKey`). `Open-Discord`, `Open-Obsidian` and `Open-Acrobat` read no `*Exe` key, and nothing reads `FirefoxExe` (browsers resolve through `Browsers`).

The base ships the personal executable paths (everything except the framework's own tools) empty;
each `Open-*` consumer warns and no-ops until you set its path in `Configuration.local.psd1`.

### Universal Paths

Common system paths that do not vary by machine.

**Keys:**

- `Desktop` - User's desktop folder (auto-resolved at runtime)
- `Fonts` - Windows Fonts directory
- `TaskbarPinFolder` - Quick Launch taskbar pins folder
- `IconCacheDb`, `IconCacheFolder` - Windows Explorer icon cache
- `OhMyPoshThemeFile` - The Oh My Posh theme: a file, a theme name or a URL. Ships
  `{User}\.config\oh-my-posh\WinuX.omp.json`; while that file does not exist, one of the same name in
  `%LOCALAPPDATA%\Programs\oh-my-posh\themes` (where it was before the MSIX package) is used
- `FastFetchImageLogo` - **Opt-in.** An image fastfetch renders instead of its text logo, in the
  terminals that can display one (WezTerm, Windows Terminal). Ships `$null`, which keeps the text
  logo everywhere. Takes either a **string** (one image for every machine) or a **hashtable keyed
  by machine type** (each machine its own; a machine with no entry gets none, so adding one never
  turns the feature on for the others). Placeholders expand inside the map as they do in a plain
  string. Also needs the `PathTemplates.SymbolicLinks.PowerShell.AllHostsProfile` link, since that
  is what deploys the profile which applies it. WinuX ships its own logo at
  `Windows\WinuX\WinuXLogoTransparent.png` to point it at. See
  [Get-FastfetchLogoArgument](guides/system/Get-FastfetchLogoArgument.md).

**Consumer functions:** `Get-FastfetchLogoArgument` (`FastFetchImageLogo`), `Initialize-OhMyPosh`,
`Rebuild-IconCache`, `Configure-NerdFont` (`Fonts`), `Configure-Taskbar` (`TaskbarPinFolder`),
`Initialize-WSLEnvironment` and `Resolve-OhMyPoshTheme` (`OhMyPoshThemeFile`)

### Process Cleanup

Process lists consumed by the `Kill-All` desktop cleanup flow.

**Keys:**

- `TerminateProcessNames` - Process names force-terminated by `Terminate-AllProcessesByName`. The base configuration ships a minimal example list (`Code`); keep your real cleanup targets in `Configuration.local.psd1` (the override replaces the array wholesale on merge).
- `VisibleWindowExclusions` - Process names `Terminate-AllProcessesWithVisibleWindows` never force-kills. An entry may instead be `@{ Name = "<process>"; Machine = "PC/Work" }` to apply only on those machine types (resolved by [Resolve-VisibleWindowExclusions](../modules/system.md#resolve-visiblewindowexclusions)). Browser processes from `Browsers` are excluded automatically. The PowerToys entries are load-bearing (see the warning in the [System module](../modules/system.md#terminate-allprocesseswithvisiblewindows)); never remove them. The list is also what a plain `Open-Workspace` will not take *ownership* of when it claims the screen for [Close-Workspace](../modules/workflow.md#close-workspace) - so the terminal window you typed the open in, PowerToys, and the rest are never a workspace's to close simply because they happened to be running. A window an open genuinely created is still recorded, whatever its process is called. To keep a window open only for a while, use [Lock-Windows](../modules/window.md#lock-windows) instead. `Kill-All -Everything` closes these processes too, except the ones in [`KillAll.EverythingExclusions`](#kill-all-step-toggles).

Both functions warn and terminate nothing when their list is absent or empty. To toggle whole `Kill-All` steps on/off (not just their process lists), see [Kill-All Step Toggles](#kill-all-step-toggles).

**Consumer functions:** `Terminate-AllProcessesByName`, `Terminate-AllProcessesWithVisibleWindows`, `Report-KillAllSurvivors`, `Get-WorkspaceOpenDelta` (the last three through `Resolve-VisibleWindowExclusions`)

**Example:**

```powershell
TerminateProcessNames   = @(
    "Code"
    "WhatsApp.Root"
)
VisibleWindowExclusions = @(
    "WindowsTerminal"
    "PowerToys"
    @{ Name = "MyAgentApp"; Machine = "PC" }
)
```

---

## Machine Type Detection

### Valid Machine Types

Valid hostname-based machine categories.

**Key:** `ValidMachineTypes` - Array of allowed types (e.g., `@("PC", "Laptop", "Work", "Test")`)

### Hostname to Machine Type Mapping

Maps current hostname to machine type for auto-detection.

**Key:** `HostnameToMachineType` - Hashtable mapping hostname → machine type

**Example:**

```powershell
HostnameToMachineType = @{
    "DESKTOP-GAMING"     = "PC"
    "LAPTOP-PERSONAL" = "Laptop"
}
```

**Consumer functions:** `DetermineMachineType` (called during Bootstrap)

**Behavior:** If current hostname not found in this map, `DetermineMachineType` prompts interactively.

### Default Machine Type

Fallback machine type if detection fails.

**Key:** `DefaultMachineType`

### Layout Set Overrides

Which machine type a machine's **window-arrangement** settings are read under: the `Layouts/` subfolder its layouts come from, and the `ResetAllWindowsDefaults` profile `Reset-Windows` applies. These two keys affect those settings only - base paths, symbolic links, wallpapers, themes, and the taskbar always keep using the detected machine type.

**Keys:**

- `LayoutMachineTypeOverrides` - Hashtable mapping a detected machine type → the layout machine type to use instead. A non-empty value redirects layout resolution to `Layouts/<value>/<WorkspaceName>_<value>.psd1`; `""` or an absent entry means no override.
- `SmallDisplayMachineType` - Layout machine type used when the primary display is at most 3000px wide (a laptop-class screen), regardless of the detected type. `""` disables it.

**Example:**

```powershell
# The desktop is temporarily on a different monitor setup: read its layouts from Layouts/Temp/
LayoutMachineTypeOverrides = @{
    PC     = "Temp"
    Laptop = ""
    Work   = ""
    Test   = ""
}

SmallDisplayMachineType = "Laptop"
```

**Consumer function:** `Get-LayoutMachineType`, used by `Set-WorkspaceWindowLayout`, `Reset-Windows`, `Resolve-DisplayAwareProfile` (which picks the [display-aware window sizing](#display-aware-window-sizing) row) and `Resolve-WorkspaceActions` (which matches a `LayoutMachine` scope on a [workspace action](#workspace-actions) against the same set, so an action that produces windows for the layout follows the redirect too)

**Behavior:** `LayoutMachineTypeOverrides` is checked first and wins over `SmallDisplayMachineType`, so an explicit choice is never overruled by display-size detection. The override folder needs its own `<WorkspaceName>_<value>.psd1` file per workspace you open; when one is missing, the "No layout configuration found" warning names the active layout set and the path it expected instead of silently falling back to the machine's own layouts. `ResetAllWindowsDefaults` follows the same resolution, so the profile `Reset-Windows` applies matches the monitor setup actually attached - add an entry for the override name (e.g. `Temp`) or it falls back to `Default`.

**Typical use:** a machine that has to run on a monitor setup its layouts were not authored for. Author the new geometry in its own folder, point the override at it, and clear the entry to switch back - the machine's real layout set is never edited.

---

## Base Paths Per Machine Type

Defines root directories for each machine type. Used to expand `{Dev}` and `{User}` placeholders.

**Key:** `BasePaths` - Nested hashtable: `BasePaths.PC.Dev`, `BasePaths.Laptop.Dev`, etc.

**Example:**

```powershell
BasePaths = @{
    PC     = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
    Laptop = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
    Work   = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
    Test   = @{ Dev = "%USERPROFILE%\Development\GitHub"; User = "%USERPROFILE%" }
}
```

> [!NOTE]
> `BasePaths` values *define* the `{Dev}`/`{User}` placeholders, so they cannot use them -
> only environment variables (`%USERPROFILE%`) are expanded inside `BasePaths`.

**Consumer functions:** `Expand-ConfigPaths` (all path-dependent functions)

**Customization:** To use different development directories per machine, update `BasePaths` for each machine type.

---

## Path Templates & Placeholder System

Common paths and templates using placeholder tokens for machine independence.

**Placeholder tokens:**

- `{Dev}` - Machine's development root (from `BasePaths.Dev`)
- `{User}` - Machine's user root (from `BasePaths.User`)
- `{MachineType}` - Current machine type (PC, Laptop, Work, Test)
- `{RepoRoot}` - Repository root path (auto-resolved)
- `{AppData}` - User's `AppData\Roaming` folder

**Key:** `PathTemplates` - Nested hashtable of template paths

**Example:**

```powershell
PathTemplates = @{
    ObsidianDirectory                = "{Dev}\Obsidian"

    Projects = @{
        OtherProject = @{
            Root     = "{Dev}\OtherProject"
            Solution = "{Dev}\OtherProject\OtherProject.sln"
            Api      = "{Dev}\OtherProject\src\OtherProject.Api"
            Ui       = "{Dev}\OtherProject\src\OtherProject.UI"
        }
    }
}
```

**Consumer functions:** `Expand-ConfigPaths`, `Expand-Hashtable`, all path-dependent functions

`PathTemplates.TaskbarLayoutFile` ships filled because it is not personal: it is the
machine-local destination of the generated taskbar layout XML (`C:\ProgramData\provisioning\taskbar_layout.xml`),
which `Configure-Taskbar` and `Unpin-TaskbarApps` write and the Explorer `StartLayoutFile` policy
points at. It is never versioned in the repository.

---

## Project Management

Defines projects and their associated actions, terminals, and run configurations.

### Project Actions

Every project the `Open-Project` menu offers, and what opening each one does. This is an
[ordered section](#ordered-sections): one single-key hashtable per project, the key being the
project name and the value its action list. The menu follows the order written here, and a project
is defined exactly once - there is no separate project list.

**Key:** `ProjectActions` → Ordered list of `@{ <ProjectName> = @( <actions> ) }`

Each action is executed in order.

**Action object format:**

```powershell
@{
    Action     = "Function-Name"                    # Function to invoke
    Parameters = @{ ParamName = "Value"; ... }      # Function parameters
}
```

**Special actions:**

- `"Open-ProjectTerminals-Or-RunProject"` - Opens project terminals; if `-RunApp` flag, runs the project
- `"Return"` - Terminates action sequence

**Consumer function:** `Open-Project` with parameter forwarding via `Get-FilteredParams`

**Example:**

```powershell
ProjectActions = @(
    @{ MyProject = @(
            @{ Action = "Open-VSCode"; Parameters = @{ Folder = "MyProject" } }
            @{ Action = "Open-Browser"; Parameters = @{ Groups = @("MyProject-Api") } }
            @{ Action = "Open-ProjectTerminals" }
        )
    }
)
```

### Project Terminals

Terminal tab configurations for each project. Defines terminal names and their working directories.

**Key:** `ProjectTerminals` → Array of per-project terminal configurations

**Terminal configuration format:**

```powershell
@{
    Name     = "MyProject"                # Project name (matched by Open-ProjectTerminals)
    BasePath = "Projects.MyProject"       # Dot-notation reference into the expanded paths (NOT a literal folder)
    Paths    = @("ROOT", "API", "UI")     # Subpath keys under that BasePath - one terminal tab each
}
```

**Path entry shapes:** every entry in `Paths` is read by `Resolve-ProjectTerminalTab`, the one reader
both `Open-ProjectTerminals` and `Run-Project` use, so `op` and `rp` open the same set of tabs.

| Entry                                 | Tab                                                                                |
| ------------------------------------- | ---------------------------------------------------------------------------------- |
| `"PathKey"`                           | A tab at that subpath under `BasePath`, resolved through `Resolve-ProjectPath`.    |
| `"ROOT"`                              | A tab at the project root.                                                          |
| `"DEFAULT"`                           | A plain tab wherever the shell starts, with no `Set-Location` in front of it.       |
| `"WSL"`                               | A tab on `DefaultWSLDistribution`, at the distribution's home directory.            |
| `@{ Key = "WSL"; Path = "/mnt/c/x" }` | The same WSL tab, started in that directory - written as WSL sees it, `/mnt/c/...` for a Windows-mounted repository and `/home/...` for a native clone. |
| `@{ Key = "Name"; Path = "C:\path" }` | A tab at an explicit Windows path, with no matching entry needed in `PathTemplates`. |
| `@{ Key = "Name" }`                   | A plain tab with a custom title.                                                    |

A WSL tab runs the distribution's shell, not PowerShell, so `Run-Project` opens it and leaves it
alone: a command configured against a `WSL` key in `RunnableProjectMappings` is reported and skipped
rather than typed into a shell that cannot run it. Both functions skip WSL tabs entirely while
`DefaultWSLDistribution` is unset.

**Consumer functions:** `Open-ProjectTerminals`, `Run-Project`, `Close-ProjectTerminals`, `Focus-TerminalTab`, `Resolve-ProjectTerminalTab`, `Resolve-ProjectPath`

### Runnable Project Mappings

Every project the `Run-Project` menu offers, with its run commands and startup configuration.
The menu follows the order written here - this list is the only definition of a runnable project.

**Key:** `RunnableProjectMappings` → Ordered array of run configurations, each carrying its own `Name`

`Commands` is a hashtable keyed by the `ProjectTerminals` path the command runs in, so a command
sits next to the path it belongs to instead of lining up with it by position. A path that is not
named in `Commands` opens its terminal tab with nothing run in it.

`DatabaseProviders` and `UsesDocker` are what pull in `Run-Project`'s Docker step, and they describe
two different shapes. `DatabaseProviders` names [Docker Compose Files](#docker-compose-files) stacks:
the project runs on the host and borrows a shared database container. `UsesDocker = $true` (with no
providers) means the project owns its whole stack, so its own compose file at its `ProjectTerminals`
root is started instead - `compose.yaml`, `compose.yml`, `docker-compose.yaml` or `docker-compose.yml`,
probed in that order by `DockerWizard`. A mapping that declares neither never touches Docker.

**Run command strings:**

- `"dnr"` → `dotnet run`
- `"dnbr"` → `dotnet build && dotnet run`
- `"nir"` → `npm install && npm start`
- `"<custom-string>"` → Executed as-is in terminal

**Consumer function:** `Run-Project` (invoked by `rp` alias)

**Example:**

```powershell
RunnableProjectMappings = @(
    @{
        Name              = "OtherProject"
        Commands          = @{ API = "dnr"; UI = "nir" }   # Keyed by ProjectTerminals path
        DatabaseProviders = @("PostgreSQL")                # Optional - centralized stack, started via DockerWizard
    }
    @{
        Name       = "MyContainerizedApp"
        Commands   = @{ ROOT = "docker compose logs -f web" }  # The app runs in the containers, not on the host
        UsesDocker = $true                                     # Project's own compose file at its ProjectTerminals root
    }
)
```

### Docker Compose Files

The Docker Compose stacks WinuX can start by name.

**Key:** `DockerComposeFiles` → Hashtable of stack name to compose file

A relative value resolves under `MachineSpecificPaths.DockerDirectory` (`{RepoRoot}\Docker` by
default), so the compose file ships with the repository and every project naming that stack shares
the same containers. An absolute value is used exactly as written, so a stack whose compose file
belongs to another repository can be registered too. `Resolve-DockerComposeStackPath` is the single
place that applies this rule.

The stack name is also the provider name a `RunnableProjectMappings` entry puts in
[`DatabaseProviders`](#runnable-project-mappings): that is how a project says which stack it needs.
Names not used by any project are still perfectly valid - `Start-Containers` offers every configured
stack, and the mechanism is not database-specific.

**Consumer functions:** `Start-Containers`, `Resolve-ProjectDockerCompose` (and through it `Run-Project`), `Resolve-DockerComposeStackPath`

**Example:**

```powershell
DockerComposeFiles = @{
    PostgreSQL = "docker-compose.postgresql.yml"   # Relative - under MachineSpecificPaths.DockerDirectory
    Redis      = "docker-compose.redis.yml"        # Any stack, not just databases
    MyStack    = "D:\Stacks\compose.yml"           # Absolute - used as-is
}
```

### Docker Timeouts

How long `DockerWizard` waits for Docker Desktop before giving up, in seconds. Omitted keys fall back
to the same built-in defaults.

**Key:** `DockerTimeouts` → Hashtable with `StartSeconds`, `StopSeconds`, `CleanupSeconds`

**Consumer function:** `DockerWizard`

**Example:**

```powershell
DockerTimeouts = @{
    StartSeconds   = 180   # Daemon readiness after launching Docker Desktop
    StopSeconds    = 60    # Graceful shutdown before force-cleanup
    CleanupSeconds = 30    # Force-cleanup of Docker-owned processes and WSL distros
}
```

### Publish Project

How `Publish-Project` (`pp`), `DotnetPublish` (`dnp`, its `-Part Api`) and `NpmRunBuild` (`nrb`, its `-Part Ui`) build deployment packages: one package folder per profile, holding `{Profile}-api.zip` (the `dotnet publish` output of the API) and `{Profile}-ui.zip` (the npm build output of the UI).

**Key:** `PublishProject` → Hashtable with `Defaults`, `Steps` and `Projects`

- `Defaults` - the settings every project starts from (table below). Hashtables deep-merge per key, so `Configuration.local.psd1` restates only the keys it changes; the list keys replace wholesale.
- `Projects` - an [ordered list](#ordered-sections) of single-key hashtables, one per project, holding overrides of any `Defaults` key plus the optional `BasePath`. An empty `@{}` takes the defaults. A project missing here still publishes with the defaults when its paths are configured. Merged by `Get-PublishProjectSettings`.
- `Steps` - the optional steps, each a boolean (`OpenFolder` also `"Ask"`) or a per-machine-type hashtable with a `Default`, resolved by `Resolve-PublishProjectSteps`; `-Skip` / `-Include` override per run.

`Publish-Project <Name>` takes the API folder from `PathTemplates.Projects.<Name>.Api` (else `.Backend`) and the UI folder from `.Ui`. A node nested under a group (`Projects.<Group>.<Name>`) is found by name; `BasePath = "Projects.MyOrg.MyProject"` in the project's entry points at a node of another name, and the `BasePath` of a `ProjectTerminals` entry with that `Name` is the last fallback (`Resolve-PublishProjectPaths`). Without a name, the API is found in the solution around the current folder and the UI under the current git root.

Publish profiles (`Properties\PublishProfiles\<Profile>.pubxml`), `appsettings.<Environment>.json` and the UI's `env\.env.<Profile>` belong to each project and never live in the configuration. API profiles are the `.pubxml` names; a `Ui` run takes its profiles from the `UiProfiles` env files, or from the `build:*` scripts of a UI without env files.

| Key (`Defaults` or a project entry) | Default | What it controls |
| --- | --- | --- |
| `OutputRoot` | `"{Desktop}"` | The folder the package folders go into. |
| `PackageFolder` | `"{Profile}-package"` | The package folder name. Must be a folder inside `OutputRoot` (not empty, not rooted, no `..`): an `All` run empties it before writing. A folder that is or holds the project's sources (the API project, the UI folder, their repository), the user profile, the Desktop or Documents, or that holds a git repository, is refused before anything builds. |
| `Archive` | `$true` | `$true` writes zips, `$false` writes folders. Any other value is an error. |
| `ApiName`, `UiName` | `"{Profile}-api"`, `"{Profile}-ui"` | The part names, without extension (`.zip` is added when archiving). One file or folder name, never a path (`\`, `/`, `:` and `..` are refused), so a part is only written inside the package folder. An empty name writes that part straight into the package folder; an `All` run with both empty, or with both resolving to the same name, is refused. |
| `ZipLayout` | `"Flat"` | `Flat` puts the files at the zip's top level, `Wrapped` under one `ZipRoot` folder. |
| `ZipRoot` | `"{Profile}-{Part}"` | The top-level folder of a `Wrapped` zip. |
| `NameTransform` | `"None"` | `None`, `Kebab` (`My Client Test` and `MyClientTest` become `my-client-test`) or `Lower`. Applies to `{Profile}` in the names above only, never to the profile passed to `dotnet publish` or `--mode`. |
| `DateFormat` | `"yyyy_MM_dd"` | The .NET date format of `{Date}`. |
| `UiInstall` | `"npm ci"` | The dependency install, run once per run before the first UI build (`npm ci` becomes `npm install` when the UI has no `package-lock.json` or `npm-shrinkwrap.json`). An npm install is skipped when `node_modules` was installed after the last change to `package.json` and the lockfile, and an `npm ci` that fails with a system error while `node_modules` exists (a held file, not a lockfile out of sync, which still stops the run) is retried once as `npm install --no-save`. |
| `UiBuild` | `"npm run build -- --mode {Profile}"` | The UI build command, run through `cmd.exe` in the UI folder. Set in a project's entry, it runs as-is for every profile. A per-profile table is accepted: `@{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }`. Without one of the project's own: this default for a UI with env files (a profile without an env file warns and packages the API only), else `npm run build:<Profile>` when that script exists, the only `build*` script, or a menu. |
| `UiOutput` | `"dist"` | The build output folder, relative to the UI folder unless absolute. It must hold files written by this build: an old output left in place is refused as stale. |
| `UiProfiles` | `@("env\.env.*", ".env.*")` | Globs of the UI env files that name profiles (`.env.<Profile>`); `.env`, `.env.development`, `.env.local` and `.env.*.local` are never profiles. |
| `UiExclude` | `@("e2e", "docs")` | Folder names npm discovery never searches (besides `node_modules` and every folder whose name starts with a dot, such as `.git`). |
| `ApiKeep` | `@("appsettings.json", "appsettings.{Environment}.json")` | Settings files that stay in the API output. Pruning is the only filter of settings files: with the `PruneAppSettings` step off, everything published is packaged. |
| `ApiPrune` | `@("appsettings*.json")` | Globs of the files deleted from the top of the API output unless `ApiKeep` names them (step `PruneAppSettings`). |
| `ApiMarker` | `"web.config"` | The file the API output must hold (step `VerifyMarkers`). |
| `UiMarker` | `"index.html"` | The file the UI output must hold (step `VerifyMarkers`). |
| `UiRequire` | `@()` | Files the UI build needs, as path templates relative to the UI folder (tokens `{Profile}`, `{Environment}`, `{Project}`, `{Date}` and the path tokens; an unknown token stops the run before anything builds), for example `@("env\.env.{Profile}.local")` for a UI whose build bakes values from an untracked env file. Checked for every selected profile before anything builds (step `UiRequire`): the UI of a profile with a missing file is never built. |
| `BasePath` | not set | Project entries only: the dot path of the project's node in the machine-specific paths, when its name there differs. |

| Step | Default | What it does |
| --- | --- | --- |
| `InstallDependencies` | `$true` | Run `UiInstall` once before the first UI build. A failed install publishes nothing. |
| `PruneAppSettings` | `$true` | Delete the `ApiPrune` files that `ApiKeep` does not name. |
| `UiRequire` | `$true` | Check the `UiRequire` files of every selected profile before anything builds. A `Ui` run fails a profile with a missing file, naming the files; an `All` run warns, packages the API only and reports `Ui = Skipped`, `Status = Partial`. When every selected profile lacks its files the dependency install is skipped too. An `Api` run never checks. |
| `VerifyMarkers` | `$true` | Require `ApiMarker` / `UiMarker`. |
| `OpenFolder` | `"Ask"` | `"Ask"` prompts after the run, `$true` opens the package folder (their parent when several were written), `$false` never does. |

**Tokens:** `{Profile}` (the profile name; `NameTransform` applies in names), `{Project}` (the configured name, else the `.csproj` or UI folder name), `{Part}` (`api` / `ui`), `{Date}` (`DateFormat`), `{Version}` (in the names only - `OutputRoot`, `PackageFolder`, `ApiName`, `UiName`, `ZipRoot`: the `<Version>` of the API project file for the API part, the `version` of the UI's `package.json` for the UI part; in `OutputRoot` / `PackageFolder` the API version, else the UI version), `{Environment}` (in the names, `ApiKeep`, `ApiMarker`, `UiBuild` and `UiRequire`: the `EnvironmentName` the profile's `.pubxml` sets when the run has an API project, else the profile name - so a `Ui` run uses the profile name), and the path tokens `{Desktop}`, `{Dev}`, `{User}`, `{MachineType}`, `{RepoRoot}`, `{AppData}`. An unknown token, or one without a value on this machine, is an error. `PackageFolder = "{Environment}-package"` names the packages after the environment when the profile names hold spaces or differ from it. In `UiBuild`, `{Profile}` is the real profile name and `{Environment}` the environment, each quoted when it holds a space.

**`{Version}`:** only a `<Version>` in the project file itself counts (read by `Get-PublishPartVersion`), not one in `Directory.Build.props` and not `VersionPrefix`. A part about to be built whose name uses `{Version}` while no version is known fails the profile before anything builds. After a version bump an `Api` or `Ui` re-run leaves the older-named file of that part beside the new one: only an `All` run empties the package folder.

```powershell
# Configuration.local.psd1
PublishProject = @{
    Projects = @(
        @{ MyProject = @{ UiRequire = @("env\.env.{Profile}.local"); ApiName = "{Profile}-api-{Version}"; UiName = "{Profile}-ui-{Version}" } }
    )
}
```

**Consumer functions:** `Publish-Project`, `DotnetPublish`, `NpmRunBuild` (through `Get-PublishProjectSettings`, `Resolve-PublishProjectSteps`, `Resolve-PublishProjectPaths` and `Get-PublishPathTokens`)

**Example:**

```powershell
PublishProject = @{
    Defaults = @{ NameTransform = "Kebab" }                     # Deep-merges: only the keys that change
    Steps    = @{ OpenFolder = $false }
    Projects = @(
        @{ MyProject  = @{} }                                                       # Projects.MyProject.Api / .Ui
        @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}" } }                  # A script-per-environment UI
        @{ MyGrouped  = @{ BasePath = "Projects.MyOrg.MyGrouped" } }                # A node of another name
        @{ MyLegacy   = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }  # The DotnetPublish folder layout before 3.6.0
    )
}
```

### Visual Studio Solutions

Maps solution names to `.sln` file paths.

**Key:** `VisualStudioSolutions` → Array of `@{ Name; Solution }` entries, where `Solution` is a
dot-notation reference into the expanded paths (not a literal `.sln` path)

**Consumer function:** `Open-VisualStudio`

**Example:**

```powershell
VisualStudioSolutions = @(
    @{ Name = "ExampleProject"; Solution = "Projects.ExampleProject.Solution" }
)
```

### VS Code Projects

Maps project names to folder paths for VS Code.

**Key:** `VSCodeProjects` → Array of `@{ Name; Path }` entries (`Path` is a dot-notation
reference into the expanded paths, e.g. `"Projects.Self.Root"`)

**Consumer function:** `Open-VSCode`

### VS Code Workspaces Path

Folder holding the `.code-workspace` files that `Open-VSCodeWorkspace` (and the `Open-Workspace -VSCodeWorkspace` override) can open.

**Key:** `PathTemplates.Projects.Self.VSCodeWorkspaces` → `"{RepoRoot}\VSCode\Workspaces"`

**Consumer functions:** `Open-VSCodeWorkspace`, `Get-VSCodeWorkspaceNames`, `Open-Workspace`

Each `*.code-workspace` file in this folder is addressed by its base name (e.g. `MyStack.code-workspace` → `MyStack`). This is one of the `Projects.Self` paths (alongside `Root`, `Modules`, `Layouts`, etc.) that point inside the repository via the `{RepoRoot}` placeholder.

---

## Browser Groups

Defines hierarchical URL groups for the `Open-Browser` function. Supports three nesting patterns.

**Key:** `BrowserGroups` → Nested hashtable of group definitions

**Nesting patterns:**

1. **Simple URL list** - Array of URLs

    ```powershell
    Resources = @(
        "https://github.com/MyUser/MyFork",
        "https://github.com/MyUser/Obsidian"
    )
    ```

2. **Named URLs** - Array of objects with `Name` and `Url`

    ```powershell
    Documentation = @(
        @{ Name = "PowerShell Docs"; Url = "https://docs.microsoft.com/powershell/" },
        @{ Name = "GitHub"; Url = "https://github.com" }
    )
    ```

3. **Nested sub-groups** - Hashtable with sub-group objects

    ```powershell
    Development = @{
        Frontend = @(
            @{ Name = "React"; Url = "https://react.dev" }
        )
        Backend = @(
            @{ Name = ".NET Docs"; Url = "https://dotnet.microsoft.com/docs" }
        )
    }
    ```

4. **Mixed arrays** - Single group can contain both named URLs and nested sub-groups
    ```powershell
    MyGroup = @(
        "https://url1.com",
        @{ Name = "Named"; Url = "https://url2.com" },
        @{ SubGroup = @( ... ) }
    )
    ```

**Order matters for tab-aware browsers:** a group's URLs are kept as its window's first tabs in the order listed, with the first URL's tab active.

**Consumer functions:** `Open-Browser`, `Test-BrowserGroupAlreadyOpen`, `Resolve-SwaggerBrowserGroup`, `Get-SwaggerCloseTitlePatterns`, `Repair-BrowserGroupTab` (group order, handed on by `Open-Browser`)

**Important:** Names must be unique across all groups (used by `Test-BrowserGroupAlreadyOpen` for idempotency checking).

### Tab-Aware Browser Groups

**Key:** `BrowserGroupMatching.TabAware` - tuning for the tab-aware group check of every browser whose `Universal.Browsers.<Name>.TabAware` is `$true`.

- `TabReadMilliseconds` - how long one read of a window's tab strip keeps retrying while the browser builds its accessibility tree, which it builds lazily, per window (ships `1000`)
- `NewTabLoadSeconds` - how long to wait for a tab opened into a group's window to show its page title (ships `10`)
- `RepositoryHosts` - hosts whose URLs name a repository as `owner/repo`, each `@{ ReservedOwners = @(...) }`. A tab matches such a URL only when its title holds `owner/repo`, never on the owner or the host name alone. An owner URL (`https://host/owner`) matches only the owner's own page: the tab title up to its first ` - `, ` | `, ` · `, `(` or `: ` must be the owner, compared without case, spaces or punctuation, and hold no `/`; an owner page whose display name differs from the login is not recognized. First path segments listed under `ReservedOwners` are site pages, not owners. Ships `github.com` with `orgs`, `settings`, `marketplace`, `features`, `topics`, `sponsors`, `apps`, `notifications`, `explore`, `search`, `login`, `pulls`, `issues`, `new`, `codespaces`, `dashboard`, `trending` and `discussions`
- `TitleHints` - URL prefix to the text a tab title must hold for a URL starting with that prefix (the longest prefix wins). For pages of one site that only a title word tells apart, such as two mail accounts (`/mail/u/0/`, `/mail/u/1/`) whose titles both say "Inbox" but show different addresses: such a URL matches only a tab whose title holds its text as a whole word, and no other rule counts for it (ships empty)

**Consumer functions:** `Repair-BrowserGroupTab` (`TabReadMilliseconds`, `NewTabLoadSeconds`), `Set-WorkspaceWindowLayout` (`TabReadMilliseconds`, handed to `Sync-BrowserLayoutTab`), `Find-BrowserTabForUrl` (`RepositoryHosts`, `TitleHints`)

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
BrowserGroupMatching = @{
    TabAware = @{
        TabReadMilliseconds = 2000
        RepositoryHosts     = @{
            "git.example.com" = @{ ReservedOwners = @("explore", "admin") }
        }
        TitleHints          = @{
            "https://mail.example.com/mail/u/0/" = "you@example.com"
            "https://mail.example.com/mail/u/1/" = "you@work.example"
        }
    }
}
```

`RepositoryHosts` is a hashtable, so a new host merges in beside `github.com`; a host's `ReservedOwners` array replaces the shipped list for that host.

---

## Acrobat Configuration

PDF document groups for `Open-Acrobat`.

**Key:** `AcrobatPdfGroups` → Ordered list of `@{ <GroupName> = @( <paths> ) }`

An [ordered section](#ordered-sections): the menu offers the groups in the order written here, and
a group is defined exactly once. Paths are dot-notation references into the expanded paths.

**Consumer function:** `Open-Acrobat`

**Example:**

```powershell
AcrobatPdfGroups = @(
    @{ Learning = @("Learning.CSharpInDepth") }
    @{ ExampleManuals = @("Manuals.ExampleManual") }
)
```

---

## Obsidian Configuration

How `Open-Obsidian` addresses the vault and which Obsidian workspace a cold start lands on. `Open-Obsidian` drives Obsidian through its official command line interface (Obsidian 1.12.4+, enabled once per machine under Settings > General > Advanced > Command line interface or with `Enable-ObsidianCli`). Inside a workspace open it loads the Obsidian workspace named like the WinuX workspace when the vault has one - the name arrives through the `CurrentWorkspace` parameter `Open-Workspace` injects into every action - and `Parameters = @{ Workspace = "Name" }` on the action overrides that. The vault root itself is `PathTemplates.ObsidianDirectory`.

**Key:** `Obsidian` → Hashtable with three optional string keys

- `DefaultWorkspace` - Obsidian workspace to load on a cold start when neither `-Workspace` nor a same-named match resolves. Empty leaves Obsidian where it was (or to plugins such as Homepage). Never applied to an already-running Obsidian.
- `Vault` - Vault name for the CLI. Empty means the leaf folder of `PathTemplates.ObsidianDirectory`.
- `GitEndLocation` - Where the shell ends up after `Git-Obsidian`: `"Current"` (default) returns to the folder it was called from, `"Vault"` stays in the vault directory. An empty or unknown value behaves like `"Current"`.

**Consumer functions:** `Open-Obsidian` (`DefaultWorkspace`, `Vault`), `Git-Obsidian` (`GitEndLocation`)

**Example:**

```powershell
Obsidian = @{
    DefaultWorkspace = "Empty"   # cold start lands here unless a workspace resolves
    Vault            = ""        # folder name is the vault name
    GitEndLocation   = "Current" # Git-Obsidian returns to the calling folder
}
```

Deep-merges: set only the key you need in `Configuration.local.psd1`. Persisting `%LOCALAPPDATA%\Programs\obsidian` in `AutoPathAdditions` keeps the `obsidian` command on PATH for every shell; the function also probes that folder directly.

---

## Workspace Management

Defines workspaces and their associated actions.

### Default Workspace

Workspace opened when Enter is pressed with no input at the `Open-Workspace` menu.

**Key:** `DefaultWorkspace` → Workspace name (`"Default"` out of the box)

**Consumer function:** `Open-Workspace`

The name must have a `WorkspaceActions` entry - `Open-Workspace` only advertises the default in its prompt (`press [Enter] to open default workspace => Default`) when that entry exists. Set it to `""` to drop the offer: the prompt becomes `press [Enter] to cancel` and Enter exits without opening anything. Only the interactive Enter uses this; a mistyped `Open-Workspace Wrkspce` still exits rather than silently opening the default.

### Workspace Benchmark

Opt-in measurement of every workspace open. When enabled, `Open-Workspace` times each configured action, reads back the phase clock `Set-WorkspaceWindowLayout` publishes (`Preamble`, `Desktops`, `FancyZones`, `Wait`, `Normalize`, `Position`, `Snap`, `Verify`, `Retry`, `Save`), appends one row per workspace to `WorkspaceBenchmark.csv` next to the session logs through `Write-WorkspaceBenchmark`, and shows the result at the end of the open. Off by default, so a vanilla install prints exactly what it printed before.

**Key:** `WorkspaceBenchmark` → Hashtable

- `Enabled` - `$false` out of the box. `$true` records the row and shows the result after every open.
- `Display` - what the end of an open shows: `"Table"` (the workspace's recent runs, exactly as `Get-WorkspaceBenchmark -Workspace <name> -Formatted` prints them - the default), `"Line"` (one `Timing [Workspace] => ...` line listing the phases above 0.05 s, with `retries N` when the layout needed more than one attempt), or `"None"` (record only).
- `Last` - how many recent runs the `Table` display shows (`10`).
- `Source` - stamped on every row written while it is set (empty in the base and normally left so). `Measure-WorkspaceOpen` sets it to `Measure-WorkspaceOpen <session>` for the duration of an experiment, which is how `Get-WorkspaceBenchmark` tells the experiment's rows from your everyday opens and leaves them out unless asked (`-IncludeMeasured`).

**Consumer function:** `Open-Workspace` (records through `Write-WorkspaceBenchmark`, shows through `Get-WorkspaceBenchmark`)

Hashtables deep-merge, so opting in from `Configuration.local.psd1` needs only the flag; `Display` and `Last` fall through to the base.

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
WorkspaceBenchmark = @{
    Enabled = $true
}
```

The history can be read at any time with `Get-WorkspaceBenchmark` (`-Workspace`, `-Last`, `-Summary`, `-Formatted`), whether or not the automatic display is on. The rows are per-machine measurements and the file is git-ignored. To decide between configuration flags, do not compare rows by hand: `Measure-WorkspaceOpen` runs the interleaved experiment (teardown, settle, open, collect, repeat) on the shipped `Example` workspace or one of yours, forces this key on for its duration (with `Display = "None"` and a `Source` tag), restores it afterwards, and its table can be replayed with `Get-WorkspaceOpenMeasurement`.

### Workspace Actions

Every workspace the `Open-Workspace` menu offers, and what opening each one does. This is an
[ordered section](#ordered-sections): one single-key hashtable per workspace, the key being the
workspace name and the value its action list. The menu follows the order written here, and a
workspace is defined exactly once - there is no separate workspace list. Workspaces can be put inside
named [groups](#menu-groups), and several can be [opened in order](../modules/workflow.md#opening-several-workspaces).

**Key:** `WorkspaceActions` → Ordered list of `@{ <WorkspaceName> = @( <actions> ) }`, or of templated entries `@{ <WorkspaceName> = @{ Template = "<template>"; Variables = @{...}; Overrides = @{...}; Add = @(...) } }` (see [Workspace Templates](#workspace-templates))

**Format:** Same as `ProjectActions` - array of `@{ Action = "...", Parameters = @{ ... } }` objects

**Special actions:** Same as `ProjectActions` (`Open-ProjectTerminals-Or-RunProject`, `Return`).

**Project context (`{SelectedProjects}`):** A parameter whose FULL value is the literal string `"{SelectedProjects}"` resolves at runtime to the explicit `-Project` argument, otherwise to the projects selected by this workspace's `Open-Project` action, otherwise to the projects resolved up front (see the project scope below); when none exists the parameter is dropped so the action can no-op or apply its own default. Declaring consumers after the `Open-Project` action keeps the project that action actually returned in play. The one action that ships using it is `Open-ProjectSwagger`, the opt-in way to open a project's `Swagger` group:

```powershell
@{ Action = "Open-ProjectSwagger"; Parameters = @{ Project = "{SelectedProjects}" } }
```

Swagger is never added on its own - a workspace that does not declare that action runs no Swagger logic at all.

**Workspace name (`{Workspace}`):** `"{Workspace}"` anywhere in a value is the workspace's own name, in every workspace - plain ones included - so `@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "{Workspace}" } }` needs no editing when an entry is copied. It is substituted once at load by `Expand-WorkspaceTemplates`.

**Workspace context (`CurrentWorkspace`):** Every action that declares a `CurrentWorkspace` parameter receives the name of the workspace being opened; `Get-FilteredParams` drops it from actions that do not, and a configured `Parameters` value of that name wins over the injected one. `Open-Obsidian` uses it to load the Obsidian workspace of the same name when the vault has one, so a bare `@{ Action = "Open-Obsidian" }` under `WorkspaceActions.Server` lands Obsidian on its `Server` workspace with no per-entry configuration; `Parameters = @{ Workspace = "Name" }` overrides that.

**Machine scope and per-machine parameters (`Machine`, `LayoutMachine`, `MachineParameters`, `LayoutMachineParameters`):** An action may say where it runs and what differs per machine, with four optional keys. Every key takes the scope string `Test-MachineTypeScope` understands (`All`, one type, or several separated by `/`) - the same shape as the `TaskbarConfiguration` rows and the app CSVs' `Machine` column. Two axes:

- `Machine`, `MachineParameters` - matched against the **detected** machine type (`$global:MachineType`). Identity-shaped: a Work-only `Open-Outlook`. Tokens must exist in `ValidMachineTypes`.
- `LayoutMachine`, `LayoutMachineParameters` - matched against the **layout set** `Get-LayoutMachineType` resolves ([Layout Set Overrides](#layout-set-overrides): a non-empty `LayoutMachineTypeOverrides` entry, else `SmallDisplayMachineType` on a small display, else the detected type) - the set `Set-WorkspaceWindowLayout` reads the layout file from. Display-shaped: a window count that has to agree with the layout, such as `Open-Browser -Instances 2`. Tokens may also be any non-empty `LayoutMachineTypeOverrides` value or the `SmallDisplayMachineType` (a layout set such as `Temp` is not a machine type).

The two **scopes** decide whether the action runs: an absent or blank key means every machine, an action runs only when both match, the rest of the list runs unchanged, and a workspace whose every action is scoped to another machine is reported and skipped. The two **tables** vary one action that runs everywhere: `@{ "<scope>" = @{ <parameter overrides> } }`. `Parameters` is the default; every row whose scope covers this machine is deep-merged over a copy of it (nested hashtables merge key by key, everything else is replaced) - the `All` row first, then the other matching rows alphabetically, `MachineParameters` before `LayoutMachineParameters` so the layout set wins - and a parameter a row sets to `$null` is removed. The configured entry is never modified. The list is resolved by `Resolve-WorkspaceActions` before anything runs.

A token that is not a known type (or layout set) is reported with the workspace, action and table named and never matches, so a typo cannot silently skip or keep an action or a row.

**Project scope and per-project parameters (`Project`, `ProjectParameters`):** The project(s) of an open are known before anything launches: `-Project` on the command line, else the project menu (shown up front when the workspace's `Open-Project` action has no fixed project), else the fixed `Open-Project` projects. Two more optional keys follow the machine pattern for them:

- `Project = "MyProject/OtherProject"` - the action runs only when one of those projects is selected; `All` or an absent key means always, and with no project selected only an `All` scope runs.
- `ProjectParameters = @{ "<project scope>" = @{ <parameter overrides> } }` - rows merged over `Parameters` like `MachineParameters`, after the two machine tables; the `All` row first, then for each selected project in selection order the other rows covering it alphabetically, so with several selected projects the later one wins.

Tokens must be `ProjectActions` names; an unknown token is reported and never matches. The same projects reach `Set-WorkspaceWindowLayout` as `-Project`, which selects the layout file's [`ProjectOverrides`](#workspace-layouts).

```powershell
@{ Client = @(
        @{ Action = "Open-Project" }
        @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI") }; ProjectParameters = @{ MyProject = @{ Groups = @("AI", "MyProjectDocs") } } }
        @{ Action = "Open-DBeaver"; Project = "MyProject/OtherProject" }
        @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "{Workspace}" } }
    )
}
```

```powershell
# One Google window everywhere (fullscreen on the Laptop and Work layouts, and on the PC while
# LayoutMachineTypeOverrides redirects it to the Work layouts); two on the PC's own layout set
Gaming = @(
    @{ Action = "Open-Steam" }
    @{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") }; LayoutMachineParameters = @{ PC = @{ Instances = 2 } } }
    @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Gaming" } }
)
```

**Example:**

```powershell
WorkspaceActions = @{
    Learning = @(
        @{ Action = "Open-Terminal"; Parameters = @{} }
        @{ Action = "Open-VSCode"; Parameters = @{ Folder = "Notes" } }
        @{ Action = "Open-Browser"; Parameters = @{ Groups = @("Learning") } }
        @{ Action = "Open-Project"; Parameters = @{ Project = "Client"; RunApp = $true }; MachineParameters = @{ "Laptop/Work" = @{ RunApp = $null; Project = "ClientLite" } } }
        @{ Action = "Open-Outlook"; Machine = "Work" }
    )
}
```

**Consumer functions:** `Open-Workspace`, `Resolve-WorkspaceActions` (the scope filter), `Measure-WorkspaceOpen` (its pre-checks), `Resolve-WorkspaceTemplate` and `Expand-WorkspaceTemplates` (templated entries and `{Workspace}`), `Expand-MenuGroups` ([groups](#menu-groups))

### Workspace Templates

The action list several workspaces share, written once. A `WorkspaceActions` entry `@{ MyProject = @{ Template = "Project" } }` stamps the template out under its own name, so every workspace keeps its own layout file, open/close tracker entry, benchmark rows and Obsidian workspace.

**Key:** `WorkspaceTemplates` → Hashtable of template name → `@{ Variables = @{ <variable> = <default> }; Actions = @( <action entries> ) }` (`Variables` optional; a template action may carry an optional `Id` next to the ordinary keys, a stable name for overrides and anchors). The base ships one generic template, `Project`: the repository's browser group (named like the workspace unless `Repository` says otherwise), its VS Code folder, its layout file, landing on desktop 1 and closing the launching terminal tab. The shipped `WinuX` workspace is `@{ WinuX = @{ Template = "Project" } }`.

**Consumer functions:** `Resolve-WorkspaceTemplate` (expands one entry), `Expand-WorkspaceTemplates` (expands every entry once at load, called by `Load-PathConfiguration`), `Open-Workspace` (expands again when the command line sets a variable), `Test-ConfigurationSchema` (validation), `Add-Workspace -Template`

A templated `WorkspaceActions` entry takes four keys:

| Key | What it does |
| --- | ------------ |
| `Template` | The template's name (required). |
| `Variables` | Sets or replaces the template's variables for this workspace. |
| `Overrides` | Keyed by template action `Id`, else by action name (which must then be unique in the template - an ambiguous name is an error). The value merges over that action: it takes `Parameters`, `Machine`, `LayoutMachine`, `MachineParameters`, `LayoutMachineParameters`, `Project` and `ProjectParameters`; hashtables merge key by key, lists replace, a parameter or key set to `$null` is removed, and `"<Action>" = $null` drops the action. `Action` and `Id` cannot be overridden. |
| `Add` | More actions, placed just before the template's first `Set-WorkspaceWindowLayout` (the end of the list when there is none) unless they carry `Before = "<Id or action>"` or `After = "<Id or action>"`. |

**Variables.** `"{Name}"` as the whole value receives the variable's value as it is (a list, a hashtable, `$true`); inside a longer string it is replaced by the text of a scalar value (a list or hashtable there is an error). `{Workspace}` is built in (the entry's name); defaults may reference it and other variables, and a cycle is an error. Values come from the template's `Variables`, overlaid by the entry's `Variables`, overlaid by the command line: `Open-Workspace MyRepo -Repository OtherGroup` sets the variable for one open and is not forwarded to any action. Reserved names, never variables: `Workspace`, `SelectedProjects`, `ProjectName`, `Dev`, `User`, `MachineType`, `RepoRoot`, `AppData`. Any other unknown `{X}` in a templated workspace is an error, so a typo never reaches an action as literal text; a variable used without a value (declared `$null` and never set) is an error too.

**Errors.** An unknown template, a missing variable, an ambiguous or unmatched override, an unknown placeholder, a variable cycle or a bad anchor is logged at load (`... - the workspace opens nothing until this is fixed`) and reported by `Test-ConfigurationSchema`; the workspace stays in the menu and opening it repeats the errors and opens nothing.

**Local overlay.** `Configuration.local.psd1` merges `WorkspaceTemplates` template by template: a local template replaces the base template of the same name whole (no deep merge into it). Templates cannot extend other templates. `Load-PathConfiguration` keeps the raw templated definitions under the runtime key `WorkspaceTemplateEntries` and the load-time problems under `WorkspaceTemplateErrors`; neither is a configuration setting.

**Example:**

```powershell
WorkspaceTemplates = @{
    Project = @{
        Variables = @{ Repository = "{Workspace}" }
        Actions   = @(
            @{ Action = "Open-Browser"; Parameters = @{ Groups = @("{Repository}") } }
            @{ Action = "Open-VSCode"; Parameters = @{ Folder = "{Workspace}" } }
            @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "{Workspace}" } }
            @{ Action = "Focus-VirtualDesktop"; Parameters = @{ DesktopNumber = 1 } }
        )
    }
}

WorkspaceActions = @(
    @{ MyProject = @{ Template = "Project" } }
    @{ MyRepo = @{
            Template  = "Project"
            Variables = @{ Repository = "MyRepoDocs" }
            Overrides = @{ "Open-Browser" = @{ Parameters = @{ Groups = @("{Repository}", "AI") } } }
            Add       = @( @{ Action = "Open-Obsidian"; After = "Open-VSCode" } )
        }
    }
)
```

### Default VS Code Workspaces

Optionally maps an `Open-Workspace` name to a `.code-workspace` base name (under `VSCode\Workspaces`). When a workspace has an entry here, running it opens that `.code-workspace` in place of the project folder. (The window layout needs no adjustment for this - VS Code layout entries match by process, so the workspace window lands in the VS Code slot like any other VS Code window.) A command-line `-VSCodeWorkspace <name>` overrides this default; a bare `-VSCodeWorkspace` shows a selection menu. Empty (the default) means normal project-folder behaviour.

**Key:** `DefaultVSCodeWorkspaces` → Hashtable mapping workspace name → `.code-workspace` base name (empty `@{}` by default)

**Consumer functions:** `Open-Workspace`, `Open-VSCodeWorkspace`

**Example:**

```powershell
DefaultVSCodeWorkspaces = @{
    myrepo = "MyStack"   # `w myrepo` opens MyStack.code-workspace instead of the folder
}
```

### VS Code Profiles

VS Code profiles kept in the repository, one folder per catalogue entry, deployed by `Deploy-VSCodeProfiles` (opt in via `BootstrapConfig.Steps.VSCodeProfiles`) and captured back by `Export-VSCodeProfile`. A folder carries any of:

| File | Deployed as |
| ---- | ----------- |
| `settings.json` | symlink into the profile |
| `keybindings.json` | symlink; `keybindings.windows.json` wins on Windows when present |
| `tasks.json` | symlink |
| `snippets\` | directory symlink |
| `extensions.txt` | one extension id per line, `#` comments, optional `@version` pin; installed with `code --install-extension` |

**Key:** `VSCodeProfiles` → Hashtable

| Sub-key | Type | Default (base) | What it controls |
| ------- | ---- | -------------- | ---------------- |
| `Root` | string | `{RepoRoot}\VSCode\Profiles` | The profile folders; `{RepoRoot}`, `{User}` and `{AppData}` expand. |
| `Extensions` | string | `{RepoRoot}\VSCode\Extensions` | Local extensions: one unpackaged extension folder (with a `package.json`) each, such as a colour theme of your own. `Deploy-VSCodeProfiles` links every one into VS Code's extensions folder as `<publisher>.<name>-<version>` through `Install-VSCodeLocalExtensions`; they are never installed from the Marketplace and never pruned. A missing folder links nothing. |
| `UserData` | string | `{AppData}\Code\User` | VS Code's user data folder; its root is the `Default` profile, other profiles live under `profiles\<location>`. |
| `SettingsSync` | boolean | `$false` | `$false` installs extensions with `--do-not-sync`, so Settings Sync leaves them alone; `$true` installs them normally. Sync itself is never switched on or off. |
| `Prune` | boolean | `$false` | `$true` uninstalls extensions `extensions.txt` does not name (`-Prune` does it for one run). |
| `Catalogue` | ordered array | `@()` (empty) | One single-key hashtable per entry; `Target` is the VS Code profile it deploys onto (defaults to the entry name, `"Default"` is VS Code's built-in profile). |
| `Deploy` | hashtable | `@{ Default = @() }` | Per machine type, the catalogue entries it deploys; `Default` covers any machine type not listed. |

**Consumer functions:** `Resolve-VSCodeProfilesConfig` (and through it `Deploy-VSCodeProfiles`, `Export-VSCodeProfile`, `Get-VSCodeProfileLocation`, `Install-VSCodeLocalExtensions`)

**Example:**

```powershell
VSCodeProfiles = @{
    Catalogue = @(
        @{ MyProfile = @{ Target = "Default" } }
        @{ Writing = @{} }
    )
    Deploy    = @{
        Default = @("MyProfile")
        Work    = @("MyProfile", "Writing")
    }
}
```

See [Deploy-VSCodeProfiles](guides/application/Deploy-VSCodeProfiles.md) for the walkthrough.

### Workspace Layouts

Window placement configurations. Defined in `Layouts/{MachineType}/{WorkspaceName}_{MachineType}.psd1` files.

Each layout file specifies:

- **Monitors:** Virtual desktop layout mapping
- **Layout:** Array of window placement rules with ProcessName, WindowTitle, DesktopNumber, Zone, Monitor
- **ProjectOverrides** (optional, at the end of the file): project variants of the layout, `@{ "<project scope>" = @{ Monitors = @{...}; Layout = @(...) } }`

**Several windows of one process.** A layout may hold several entries of one process - two VS Code folders in two zones, or titled entries next to one untitled catch-all. Every window is claimed by one entry; the catch-all takes only the windows no titled sibling's title matches, wherever it sits in the file, and a titled entry never falls back to a window another entry's title matches. Anchor VS Code titles on the folder name as VS Code ends its caption (`MyProject - Visual Studio Code$`), since a bare name also matches a sibling folder containing it. Several entries in one zone stack in file order with the last on top, on every run (`Set-StackedWindowOrder`). A single untitled `Code` entry keeps taking every VS Code window.

**Project variants (`ProjectOverrides`).** When the workspace is opened for a covered project (see the project scope under [Workspace Actions](#workspace-actions)), `Merge-LayoutProjectOverrides` merges the block over the loaded layout: `Monitors` key by key (only the listed desktops change their zone layout); the override's `Layout` entries replace every base entry on the same desktop and monitor and are added for a desktop and monitor the base does not use. A key may cover several projects (`"MyProject/OtherProject"`); several selected projects apply in selection order and the later wins on the same desktop and monitor. Clearing a desktop and monitor without a replacement is not supported. Every block is validated on every open, selected or not: a project token that is not a `ProjectActions` name, an entry without `DesktopNumber` / `Monitor`, and a `Zone` missing from the zone layout its desktop and monitor end up with are errors, and a block with errors is not applied (the base layout is used). `Validate-Layout` reports the same errors, `Visualize-Layouts` draws one `PROJECT VARIANT [<key>]` drawing per variant, and `Update-LayoutSectionHeaders` leaves the block verbatim.

```powershell
# Client_PC.psd1 (end of file)
ProjectOverrides = @{
    "MyProject" = @{
        Monitors = @{ Primary = @{ VirtualDesktopLayouts = @{ 2 = "One" } } }
        Layout   = @(
            @{ ProcessName = "Code"; WindowTitle = "MyProject - Visual Studio Code$"; DesktopNumber = 2; Monitor = "Primary"; Zone = "Left" }
            @{ ProcessName = "Code"; WindowTitle = "MyProjectApi - Visual Studio Code$"; DesktopNumber = 2; Monitor = "Primary"; Zone = "Right" }
        )
    }
}
```

Which subfolder is read can be redirected per machine - see [Layout Set Overrides](#layout-set-overrides).

**Consumer functions:** `Set-WorkspaceWindowLayout`, `Merge-LayoutProjectOverrides` (`ProjectOverrides`)

---

## System Theme & Wallpaper

### Themes

Per-machine theme configuration (light/dark).

**Key:** `Themes.{MachineType}` → "Light" or "Dark"

**Consumer function:** `Set-SystemTheme`

The base ships `Themes` empty; `Set-SystemTheme -Auto` warns and leaves the theme as-is until you
set it in `Configuration.local.psd1` (there is no Dark fallback).

### Wallpaper Settings

Machine and theme-specific wallpaper configurations.

**Keys:**

- `WallpaperDarkSettings.{MachineType}` → Dark theme wallpaper paths (per monitor)
- `WallpaperLightSettings.{MachineType}` → Light theme wallpaper paths (per monitor)
- `WallpaperStyles` → Maps each `Style` name an entry may use (`Fill`, `Fit`, `Stretch`, `Tile`,
  `Center`, `Span`) to the registry `WallpaperStyle` value `Set-Wallpaper` writes. Ships complete;
  there is nothing to change unless you add a style Windows supports under a new name.

**Format:** Per-monitor array (order matters for multi-monitor setups)

**Consumer function:** `Set-Wallpaper`, `Set-SystemTheme`

The base ships both sections empty; `Set-Wallpaper` warns and leaves the wallpaper as-is until you
set them in `Configuration.local.psd1`.

The array does not have to match the display count. Monitors are paired with entries by index, and a
monitor past the end of the array **cycles** back to the start - a 2-entry array on 3 displays gives
the third display the first entry - with one warning when the counts differ. Only an empty array
leaves a display on the Windows default.

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
WallpaperDarkSettings = @{
    # Single-monitor machine: one file + style
    Test = @{ File = "Black.jpg"; Style = "Fill" }
    # Multi-monitor machine: one entry per monitor, in monitor order.
    # Fewer entries than monitors is allowed - they cycle.
    PC   = @{ Monitors = @(
        @{ File = "DarkPrimary.jpg"; Style = "Fill" }
        @{ File = "DarkSecondary.jpg"; Style = "Fill" }
    )}
}
```

File names resolve against the repository's `Wallpapers/` folder.

### Set-SystemTheme Step Toggles

Enables/disables the follow-up steps `Set-SystemTheme` runs after writing the theme registry
values. `SystemTheme` is a top-level section (not under `Universal`, and separate from the `Themes`
map above). Each step value is either a plain boolean or a per-machine-type hashtable with a
`Default` fallback (the `BootstrapConfig.Steps.WSL` shape). The whole section and individual keys
are optional - missing entries use the built-in defaults.

**Keys:**

- `SystemTheme.Steps.RefreshBrowserTabs` - `Refresh-BrowserTabs` (default: **off**; only runs when the theme actually changed)
- `SystemTheme.Steps.RestartExplorer` - `Restart-Explorer` (default: on)
- `SystemTheme.Steps.SetWallpaper` - `Set-Wallpaper -Auto -Theme <theme>` (default: on)
- `SystemTheme.Steps.SetLockScreenWallpaper` - `Set-LockScreenWallpaper -Theme <theme>` (default: on)

Everything defaults on except `RefreshBrowserTabs`. Restarting Explorer is what makes the new theme
visible on shell chrome, so it belongs to applying a theme rather than being collateral of it - skip
it and the taskbar and open Explorer windows keep the old theme until Explorer restarts on its own or
you sign out. The wallpaper steps are on because both functions no-op when their configuration
section is empty, so on the empty base config they apply nothing. Reloading every browser tab is the
one action with real collateral - it takes focus per window and hard-reloads pages, discarding
unsaved page state - so it is the only opt-in step.

`RestartExplorer` runs *before* the wallpaper steps and must stay there: restarting Explorer
afterwards can make Windows reload stale wallpaper cache data and revert the desktop image.

Per invocation, `Set-SystemTheme -Skip <steps>` forces steps off and `Set-SystemTheme -Include <steps>`
forces them on, both overriding this config (`-Skip` wins when a step appears in both).

**Consumer functions:** `Set-SystemTheme`, `Resolve-SystemThemeSteps`

**Example:**

```powershell
# Configuration.local.psd1 - hashtables deep-merge per key, so only the steps
# you change need restating:
SystemTheme = @{
    Steps = @{
        RefreshBrowserTabs = $true
    }
}

# Per-machine-type value with Default fallback:
SystemTheme = @{
    Steps = @{
        SetLockScreenWallpaper = @{ Default = $true; Work = $false }
    }
}
```

---

## System Configuration

### Locale & Language

**Keys:**

- `Locales` - [Ordered section](#ordered-sections): `@( @{ German = @{ Code = "de-DE"; GeoId = 94 } } ... )`, offered in the order written
- `Locales.<Name>.Formats` - Optional hashtable of date and time patterns, e.g. `Formats = @{ ShortDate = "dd.MM.yyyy"; LongTime = "HH:mm:ss" }`. Keys: `ShortDate`, `LongDate`, `ShortTime`, `LongTime`, written by `Set-Locale` to `sShortDate`, `sLongDate`, `sShortTime` and `sTimeFormat` under `HKCU:\Control Panel\International` after the culture is set. A key left out keeps the culture's own pattern; `Test-ConfigurationSchema` reports any other key.
- `DisplayLanguages` - Hashtable keyed by language name → language code. `Set-DisplayLanguage` sets it as the display language override and installs its language pack when it is missing
- `DefaultLocale` / `DefaultDisplayLanguage` - Select which named entry Bootstrap applies (also the Enter default in the interactive menu)
- `SystemLanguageSettings` - Hashtable of two booleans, `WelcomeScreen` (the sign-in screen and system accounts) and `NewUser` (accounts created afterwards). `Copy-LanguageSettingsToSystem` passes them to `Copy-UserInternationalSettingsToSystem` when the opt-in Bootstrap step `SystemLanguageSettings` runs. The base ships both `$true`, so the step switch is the only off switch; the copy is skipped with a warning while the language list differs from `DefaultKeyboardLayoutSet`.

**Consumer functions:** `Set-Locale`, `Set-DisplayLanguage`, `Copy-LanguageSettingsToSystem`

The base ships the locale and display language keys empty; both consumers warn and leave the system language settings as-is
until you set them in `Configuration.local.psd1`. Each setting has its own Windows mechanism, so no two functions write the same thing: the language list and default keyboard belong to `Set-KeyboardLayouts`, the display language override to `Set-DisplayLanguage`, the culture, home location and formats to `Set-Locale`.

### Keyboard Layouts

**Key:** `KeyboardLayouts` → Hashtable mapping layout name → hex layout code
(e.g. `@{ "German" = "00000407"; "US" = "00000409" }`); `KeyboardLayoutSets` names layout
combinations as an [ordered section](#ordered-sections)
(`@( @{ "German-US" = @("German", "US") } ... )`, offered in the order written) and
`DefaultKeyboardLayoutSet` selects the set to apply

**Consumer functions:** `Set-KeyboardLayouts`, `Resolve-LanguageListPlan` (and through it `Set-DisplayLanguage` and `Copy-LanguageSettingsToSystem`, which compare against `DefaultKeyboardLayoutSet`)

The base ships these empty; `Set-KeyboardLayouts` warns and leaves the layouts as-is until you set
them in `Configuration.local.psd1`. A set is the whole user language list: its languages in order, each with exactly the set's layouts; languages outside the set are removed, and the set's first layout becomes the default keyboard.

### Power Plans

Per-machine power plan configuration.

**Key:** `PowerPlans.{MachineType}` → Power plan name or GUID

**Consumer function:** `Set-PowerPlan`

The base ships `PowerPlans` empty; `Set-PowerPlan -Auto` warns and leaves the active plan as-is
until you set it in `Configuration.local.psd1` (there is no Balanced fallback).

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
PowerPlans = @{
    PC     = "High performance"
    Laptop = "Balanced"
}
```

### Power Timeouts

Per-machine sleep, hibernate and display timeouts, in minutes (`0` = never).

**Key:** `PowerTimeouts.{MachineType}` → Hashtable of `SleepPluggedIn`, `SleepOnBattery`, `HibernatePluggedIn`, `HibernateOnBattery`, `DisplayPluggedIn`, `DisplayOnBattery`

**Consumer function:** `Set-PowerPlan` (`-Auto`)

`Set-PowerPlan -Auto` writes each configured timeout into every power scheme (so a plan switch keeps it) and re-activates the current scheme; a key left out is not managed, an unknown key or a negative value is warned about and skipped. The base ships `PowerTimeouts` empty, so no timeout changes until you set one in `Configuration.local.psd1`.

**Example (a machine that runs unattended jobs: never sleeps on mains power, the display still turns off):**

```powershell
PowerTimeouts = @{
    PC = @{ SleepPluggedIn = 0; HibernatePluggedIn = 0 }
}
```

### Power Button Actions

Power button and lid close behavior per machine type.

**Key:** `PowerButtonActions.{MachineType}` → Hash of power button configurations

**Consumer function:** `Set-PowerButtonActions`

The base ships `PowerButtonActions` empty; `Set-PowerButtonActions -Auto` warns and leaves the
power settings as-is until you set it in `Configuration.local.psd1` (it no longer applies
hardcoded defaults).

### Automatic Lock

What locks the machine or asks for sign-in on its own, per machine type.

**Key:** `AutoLock.{MachineType}` → Hashtable of `RequireSignInPluggedIn`, `RequireSignInOnBattery`, `ScreenSaver`, `ScreenSaverLock`, `DynamicLock` (`$true` / `$false`) and `InactivityLockSeconds` (seconds, `0` = off, at most `599940`)

**Consumer function:** `Set-AutoLock` (`-Auto`)

`RequireSignInPluggedIn` / `RequireSignInOnBattery` are written as powercfg `CONSOLELOCK` into every power scheme, so a plan switch keeps them; when both are `$false`, "If you've been away" (`DelayLockInterval`, read by modern standby machines) is set to Never too. `ScreenSaver` and `ScreenSaverLock` are the current user's screen saver and its "On resume, display logon screen" box, `InactivityLockSeconds` is the machine inactivity limit policy (`InactivityTimeoutSecs`) and `DynamicLock` is the lock that follows a paired phone. A key left out is not managed; an unknown key or a value of the wrong type is warned about and skipped. The base ships `AutoLock` empty, so nothing changes until you set it in `Configuration.local.psd1`.

**Example (a machine that must never lock or ask for sign-in on its own):**

```powershell
AutoLock = @{
    PC = @{
        RequireSignInPluggedIn = $false
        RequireSignInOnBattery = $false
        ScreenSaver            = $false
        ScreenSaverLock        = $false
        InactivityLockSeconds  = 0
        DynamicLock            = $false
    }
}
```

### Windows Update

When Windows Update installs updates and restarts the machine on its own, per machine type.

**Key:** `WindowsUpdate.{MachineType}` (or `WindowsUpdate.Default`, used when the machine type has no entry) → Hashtable of `Mode` (`"Automatic"`, `"Notify"`, `"Scheduled"`, `"Disabled"`), `InstallDay` (`"Everyday"`, `"Sunday"` ... `"Saturday"`) and `InstallHour` (`0`-`23`) for `Scheduled`, and `ActiveHoursStart` / `ActiveHoursEnd` (`0`-`23`, both or neither, a window of 1 to 18 hours that may wrap past midnight)

**Consumer function:** `Set-WindowsUpdate` (`-Auto`)

The values are the machine-wide Windows Update policy under `HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`. `Notify` lets Windows check and say updates are waiting while nothing downloads, installs or restarts until you start it; `Scheduled` installs on `InstallDay` at `InstallHour`; `Disabled` turns automatic updates off; `Automatic` removes the values these modes write, and without active hours the active hours policy too. A present machine-type entry wins over `Default`. A key left out is not managed; an unknown key or an invalid value is warned about and skipped. `Notify` does not stop the restart that follows an install you start: restart right after installing. The base ships `WindowsUpdate` empty, so nothing changes until you set it in `Configuration.local.psd1`.

**Example (nothing installs on its own, the Work machine installs on Sundays):**

```powershell
WindowsUpdate = @{
    Default = @{ Mode = "Notify" }
    Work    = @{ Mode = "Scheduled"; InstallDay = "Sunday"; InstallHour = 3; ActiveHoursStart = 7; ActiveHoursEnd = 19 }
}
```

### Taskbar Configuration

Pinned apps, applied by `Configure-Taskbar`. A flat, ordered array (entry order sets pin order);
each row is machine-scoped through its `Machine` field.

**Key:** `TaskbarConfiguration` → Array of `@{ Name; Type; Value; Machine }` rows (a `Path` row may add `Aumid`, see below), where `Type`
is `AUMID` or `Path` and `Machine` is a scope string (`All`, `Test`, `PC/Laptop`, ...) matched
against the current machine type by `Test-MachineTypeScope` - the same gate the app CSVs use. A
row without `Machine` (or a blank one) defaults to `All`, so one list can drive every machine.
Keep your real, machine-tagged list in `Configuration.local.psd1` (it replaces the base array
wholesale on merge). The base ships the section empty; `Configure-Taskbar` warns and leaves the
existing pins as-is until it is set (an empty list never clears your pins).

A `Path` row may additionally carry an `Aumid` key for apps that register their own
AppUserModelID at runtime via `SetCurrentProcessExplicitAppUserModelID` - Eclipse/SWT apps such
as DBeaver, and some Java and Electron apps. The taskbar groups a pin with a running window only
when both carry the same identity: without `Aumid`, such an app's pin is identified by the exe
path while its window is identified by the runtime AUMID, so launching it opens a second,
separate taskbar icon next to the pin. With `Aumid`, `Configure-Taskbar` pins the row through a
shortcut stamped with that identity (via `Set-ShortcutAumid`), and the running window docks onto
the pin:

```powershell
@{ Name = "DBeaver"; Type = "Path"; Value = "{User}\AppData\Local\DBeaver\dbeaver.exe"; Aumid = "DBeaver"; Machine = "All" }
```

**Discovering a runtime AUMID.** `Get-StartApps` only shows the identity a shortcut declares -
for exactly the apps that need this key, that differs from the identity the running process
registers. To read the runtime identity, launch the app, use it once (open a file/connection so
Windows records a jump list), then match its jump-list file name against a candidate identity -
the file name is a CRC64 hash of the uppercased AUMID:

```powershell
# Hash a candidate AUMID (e.g. "DBeaver") and look for a matching jump-list file:
#   $env:APPDATA\Microsoft\Windows\Recent\AutomaticDestinations\<hash>.automaticDestinations-ms
# For SWT/Eclipse apps the AUMID is usually the plain product name ("DBeaver").
```

Alternatively, right-click the running app's taskbar icon → Pin to taskbar, then read the
identity the shell recorded on the created pin:

```powershell
$pin = "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\<App>.lnk"
(New-Object -ComObject Shell.Application).Namespace((Split-Path $pin)).ParseName((Split-Path $pin -Leaf)).ExtendedProperty("System.AppUserModel.ID")
```

**Consumer functions:** `Configure-Taskbar`, `Clear-TaskbarPins`, `Unpin-TaskbarApps`

### Kill-All Step Toggles

Enables/disables individual `Kill-All` cleanup steps. `KillAll` is a top-level section (not under `Universal`). Each step value is either a plain boolean or a per-machine-type hashtable with a `Default` fallback (the `BootstrapConfig.Steps.WSL` shape). The whole section and individual keys are optional - missing entries use the built-in defaults (everything on except `ReloadProfile`), so an absent section reproduces the classic full run.

**Keys:**

- `KillAll.Steps.VirtualDesktops` - `Remove-VirtualDesktops` (default: on)
- `KillAll.Steps.Docker` - `DockerWizard -Stop` (default: on)
- `KillAll.Steps.Browsers` - `Terminate-AllBrowserProcesses` (default: on)
- `KillAll.Steps.VisibleWindows` - `Terminate-AllProcessesWithVisibleWindows` (default: on)
- `KillAll.Steps.NamedProcesses` - `Terminate-AllProcessesByName` (default: on)
- `KillAll.Steps.TerminalTabs` - `Terminate-WindowsTerminalTabs` (default: on)
- `KillAll.Steps.CenterTerminal` - `Center-Terminal`, only without `-IncludeCurrent` (default: on)
- `KillAll.Steps.FocusTerminal` - `Focus-TerminalTab`, only without `-IncludeCurrent` (default: on)
- `KillAll.Steps.ReloadProfile` - `Reload-PowerShellProfile` (default: **off**)
- `KillAll.EverythingExclusions` - Process names that survive even `Kill-All -Everything`, which closes the apps in `Universal.VisibleWindowExclusions` too. Entries have the same shape as there: a name, or `@{ Name = "<process>"; Machine = "PC/Work" }`. The base ships `WindowsTerminal` (the shell running the cleanup) and the three PowerToys entries (load-bearing, see [Process Cleanup](#process-cleanup)). An array replaces the base list wholesale, so restate those names when you add one. A name here also wins over `Universal.TerminateProcessNames`. Two things it does not decide: Docker Desktop, which the `Docker` step stops and `-Skip Docker` keeps, and browser windows, which the `Browsers` step closes. When the list is empty, the apps are left alone with a warning.

Per invocation, `Kill-All -Skip <steps>` forces steps off and `Kill-All -Include <steps>` forces them on, both overriding this config (`-Skip` wins when a step appears in both). `Kill-All -Everything` forces on every step that closes something: all but `CenterTerminal`, `FocusTerminal` and `ReloadProfile`.

**Consumer functions:** `Kill-All`, `Resolve-KillAllSteps`; `EverythingExclusions` through `Resolve-VisibleWindowExclusions -Everything`: `Terminate-AllProcessesWithVisibleWindows`, `Terminate-AllProcessesByName`, `Report-KillAllSurvivors`

**Example:**

```powershell
# Configuration.local.psd1 - hashtables deep-merge per key, so only the steps
# you change need restating:
KillAll = @{
    Steps = @{
        Docker = $false
    }
}

# Per-machine-type value with Default fallback:
KillAll = @{
    Steps = @{
        Docker = @{ Default = $true; Laptop = $false }
    }
}

# Keep one more app open through Kill-All -Everything. An array replaces the base
# list, so its names are restated:
KillAll = @{
    EverythingExclusions = @(
        "WindowsTerminal"
        "PowerToys"
        "PowerToys.FancyZones"
        "PowerToys.Settings"
        "MyWidgetApp"
    )
}
```

---

## Symbolic Links

Defines symbolic links created by `SymbolicLinkMaker`.

**Key:** `PathTemplates.SymbolicLinks` → Nested hashtable of symlink definitions

The base ships only the framework entries: `PowerShell.Profile` and `PowerShell.Configuration`
(what persists WinuX into every new shell) plus the three PowerToys FancyZones files the window
layouts need. Everything else (Git, FastFetch, Oh My Posh, Windows Terminal, LazyGit, ...) is a
commented example - copy the ones you want into `Configuration.local.psd1`.

**Format:**

```powershell
SymbolicLinks = @{
    PowerToys = @{
        Settings = @{
            Path   = "{AppData}\Microsoft\PowerToys\PowerToys Run\Settings.json"
            Target = "{RepoRoot}\Windows\PowerToys\Settings.json"
        }
    }
    VSCode = @{
        Path   = "{AppData}\Code\User\settings.json"
        Target = "{RepoRoot}\VSCode\settings.json"
    }
}
```

**Path detection:**

- Forward slashes (`/`) in `Target` → Creates WSL symlink
- Backslashes (`\`) in `Target` → Creates Windows symlink

The global instruction files of the AI apps (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`) and Claude
Code's managed settings are not symbolic link entries: the rules are an [AI artifact](#ai-artifacts)
that `Deploy-AiArtifacts` links (the managed settings as an administrator-owned copy, never a link).

**Consumer function:** `SymbolicLinkMaker`

---

## Git Configuration

**Key:** `GitConfig` → Hashtable of Git settings

**Subkeys:**

- `UserName` - Git commit author name (applied as `git config --global user.name`)
- `UserEmail` - Git commit author email (applied as `git config --global user.email`)
- `WingetPackageId` - The WinGet package id used to install Git

**Consumer function:** `Install-Git`

**Applied during:** Bootstrap with `git config --global` commands

---

## Git Status Arguments

**Key:** `GitStatusArguments` → Array of strings, one element per `git status` argument (default `@('--short')`)

The arguments `GitStatus` (alias `gs`) passes to `git status` when it is called with none. An empty array runs a plain `git status`. Arguments given on the call (`gs -v -v -u`) replace the configured ones entirely. An array replaces wholesale in `Configuration.local.psd1`, so supply the whole list there.

**Consumer function:** `GitStatus`

**Example:**

```powershell
# Configuration.local.psd1 - the verbose output GitStatus showed before it became configurable
GitStatusArguments = @('-v', '-v', '-u')
```

---

## NuGet Configuration

**Key:** `PathTemplates.NuGetConfig` → Source and destination paths

**Consumer function:** `Configure-NuGetConfig`

---

## npm Configuration

**Keys:**

- `PathTemplates.NpmConfig` → The user npmrc the registry tokens are written into (default `"{User}\.npmrc"`)
- `NpmRegistries` → Array of private npm registries, one hashtable per registry:
    - `Url` - the registry URL (required, `http://` or `https://`; one trailing slash is added). Its token line in the npmrc is `//<host><path>:_authToken=<token>`.
    - `Scope` - optional package scope (`"@my-org"`). When set, `<Scope>:registry=<Url>` is written too, so the scope's packages come from this registry.

The base ships one entry, GitHub Packages without a scope. One token (for GitHub Packages a personal access token with `read:packages`) is asked on the terminal and written for every registry that is not configured yet. An array replaces wholesale in `Configuration.local.psd1`, so list every registry there:

```powershell
NpmRegistries = @(
    @{ Url = "https://npm.pkg.github.com/"; Scope = "@my-org" }
)
```

**Consumer function:** `Configure-NpmConfig`

---

## Bootstrap Configuration

Settings used during the Bootstrap process.

### PackageManagers

**Key:** `PackageManagers` → Array of opted-in package managers (`"WinGet"`, `"Scoop"`, `"Chocolatey"`)

**Consumer function:** [`Resolve-PackageManagers`](../modules/bootstrap.md#resolve-packagemanagers), and through it [`Bootstrap`](../modules/bootstrap.md#bootstrap) and [`Upgrade-All`](../modules/system.md#upgrade-all)

The opt-in list of package managers WinuX uses. A manager absent from this list is never installed by Bootstrap and never touched by `Upgrade-All`.

Being listed is necessary but not sufficient: `Resolve-PackageManagers` also drops a listed manager whose effective app list has no entries for the current machine type (overlay included), because installing a package manager that then manages nothing is a download, a PATH entry and a shim directory bought for no apps. The list and the CSVs therefore cannot drift into that state - emptying an overlay is enough to stop installing its manager.

The base ships **WinGet alone**: it carries the framework apps (PowerShell, Windows Terminal, PowerToys), while `ScoopApps.csv` and `ChocolateyApps.csv` ship empty. Add a manager in `Configuration.local.psd1` when your overlay gives it apps - arrays replace wholesale on merge, so name every manager you want, not just the additions:

```powershell
PackageManagers = @("WinGet", "Scoop")
```

Anything other than the three valid values is reported as unknown rather than silently ignored.

### BootstrapConfig

**Key:** `BootstrapConfig` → Hashtable of bootstrap process settings

**Subkeys:**

- `LogFileLocation` / `LogFilePrefix` - Where the bootstrap log is written (default: Desktop, `BootstrapLog`).
- `RepositoryUpdateScope` - **Which** repository groups Bootstrap clones/updates, per machine type.
  Each value is `"All"` or one or more group names from [`RepositoryGroups`](#repository-groups),
  written as a comma-separated string (`"Work, Private"`) or an array (`@("Work", "Private")`).
  Matched case-insensitively and kept in the order given; `Default` covers unlisted types;
  absent → `"All"`. Resolved by `Resolve-RepositoryUpdateScope`. **Whether** the step runs at
  all is `Steps.RepositoryUpdate` below - this key has no off value.
- `Steps` - Per-step toggles for the Bootstrap sequence, resolved by `Resolve-BootstrapSteps`.
  Each step is either a plain boolean or a per-machine-type hashtable with a `Default` fallback
  (e.g. `WSL = @{ Default = $true; Test = $false }`). The whole section and individual keys are
  optional - missing entries use the built-in defaults. Most steps default on because their
  functions no-op when their configuration section is empty; the steps that act the moment they
  run default OFF and are opted into here: `MicrosoftActivationScripts`, `Win11Debloat`,
  `DeveloperMode`, `ClassicContextMenu` (`Enable-ClassicContextMenu` overrides Explorer's context menu
  classes for the current user and restarts Explorer, so right click opens the classic menu on Windows 11),
  `SystemLanguageSettings` (`Copy-LanguageSettingsToSystem` copies the user's display language, keyboards and formats to the sign-in screen and new users as [`SystemLanguageSettings`](#locale--language) says; needs administrator privileges),
  `NuGetConfig` (prompts for a GitHub PAT), `NpmConfig` (prompts for a GitHub
  PAT and writes it into the user npmrc for [`NpmRegistries`](#npm-configuration)), `UpgradeAll` (`Upgrade-All` runs
  an upgrade of every WinGet, Scoop and Chocolatey app, so it upgrades every package
  already on the machine, not only the ones WinuX installs - the base spells this one out as
  `$false` rather than leaving it to the default), `AiArtifacts` (machine-global AI skills, mods,
  rules, prompts and agents linked into the apps [`AiArtifacts.Deploy`](#ai-artifacts) names via
  `Deploy-AiArtifacts` - see [AI Artifacts](../ai/artifacts.md)), `AiMarketplaces` (Claude Code plugin marketplaces registered in the user's
  Claude Code settings and their plugins installed through the CLI via `Deploy-AiMarketplaces` - see [AI Mods - Marketplaces](../ai/mods.md#marketplaces)),
  `AiMcpServers` (the MCP servers of [`AiMcpServers`](#ai-mcp-servers) added to Claude Code through its CLI and to Codex's
  `config.toml` via `Deploy-AiMcpServers` - see [AI MCP Servers](../ai/mcp-servers.md)),
  `AiProfileInit` (with an [`AiProfiles`](#ai-profiles) profile active, `Initialize-AiProfile` walks its
  one-time sign-ins at the terminal and waits for each, so an unattended run leaves it off; off with a
  profile active, Bootstrap only warns and names the function - see [AI Profiles](../ai/profiles.md#setting-up-a-machine)),
  `ObsidianCli` (`Enable-ObsidianCli -CreateIfMissing`
  writes `"cli": true` into Obsidian's per-machine `%APPDATA%\obsidian\obsidian.json`, which a synced vault never carries,
  so `Open-Obsidian` can load workspaces - see [Enable-ObsidianCli](guides/application/Enable-ObsidianCli.md)),
  `VSCodeProfiles` (`Deploy-VSCodeProfiles` links the profile files of the [`VSCodeProfiles`](#vs-code-profiles)
  entries this machine type deploys, registers missing profiles in VS Code's state and installs their extensions),
  `RepositoryUpdate` (clones and pulls every repository the machine's `RepositoryUpdateScope`
  names, which reaches outside this repository the moment it runs - forks that want the previous
  always-on behaviour set it `$true`; how each repository is updated, including whether the default
  branch is fast-forwarded too, follows [`RepositoryUpdate`](#repository-update)), `LockedStartLayout`.
  `StartupTasks` is one of the steps that default on: right after `SymbolicLinks` it runs `Set-StartupTasks`, which registers the scheduled tasks behind the [startup tasks](#startup-tasks) of the `SignIn`, `Unlock` and `Wake` triggers and removes the ones nothing needs any more - nothing at all while `Startup.Tasks` is empty. `LoginItems`, also on by default, follows it and runs `Set-LoginItems`, which adds the [login items](#login-items) to the user's Run key - nothing while `LoginItems` is empty. Per invocation,
  `Bootstrap -Skip <steps>` / `-Include <steps>` override this config. The full step list in execution
  order is documented next to the section in `Configuration.psd1`. Every
  deprecated key or step name still in use is reported by `Test-ConfigurationSchema` at every
  profile load and at the start of every `Bootstrap` - see [Deprecated Keys](#deprecated-keys).
- `PersonalSteps` - Fork-defined optional bootstrap steps run right after `Upgrade-All`. Each
  entry is either a function name string (runs on every machine type) or a hashtable
  `@{ Function = "Install-MyTool"; Machine = "PC/Laptop" }` gated per machine type exactly like
  the app CSVs' `Machine` column (`All` covers every machine; tokens are validated via
  `Test-MachineTypeScope`, so unknown machine types are reported instead of silently never
  matching). An entry may instead run an external program or script:
  `@{ Command = "{Dev}\MyRepo\install.ps1"; Arguments = @("deploy"); Machine = "All" }`.
  `Command` is a full path (placeholders and `%VARIABLES%` expanded, written with backslashes,
  absolute after expansion; it runs in its own folder) or a bare program name found on `PATH`;
  `.ps1` runs in a child `pwsh -NoProfile -File`, `.exe` / `.cmd` / `.bat` directly.
  `Arguments` (a string or an array) are expanded the same way; write paths there with
  backslashes too, since a `/` path that expands to a drive becomes a WSL `/mnt` path.
  `Elevation = "Administrator"` marks a `Command` entry that needs administrator rights and is
  announced before it runs (Bootstrap itself runs elevated, so on Windows every entry does).
  What a `Command` prints is shown line by line and kept in the Bootstrap log.
  `Interactive = $true` gives it the console itself instead, for a program that asks something,
  draws a menu or prints what must not be logged; the log then has none of its output.
  Valid keys: `Function`, `Command`, `Arguments`, `Machine`, `Elevation`, `Interactive`. The base ships an
  empty list, so a vanilla bootstrap runs none; a fork lists its personal tools in
  `Configuration.local.psd1`. Functions and bare names that do not resolve are skipped with a
  warning; an invalid entry, a missing path, a non-zero exit code or a function that throws
  fails that entry, the others still run, and `Bootstrap` names the failed entries at the end
  instead of reporting success. Every entry reruns on every `Bootstrap`, so make each one safe
  to rerun; a recurring run is a [startup task](#startup-tasks), not a personal step. An entry
  whose script lives in another repository needs `Steps.RepositoryUpdate` on, or that clone
  already in place.
- `ExternalScripts` / `LocalScripts` - URLs and vendored script paths used by optional steps
  (Microsoft Activation Scripts, Win11Debloat; the `MicrosoftActivationScripts` URL entry is not
  read today, that step uses its built-in URL). The steps themselves are enabled via
  `Steps.MicrosoftActivationScripts` / `Steps.Win11Debloat` (both off by default).
- `DataFiles` - Repo-relative paths to the three package CSVs and the Conda environments folder.

**Consumer functions:** `Bootstrap`, `Install-Bootstrap`

### Taskbar Settings

**Key:** `TaskbarSettings` → Hashtable of per-control values; the programmatic equivalent of the
Settings > Personalisation > Taskbar page. Every key mirrors one control on that page one-to-one:
the checkboxes and toggles take `$true` / `$false`, the dropdowns take one of the named tokens
listed below (case insensitive, PascalCase of the dropdown label). Keys left out of the
configuration are not touched; when the section is absent or empty (the shipped default - it is
fully commented), Bootstrap changes nothing. A fork opts in via `Configuration.local.psd1`.

The commented lines are not placeholders. They are the taskbar WinuX recommends and its author
runs on every machine - search hidden, task view off, buttons combined, bar auto-hidden - so the
window layouts do the work instead of the shell chrome. Uncomment the lot to get exactly that, or
cherry-pick individual controls.

Every control is a per-user `HKCU` registry value that Explorer only reads on startup, so one
Explorer restart follows when any of them changed. Most are DWords; `AutomaticallyHideTheTaskbar`
is one bit inside Explorer's `StuckRects3` binary blob, rewritten in place so the surrounding
bytes are preserved.

**Valid keys** (the page's controls in PascalCase, in page order):

| Key | Accepted values |
| --- | --- |
| `Search` | `Hide`, `SearchIconOnly`, `SearchBox`, `SearchIconAndLabel` |
| `TaskView` | `$true` / `$false` |
| `Resume` | `$true` / `$false` |
| `EmojiAndMore` | `Never`, `WhileTyping`, `Always` |
| `PenMenu` | `$true` / `$false` |
| `TouchKeyboard` | `Never`, `Always`, `WhenNoKeyboardAttached` |
| `TaskbarAlignment` | `Left`, `Centre` (`Center` also accepted) |
| `AutomaticallyHideTheTaskbar` | `$true` / `$false` |
| `ShowBadgesOnTaskbarApps` | `$true` / `$false` |
| `ShowFlashingOnTaskbarApps` | `$true` / `$false` |
| `ShowTaskbarOnAllDisplays` | `$true` / `$false` |
| `TaskbarAppsOnMultipleDisplays` | `AllTaskbars`, `MainTaskbarAndTaskbarWhereWindowIsOpen`, `TaskbarWhereWindowIsOpen` |
| `ShareAnyWindowFromTaskbar` | `$true` / `$false` |
| `SelectFarCornerToShowDesktop` | `$true` / `$false` |
| `CombineTaskbarButtonsAndHideLabels` | `Always`, `WhenTaskbarIsFull`, `Never` |
| `CombineTaskbarButtonsAndHideLabelsOnOtherTaskbars` | `Always`, `WhenTaskbarIsFull`, `Never` |
| `ShowSmallerTaskbarButtons` | `Always`, `Never`, `WhenTaskbarIsFull` |

**Example:**

```powershell
TaskbarSettings = @{
    Search                             = "Hide"
    TaskView                           = $false
    TaskbarAlignment                   = "Centre"
    AutomaticallyHideTheTaskbar        = $true
    ShowBadgesOnTaskbarApps            = $true
    CombineTaskbarButtonsAndHideLabels = "Always"
}
```

**Consumer function:** `Set-TaskbarSettings`

> [!NOTE]
> This is the taskbar *settings page*. Which apps are **pinned** to the taskbar is a separate
> key, `TaskbarConfiguration`, consumed by `Configure-Taskbar`.

### Visual Effects

**Key:** `VisualEffects` → Hashtable of per-effect booleans; the programmatic equivalent of the
"Custom" profile in System Properties > Performance Options > Visual Effects. Every key mirrors
one dialog checkbox one-to-one: `$true` = effect on (appearance), `$false` = effect off
(performance). Keys left out of the configuration are not touched; when the section is absent or
empty (the shipped default - it is fully commented), Bootstrap changes nothing. A fork opts in
via `Configuration.local.psd1`. Explorer/DWM-backed effects are written to the registry, the
rest through `SystemParametersInfo`; when at least one effect is managed the dialog's radio
button is set to "Custom" (`VisualFXSetting = 3`).

**Valid keys** (the dialog checkboxes in PascalCase): `AnimateControlsAndElementsInsideWindows`,
`AnimateWindowsWhenMinimisingAndMaximising`, `AnimationsInTheTaskbar`, `EnablePeek`,
`FadeOrSlideMenusIntoView`, `FadeOrSlideToolTipsIntoView`, `FadeOutMenuItemsAfterClicking`,
`SaveTaskbarThumbnailPreviews`, `ShowShadowsUnderMousePointer`, `ShowShadowsUnderWindows`,
`ShowThumbnailsInsteadOfIcons`, `ShowTranslucentSelectionRectangle`,
`ShowWindowContentsWhileDragging`, `SlideOpenComboBoxes`, `SmoothEdgesOfScreenFonts`,
`SmoothScrollListBoxes`, `UseDropShadowsForIconLabelsOnTheDesktop`

**Example:**

```powershell
VisualEffects = @{
    SmoothEdgesOfScreenFonts        = $true
    ShowWindowContentsWhileDragging = $true
    AnimationsInTheTaskbar          = $false
    EnablePeek                      = $false
}
```

**Consumer function:** `Set-VisualEffects`

---

## AI Artifacts

**Key:** `AiArtifacts` → Hashtable: where the AI artifacts (skills, mods, rules, prompts, agents) live, which upstream repositories they are vendored from, which are left out, and which AI apps each machine type deploys them into

**Consumer functions:** [`Deploy-AiArtifacts`](../modules/ai.md#deploy-aiartifacts), [`Update-AiArtifacts`](../modules/ai.md#update-aiartifacts), [`List-AiArtifacts`](../modules/ai.md#list-aiartifacts), [`Get-AiArtifactPlan`](../modules/ai.md#get-aiartifactplan), [`Get-AiArtifactRoster`](../modules/ai.md#get-aiartifactroster), all through [`Resolve-AiArtifactsConfig`](../modules/ai.md#resolve-aiartifactsconfig)

**Subkeys:**

- `Root` - The artifacts root (default `{RepoRoot}\AI`). Items live kind first: `<Root>\<Kind>\<source>\<item>`, `Kind` one of `Skills`, `Mods`, `Rules`, `Prompts`, `Agents`. The sources are read in precedence order, the first winning an item name two carry (with a warning): `own`, the `Checkouts` entries, `winux` (the product skills), `example` (the example rules), every `Sources` entry, the `Manifests` entries; any other folder under the root is not read.
- `Checkouts` - Local repositories whose items are linked straight from their working tree, never copied and without `UPSTREAM.md`, keyed by source name. Each entry: `Path` (the repository folder; `{Dev}`, `{User}`, `{RepoRoot}` expand) and one key per kind naming its folders that hold items of that kind (no kind key reads `Skills = @("skills")`). A pull of the repository updates the linked items at once. Ships empty.
- `Manifests` - Manifest files of pinned third-party items, keyed by source name: `@{ Path = "..." }` (or the path as a string). The format (tab-separated `name`, `kind`, `scope`, `source`, `ref`, `path`, `install`) is on [AI Artifacts - Manifest sources](../ai/artifacts.md#manifest-sources). Each `source` + `ref` a row that applies here needs is cloned once into `%LOCALAPPDATA%\WinuX\ai-manifests\<owner>\<repo>\<ref>\` (by `Deploy-AiArtifacts` and `Update-AiArtifacts`) and linked from there, labelled by its lowercased upstream owner (`kind/<owner>/name` in `Exclude` and `Include`); a row scoped to another AI profile is skipped; a `repo:<name>` row is linked into that repository's `.claude\skills\`. Ships empty.
- `Sources` - Upstream repositories vendored by `Update-AiArtifacts`, keyed by the source folder name. Each entry: `Repository` (`owner/name`), `Ref` (branch, tag or commit; default `main`; `UPSTREAM.md` records the exact commit), one key per kind naming the upstream folders that hold its items (`Skills`, `Mods`, `Rules`, `Prompts`, `Agents`; `.` is the repository root; no kind key reads `Skills = @("skills")`), `Exclude` (item names not to vendor) and `SkipPaths` (top-level entries of an item not to copy; default `.git`, `.github`, `tests`, `design`, `docs`). Ships empty.
- `Exclude` - Items not to deploy: `"kind/name"` (every source, e.g. `"skills/tdd"`) or `"kind/source/name"` (one source, e.g. `"rules/example/CoreAiRules"`; the source of a checkout item is the checkout source's name, of a manifest item its lowercased upstream owner, e.g. `"skills/some-owner/tdd"`; wildcards allowed); an entry may be `@{ Item = "skills/tdd"; Machine = "Work" }` for one machine scope. An array - it replaces wholesale on merge. Ships empty.
- `Use` - Per kind, the item a `File` destination takes (the rules linked as `CLAUDE.md`, `AGENTS.md`, ...); without one such a destination links nothing. A value may be per machine type: `@{ Default = "CoreAiRules"; Work = "WorkRules" }`. Ships `@{ Rules = "CoreAiRules" }`, the example rules skeleton.
- `Deploy` - Per machine type, the [`AiHarnesses`](#ai-harnesses) entries this machine deploys into; `Default` covers every machine type without its own key. Ships `@{ Default = @() }`: nothing is deployed.

With an [AI profile](#ai-profiles) active, the profile's `Rules` wins over `Use.Rules`, its `Deploy` over `Deploy`, its `Exclude` entries join `Exclude`, and its `Include` entries limit the kinds they name. Only `{RepoRoot}`, `{User}`, `{AppData}` and `{Dev}` (`BasePaths.<MachineType>.Dev`, else the folder holding the repository) are expanded in this section - it does not go through `PathTemplates`. Deployment is opt-in via `BootstrapConfig.Steps.AiArtifacts`. Design: [AI Artifacts](../ai/artifacts.md).

```powershell
AiArtifacts = @{
    Sources = @{
        mattpocock = @{
            Repository = "OWNER/skills"
            Ref        = "main"
            Skills     = @("skills/engineering", "skills/productivity")
        }
    }
    Checkouts = @{ "my-skills" = @{ Path = "{Dev}\MySkills"; Skills = @("skills") } }
    Manifests = @{ "my-skills" = @{ Path = "{Dev}\MySkills\third-party\manifest.tsv" } }
    Exclude = @("rules/example/CoreAiRules")
    Use     = @{ Rules = "CoreAiRules" }
    Deploy  = @{
        Default = @("claude-code", "codex")
        Work    = @("claude-code")
    }
}
```

---

## AI Profiles

**Key:** `AiProfiles` → Hashtable: the AI profile each machine runs - its rules, the Plan the managed settings pin, its apps, artifacts, MCP servers and marketplaces, whether unattended runs are allowed, and which repositories it owns

**Consumer functions:** [`Resolve-AiProfile`](../modules/ai.md#resolve-aiprofile), and through it [`Deploy-AiArtifacts`](../modules/ai.md#deploy-aiartifacts), [`Deploy-AiMcpServers`](../modules/ai.md#deploy-aimcpservers), [`Deploy-AiMarketplaces`](../modules/ai.md#deploy-aimarketplaces), [`List-AiArtifacts`](../modules/ai.md#list-aiartifacts), [`Test-AiProfile`](../modules/ai.md#test-aiprofile), [`Initialize-AiProfile`](../modules/ai.md#initialize-aiprofile), [`Switch-AiProfile`](../modules/ai.md#switch-aiprofile)

One profile per machine, picked once per command: the `WINUX_AI_PROFILE` environment variable (one naming no profile is warned about and ignored), then the profile [`Switch-AiProfile`](../modules/ai.md#switch-aiprofile) set on this machine (kept outside the configuration, in the administrator-owned folder of the managed settings), then this host's `Hosts` entry, then `Default`. With no profile (the base), or none that resolves, profiles are off and every AI function behaves as before, scoped by machine type: the machine-type forms `AiArtifacts.Use`, `AiArtifacts.Deploy`, `AiArtifacts.Exclude` and the MCP server `Machine` scope keep working with profiles on too.

- `Hosts` - Hostname (`$env:COMPUTERNAME`, case-insensitive) to profile name. Ships empty.
- `Default` - The profile of a host `Hosts` does not name. Ships empty.
- `Profiles` - One entry per profile, keyed by its name:
  - `Rules` - The rules item (`AI/Rules/<source>/<item>`) its CLAUDE.md, AGENTS.md, GEMINI.md and managed settings take; wins over `AiArtifacts.Use.Rules`.
  - `Plan` - `@{ Name = "Max"; OrgUuid = "<uuid>" }`, or an array of them. The deployed managed settings copy sets `forceLoginOrgUUID` to it (one UUID as a string, several as an array), so Claude Code refuses any other login; `Test-AiProfile` checks it. A Plan that is configured but unusable (an `OrgUuid` that is not a UUID) fails closed: the deploy writes no managed settings copy and leaves the deployed one, pin included, as it is, and `Test-AiProfile` reports a mismatch; a copy without the pin would let any Plan sign in.
  - `Deploy` - The `AiHarnesses` entries it deploys into; wins over `AiArtifacts.Deploy`. Left out: `AiArtifacts.Deploy` applies.
  - `Include` - Artifacts it takes: `"kind/name"` or `"kind/source/name"`, wildcards allowed (`"skills/my-skills/*"`). A kind named here deploys only the matching items; a kind not named is unaffected. Empty: everything.
  - `Exclude` - Artifacts it leaves out, in the `AiArtifacts.Exclude` form (wildcards allowed), added to the global excludes.
  - `McpServers` - The `AiMcpServers.Servers` entries it registers. Left out: all of them; `@()`: none. A server `Deploy-AiMcpServers` registered earlier that the list no longer names is removed.
  - `Marketplaces` - The `AiMarketplaces.Marketplaces` entries it registers. Left out: all; `@()`: none.
  - `Unattended` - `$true` when unattended agent runs are allowed on its machines (written to `ai-profile.conf` as `unattended on`).
  - `Owns` - `origin` patterns of the repositories it owns (`"github.com/my-org/*"`).
  - `Autonomous` - `origin` patterns of its repositories agents may work on unattended; a synonym of `Policies.autonomous` (both may be set). Only the active profile's reach `ai-profile.conf`.
  - `Policies` - The repository policy: a level (`autonomous`, `branch`, `draft`, `edit`, `readonly`, `blocked`) to its `origin` patterns. `autonomous` also merges a pull request whose CI checks all passed, `branch` commits, pushes feature branches and opens pull requests, `draft` opens draft pull requests only, `edit` allows file edits outside `.git` but no shell (so no git), `readonly` allows no shell and no file edit, `blocked` no work at all. Where patterns of several levels match, the least trusting wins; a level outside the set is warned about and skipped. See [AI Profiles - Repository Policies](../ai/profiles.md#repository-policies).
  - `DefaultPolicy` - The level of a repository no `Policies` pattern matches, and of a folder without `origin`. Left out: `branch`; a value that is not a level becomes `readonly` with a warning.
  - `MergeWithoutChecks` - `origin` patterns of `autonomous` repositories that may merge a pull request when no CI check is reported. Left out: a merge needs every check passed, and a repository without CI never merges.
  - `EnvVars` - Environment variable names its tools need; `Initialize-AiProfile` checks that each is set (never its value). Values never go in the repository.
- `Shared` - `origin` patterns every profile may work on. Ships empty.
- `DefaultOwner` - The profile owning a repository no pattern matches. Empty: `Default`.

Patterns match the `origin` remote normalised to `host/owner/name`: lowercase, no scheme, no user, no `.git`; `*` is a glob. With a profile active, `Deploy-AiArtifacts` writes them into `ai-profile.conf` next to the managed settings copy, where the `ai-ownership-guard.sh` hook reads them: work in a repository another profile owns is refused at prompt submit and at every tool call. The `ai-repository-policy.sh` hook reads the active profile's levels from the same file and applies the level of the repository a session works in. Design: [AI Profiles](../ai/profiles.md).

```powershell
AiProfiles = @{
    Hosts        = @{ "WORKSTATION-01" = "Work" }
    Default      = "Personal"
    DefaultOwner = "Personal"
    Shared       = @("github.com/MyUser/MyFork")
    Profiles     = @{
        Personal = @{
            Rules      = "MyRules"
            Plan       = @{ Name = "Max"; OrgUuid = "00000000-0000-0000-0000-000000000000" }
            Unattended = $true
            Policies   = @{
                autonomous = @("github.com/MyUser/MyProject")
                branch     = @("github.com/MyUser/MyFork")
            }
            EnvVars    = @("MY_API_KEY")
        }
        Work     = @{
            Rules         = "MyWorkRules"
            Plan          = @{ Name = "Team"; OrgUuid = "11111111-1111-1111-1111-111111111111" }
            Exclude       = @("skills/my-personal-skill")
            McpServers    = @()
            Owns          = @("github.com/my-org/*")
            DefaultPolicy = "draft"
        }
    }
}
```

---

## AI Harnesses

**Key:** `AiHarnesses` → Hashtable: the AI apps `Deploy-AiArtifacts` can deploy into, and where each one reads each kind

**Consumer functions:** [`Deploy-AiArtifacts`](../modules/ai.md#deploy-aiartifacts), [`List-AiArtifacts`](../modules/ai.md#list-aiartifacts), [`Get-AiArtifactPlan`](../modules/ai.md#get-aiartifactplan), through [`Resolve-AiArtifactsConfig`](../modules/ai.md#resolve-aiartifactsconfig)

The base ships an inactive catalogue - `claude-code`, `codex`, `gemini-cli`, `copilot` - each checked against the app's documentation; `AiArtifacts.Deploy` turns entries on. Per entry:

- `WSL` - `$true`: every destination with a WSL twin is deployed inside the default WSL distribution too (`DefaultWSLDistribution`, as `DefaultWSLUsername`), one `wsl` call per destination.
- `Destinations` - One hashtable per destination: `Kind` (`Skills`, `Mods`, `Rules`, `Prompts`, `Agents`), `Placement` (`Each`: `Path` is a folder, one link per item; `Copy`: the same, copied; `File`: `Path` is one file, linked to the item `AiArtifacts.Use` names), `Files` (the first one the item has: `.` is the item folder, a file name is that file, linked as `<item>` plus its extension), `Hooks` (optional: `claude-plugin-dirs` lists the links in `env.CLAUDE_CODE_PLUGIN_DIRS` of the Claude Code `settings.json` and validates them; `managed-settings` deploys the destination as an administrator-owned rendered copy instead of a link - `{ManagedDir}` replaced, the AI profile's Plan pinned, the ownership guard wired in, the rules item's `hooks\` folder, `ai-ownership-guard.sh` and `ai-profile.conf` next to it - and writes the WSL twin as root), `Path` (the Windows destination), `WSLPath` (optional: the WSL twin, when it is not a `{User}` path mapped onto `/home/<DefaultWSLUsername>`) and `Machine` (optional machine scope, `"PC/Work"`).

A destination two harnesses name is filled once. A fork adds an app with an entry of its own; a same-named entry deep-merges, but `Destinations`, an array, replaces the base list wholesale. The full catalogue with its sources is on [AI Artifacts - The base catalogue](../ai/artifacts.md#the-base-catalogue).

```powershell
AiHarnesses = @{
    "my-app" = @{
        WSL          = $false
        Destinations = @(
            @{ Kind = "Skills"; Placement = "Copy"; Files = @("."); Path = "{User}\.my-app\skills" }
            @{ Kind = "Rules"; Placement = "File"; Files = @("RULES.md"); Path = "{User}\.my-app\RULES.md" }
        )
    }
}
```

---

## AI Marketplaces

**Key:** `AiMarketplaces` → Hashtable: the Claude Code plugin marketplaces every machine registers, the plugins installed from them, the variables those plugins need Claude Code to read from its settings, and the options seeded for those plugins

**Consumer functions:** [`Deploy-AiMarketplaces`](../modules/ai.md#deploy-aimarketplaces), [`Resolve-AiPluginConfigs`](../modules/ai.md#resolve-aipluginconfigs)

A plugin marketplace is a repository carrying `.claude-plugin\marketplace.json`; Claude Code installs its plugins as `<plugin>@<marketplace>` and keeps them updated.

- `Marketplaces` - The marketplaces to register, keyed by the name Claude Code knows them by (the `name` in the marketplace manifest). Each entry: `Repository` (`owner/name` on GitHub), `Plugins` (the plugin names to install from it; optional) and `Env` (optional; a hashtable of environment variables the plugins need Claude Code to read from the `env` block of its settings file, written as strings under `env.<name>`, every other variable kept; a name must be a valid variable name; marketplaces are written in name order, so a variable two of them name ends with the value of the last). `Env` is for a switch a plugin cannot set for itself: Claude Code 2.1.286 loads hooks modules only with `CLAUDE_CODE_ENABLE_FUNCTION_HOOKS = "1"`, and 2.1.287 and later ignore it. Ships empty.
- `PluginConfigs` - Options written beneath the plugin's `pluginConfigs` entry of the settings file, keyed by plugin name. A plugin a configured marketplace lists is written as Claude Code keys an installed plugin, `pluginConfigs.<plugin>@<marketplace>`; any other name as given. The shape beneath the plugin is the plugin's own (a plugin that reads `options`: `options = @{ ... }`); each child key replaces the same key in the file and leaves the other children alone. Values keep their type (`$true` stays a JSON boolean; the string `"true"` stays a string, which a plugin with a boolean option drops as invalid). Ships empty.
- `MachinePluginConfigs` - The differences from `PluginConfigs` per machine type: a hashtable of rows keyed by machine scope (`"PC"`, `"Laptop/Work"`, `"All"`; validated by `Test-MachineTypeScope` against `ValidMachineTypes`), each row shaped like `PluginConfigs` and holding only what differs. On a machine type a row covers it is deep-merged over a copy of `PluginConfigs` (nested hashtables key by key, everything else replaced), the `All` row first, then the other matching rows in alphabetical key order; a value set to `$null` removes that option on those machine types, and a row may name a plugin `PluginConfigs` does not carry. An unknown machine type, a row that is not a hashtable and a table that is not one are reported and ignored. Resolved by `Resolve-AiPluginConfigs`. Ships empty, so every machine type seeds `PluginConfigs` as it is.

**Side effect:** `Deploy-AiMarketplaces` writes `extraKnownMarketplaces.<name>`, `env.<variable>` and `pluginConfigs.<plugin>@<name>.<key>` of the user's `~\.claude\settings.json` (and of `/home/<DefaultWSLUsername>/.claude/settings.json` in WSL), every other setting kept, and runs `claude plugin marketplace add <owner/name>` for marketplaces the CLI does not list yet and `claude plugin install <plugin>@<name>` for plugins it does not list yet.

Deployment is opt-in via `BootstrapConfig.Steps.AiMarketplaces`. A plugin loaded from a folder (an `AiArtifacts` mod) and installed from a marketplace would run twice: give each plugin one path; `Deploy-AiMarketplaces` warns about a `CLAUDE_CODE_PLUGIN_DIRS` folder that duplicates a marketplace plugin. Design: [AI Mods - Marketplaces](../ai/mods.md#marketplaces).

```powershell
AiMarketplaces = @{
    Marketplaces  = @{
        "my-marketplace" = @{
            Repository = "MyOrg/MyMarketplace"
            Plugins    = @("my-plugin")
            Env        = @{ CLAUDE_CODE_ENABLE_FUNCTION_HOOKS = "1" }
        }
    }
    PluginConfigs = @{
        "my-plugin" = @{ options = @{ theme = "dark"; pulse = $true } }
    }
    # Optional: the PC draws a light theme and drops the pulse option; every other machine type keeps the above.
    MachinePluginConfigs = @{
        "PC" = @{ "my-plugin" = @{ options = @{ theme = "light"; pulse = $null } } }
    }
}
```

---

## AI MCP Servers

**Key:** `AiMcpServers` → Hashtable: the MCP servers every machine adds to Claude Code and Codex, and which of the two apps each machine type gets them

**Consumer functions:** [`Deploy-AiMcpServers`](../modules/ai.md#deploy-aimcpservers)

An MCP server is not an artifact a link can carry: Claude Code keeps its servers in the user's `~\.claude.json`, Codex in `~\.codex\config.toml`, so they are written there.

- `Deploy` - The apps to add the servers to, per machine type with a `Default` fallback (`@{ Default = @("claude-code", "codex"); Work = @("claude-code") }`), or one array for every machine type. The values are `claude-code` and `codex`; any other is warned about and skipped. Ships empty, so nothing is added until a fork names an app.
- `Servers` - One entry per server, keyed by its name (letters, digits, `-` and `_`; the name each app lists it under). An entry is either an HTTP server - `Url` (an `http(s)` address), optional `Transport` (`http`, the default, or `sse`, which Codex cannot read, so an `sse` server reaches Claude Code only), optional `Headers` (a hashtable of header names and values) and optional `BearerTokenEnvVar` (the name of the environment variable holding a token: Claude Code gets an `Authorization: Bearer ${VAR}` header it expands when it starts, Codex `bearer_token_env_var`; not together with an `Authorization` header) - or a stdio server: `Command`, optional `Args` (an array) and optional `Env` (a hashtable of variables, as strings). Optional `Machine` scopes an entry to some machine types (`"PC/Work"`, validated by `Test-MachineTypeScope`). An entry with both `Url` and `Command`, neither, or a key the other kind takes is reported and skipped. Ships empty.

**Side effect:** `Deploy-AiMcpServers` runs `claude mcp add --scope user` for every server the `mcpServers` block of `~\.claude.json` does not carry yet, and `claude mcp remove --scope user` followed by `claude mcp add` for one it carries with another definition (on Windows and against the Claude Code CLI inside WSL), and writes each server's `[mcp_servers.<name>]` table into `~\.codex\config.toml` (`$env:CODEX_HOME\config.toml` when set; `/home/<DefaultWSLUsername>/.codex/config.toml` in WSL), every other line of the file kept. With an [AI profile](#ai-profiles) active, only the servers its `McpServers` list names are registered. Every server it registered (or found carried exactly as configured) is recorded per app in `%LOCALAPPDATA%\WinuX\ai-mcp-servers.state`, and a recorded server the profile no longer lists is removed (`claude mcp remove --scope user`, or its Codex table taken out); a server the user added by hand, or one carried with another definition, is never removed.

Deployment is opt-in via `BootstrapConfig.Steps.AiMcpServers`. Never put a secret in the configuration: a token belongs in the environment variable `BearerTokenEnvVar` names. A server that signs in with OAuth needs the sign-in once per machine and app (`/mcp` in Claude Code, `codex mcp login <name>`). Design: [AI MCP Servers](../ai/mcp-servers.md).

```powershell
AiMcpServers = @{
    Deploy  = @{ Default = @("claude-code", "codex") }
    Servers = @{
        "my-remote" = @{ Url = "https://mcp.example.com/mcp" }
        "my-keyed"  = @{
            Url               = "https://api.example.com/mcp"
            Headers           = @{ "X-Project" = "MyProject" }
            BearerTokenEnvVar = "MY_API_KEY"
        }
        "my-local"  = @{
            Command = "npx"
            Args    = @("-y", "my-mcp-server")
            Env     = @{ LOG_LEVEL = "info" }
            Machine = "PC/Work"
        }
    }
}
```

---

## Backups

Retention limits for the unified backup sink at `<Repo>\Backups\Windows` (gitignored), where every WinuX writer keeps a timestamped copy of whatever it replaces - files displaced by symlinks, rewritten configuration files, overwritten system files. See [Backups](../reference/backups.md) for the full policy.

**Keys:**

- `Backups.Retention.MaxAgeDays` - Delete backups older than this many days. Ships `0` (never) - replaced originals are precious, unlike logs.
- `Backups.Retention.MaxBackupsPerKey` - Keep at most this many timestamped backups per key, newest retained. Ships `10`; also enforced opportunistically after every backup.
- `Backups.Retention.MaxTotalSizeMB` - Cap the whole sink's combined size, oldest removed first. Ships `500`.

A limit set to `0` is disabled. Whatever the limits, **the newest backup of every key is never deleted**. Enforced by `Clear-OldBackups`, which the idle-time maintenance sweep (`Invoke-LogMaintenance`) runs automatically.

---

## Administrator Elevation

### Auto Elevate

Whether functions that need Administrator privileges relaunch in the Administrator PowerShell without asking first. In a non-elevated shell, `Test-AdminPrivileges` normally asks "Do you want to open the Administrator PowerShell and rerun the command?" and, on Yes, reruns the typed command elevated from the same directory. With `AutoElevate = $true` the question is skipped and the relaunch happens straight away.

**Key:** `AutoElevate` → `$true` or `$false` (`$false` out of the box)

**Consumer function:** `Test-AdminPrivileges`

The Windows UAC consent dialog still appears either way: it is raised by Windows for the elevated relaunch and cannot be suppressed from PowerShell. An explicit `-AutoElevate` or `-AutoElevate:$false` passed to `Test-AdminPrivileges` wins over the key. `Test-AdminPrivileges -CheckOnly` never reads it. Set it in `Configuration.local.psd1`:

```powershell
AutoElevate = $true
```

### Menu Page Size

How many options a menu shows at a time. A longer list ends with ` ... N more` and scrolls with the arrow keys; a hidden option can still be typed by number or name.

**Key:** `MenuPageSize` → a number (`15` out of the box); `0` shows every option

**Consumer function:** `Resolve-Selection`, and through it every menu

With `0` the whole list is printed. One taller than the window scrolls inside the window while the arrow keys are used. A value that is not a number, or is negative, counts as `15`. Where a menu cannot be driven with keys (redirected input or output, `-NonInteractive`) the whole list is always shown. Set it in `Configuration.local.psd1`:

```powershell
MenuPageSize = 0
```

---

### Menu Open Levels

How many levels of a nested menu are open at the start. A closed group shows how many options it holds (`+ [4] Server (28)`); Right opens it, Left closes it, and Tab opens or closes all of them.

**Key:** `MenuOpenLevels` → a number (`1` out of the box: the top groups only); `2` also shows what is inside them, and so on; `0` shows every level

**Consumer function:** `Resolve-Selection`, for the nested menus of `Open-Browser` and `Update-Repositories`, and for every menu whose entries are put inside [groups](#menu-groups)

An option inside a closed group can still be typed by number or name. `MenuPageSize` limits how many of the shown options are visible at a time. A value that is not a number, or is negative, counts as `1`. Where a menu cannot be driven with keys every level is always shown. Set it in `Configuration.local.psd1`:

```powershell
MenuOpenLevels = 2
```

---

## Deprecated Keys

Keys and step names that still work but are removed in the next MAJOR release ([VERSIONING.md](https://github.com/IvanPavlak/WinuX/blob/master/Windows/VERSIONING.md), Deprecation policy). `Test-ConfigurationSchema` reports every one still in use - at every profile load and at the start of every `Bootstrap` - as one warning naming the key, the release that deprecated it, the removal and the replacement. A deprecation is never an error, not even under `-Strict`. A key the base still ships is reported only when it differs from the shipped default, so a vanilla configuration stays silent.

No key or step name is deprecated at present, so `Test-ConfigurationSchema` reports nothing here. A deprecation added by a later release is listed in this section with the release that deprecated it, the release that removes it and its replacement.

The keys removed by a MAJOR release, with their migration, are listed under its `### Removed` section in the changelog.

---

## More Sections (quick reference)

Sections not detailed above, with their real shapes and consumers:

| Key | Shape | Purpose | Consumer |
| --- | --- | --- | --- |
| `MachineOverrides` | `@{ <Type> = @{ ... } }` | Machine-specific values merged over the expanded paths after placeholder expansion - only for what cannot be templated (ships empty) | `Expand-ConfigPaths` |
| `NerdFonts` + `DefaultNerdFont` | [ordered section](#ordered-sections): `@( @{ <FontName> = @{ FolderName; SearchPattern } } ... )` | Repo-bundled fonts installable by name; `DefaultNerdFont` selects the one Bootstrap installs (ships empty - `Configure-NerdFont` no-ops until set in `Configuration.local.psd1`) | `Configure-NerdFont` |
| `SpecialFolders` | array of `@{ Path; Name; Value; Description }` registry entries | Special-folder redirections, e.g. Downloads/Screenshots → Desktop (ships empty - `Set-SpecialFolders` no-ops until set in `Configuration.local.psd1`) | `Set-SpecialFolders` |
| `ExplorerOptions` | array of registry entries (ships empty - Win11Debloat covers the defaults) | File Explorer tweaks applied via the registry | `Set-ExplorerOptions` |
| `AutoEnvironmentVariables` | name → path (placeholders allowed) | User environment variables written by `Set-EnvironmentVariables -Auto` (ships empty - no-ops until set in `Configuration.local.psd1`) | `Set-EnvironmentVariables` |
| `AutoPathAdditions` | array of directories | Directories persisted onto the User `PATH`, e.g. `{Dev}\Tools\bin` (ships empty - no-ops until set in `Configuration.local.psd1`) | `Set-EnvironmentVariables` |
| `Logging` | `@{ DefaultLevel; Colors; FileLogging; Maintenance }` | Console verbosity at session start (`Quiet`/`Normal`/`Verbose`), per-level console colors (plus `Info`, Blue, a color that belongs to no level, for `-Style Info` and `Write-LogSegments`), file-logging settings, and automatic idle-time log maintenance | Logging module (`Write-Log*`, `Set-LogLevel`, `Invoke-LogMaintenance`) |
| `BrowserGroupMatching` | `@{ BrowserProcessNames; KeywordExtraction; Matching; ExactTitle; NegativeMatching; TabAware }` | Maps browser labels to process names and tunes URL-keyword extraction for detecting already-open browser groups; `ExactTitle` holds the exact-title rules for provider homepages and `NegativeMatching` the shared-provider services excluded when checking a bare provider homepage; `TabAware` tunes the tab-aware check (see [Tab-Aware Browser Groups](#tab-aware-browser-groups)) | `Test-BrowserGroupAlreadyOpen`, `Resolve-SwaggerBrowserGroup`, `Repair-BrowserGroupTab`, `Set-WorkspaceWindowLayout` (for `Sync-BrowserLayoutTab`), `Find-BrowserTabForUrl` |
| `LaptopChassisTypes` | array of WMI chassis type codes | The chassis types that count as a laptop (ships `@(8, 9, 10, 11, 14, 30, 31, 32)`), which decides the power plan `Test-PowerPlan` expects | `Test-PowerPlan` |
| `RunProject` | `@{ Steps = @{ Docker = <bool or per-machine-type hashtable> } }` | Optional `Run-Project` steps, resolved like `KillAll.Steps`; `Docker` (on by default) starts the Docker stacks a project mapping declares through `DatabaseProviders` or `UsesDocker` | `Run-Project` (via `Resolve-RunProjectSteps`) |
| `DockerCleanupActions` | array of `@{ Name; Description; Command; PreviewCommand; ConfirmationMessage }` (`Description`, `PreviewCommand` and `ConfirmationMessage` optional) | The `Docker-Cleanup` menu entries, run in this order (the menu adds an `All` option). `PreviewCommand` lists what the action would stop or remove and an empty list skips it; an entry with a `ConfirmationMessage` runs only after an explicit "Yes". Ships five actions that together wipe containers, images, volumes, unused networks and the build cache. The array replaces wholesale on merge | `Docker-Cleanup` |
| `DockerCleanupStartMode` | `"Ask"`, `"Always"` or `"Never"` | What `Docker-Cleanup` does when the Docker daemon is not running: ask whether to start it (Enter means Yes; the shipped default, also used for an empty or unknown value), start it without asking, or warn and return. Docker is started through `DockerWizard`, so `DockerTimeouts.StartSeconds` applies | `Docker-Cleanup` |
| `DotnetProjectsSearchPath` | path string (placeholders allowed) | Where `Determine-DotnetDependencies` searches for .NET projects (ships `"{Dev}"`). The function currently looks the key up under the expanded `PathTemplates` instead of the top level, so the shipped value is not picked up and the search falls back to `{User}\Development`; until that is fixed, set `PathTemplates.DotnetProjectsSearchPath` in your override | `Determine-DotnetDependencies` |
| `DotnetEFVersion` | version string | The `dotnet-ef` version Bootstrap installs: empty (the shipped value) installs the latest, `"8.*"` or `"8.0.11"` pins one | `Install-DotnetEf` |
| `CondaUpdateBase` | boolean | Whether `Create-CondaEnvironments` first updates conda in the base environment to the newest version (`Update-CondaBase`), on a run over every environment only (never with `-Name`). Ships `$false`: the update reaches the defaults channel, whose Terms of Service have to be accepted once (`Create-CondaEnvironments` asks) | `Create-CondaEnvironments` |
| `SimpleLayoutWorkspaces` | array of workspace names | Workspaces handled as simple layouts: `Fullscreen` places every window in its monitor's fullscreen zone, `Empty` places none; neither tracks positioned windows (ships `@("Fullscreen", "Empty")`) | `Set-WorkspaceWindowLayout` (reads), `Add-WindowLayout -Simple` (writes) |
| `FunctionDiscrepancyExclusions` | array of function names | Names `List-Functions -ListDiscrepancies` never reports (ships `Install-Bootstrap`, `fastfetch`, `Get-PoshStackCount`) | `List-Functions` |
| `ListFunctionsColors`, `ShowFunctionDetailsColors` | `@{ Border; DiscrepancyError; DiscrepancySuccess }`, `@{ FunctionName; Description; Parameters }` | Console colors of the two function browsers; see [Console Colors](#console-colors) | `List-Functions`, `Show-FunctionDetails` |
| `DefaultTranslateLanguages` | `@{ OutputLanguage }` | The language `Invoke-GoogleTranslate` (`translate`) translates into when `-OutputLanguage` is not given (ships `"English"`) | `Invoke-GoogleTranslate` |

---

## Wake-on-LAN Configuration

Allows waking machines over LAN via `Send-WakeOnLan`, and checking reachability via `Test-MachineOnline`.

**Keys:**

- `WakeOnLanConfig` → Ordered list of `@{ <MachineName> = @{ MacAddress; SubNetSpecificBroadcastAddress; Port; Address } }`. An [ordered section](#ordered-sections): the menu offers the machines in the order written here (quote a name with spaces, e.g. `"Backup Server"`). `Send-WakeOnLan` appends its own `All` and `None` options - they are not machines and are never configured.
- `DefaultWakeOnLanMachine` - Default target machine

The optional `Address` (IP or hostname) makes Wake-on-LAN reliable: `Send-WakeOnLan` pings it to skip machines that are already on, and polls it after sending to confirm the machine actually woke up. Omit it (or set `""`) for fire-and-forget behaviour with no ping checks.

The base ships both keys empty; `Send-WakeOnLan` and `Test-MachineOnline` warn and no-op until you set them in `Configuration.local.psd1` (no placeholder packet is ever sent).

**Consumer functions:** `Send-WakeOnLan`, `Test-MachineOnline`

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
WakeOnLanConfig = @(
    @{ Server = @{
            MacAddress                     = "AA-BB-CC-DD-EE-FF"
            SubNetSpecificBroadcastAddress = "192.168.1.255"
            Address                        = "192.168.1.10"  # IP or hostname; "" to disable ping checks
            Port                           = 9
        }
    }
)
```

---

## Repository Groups

Maps Git repository URLs to local paths for `Update-Repositories`, grouped by category.

**Key:** `RepositoryGroups` → Ordered list of repository groups

**Group format:**

```powershell
RepositoryGroups = @(
    @{ Private = @(
            @{
                Name      = "MyRepo"                            # Repository name (selection + by-name updates)
                UrlPath   = "Universal.GitHub.Private.MyRepo"   # Dot-notation path to URL in config
                LocalPath = "Projects.Self.Root"                # Dot-notation path to local directory
                # ArchiveFolder = "Projects\Tools"            # Optional: where -Archive puts it under RepositoryUpdate.ArchiveRoot, any depth
                # Shallow = $true                             # Optional: clone it --depth 1 (a large history)
                # Hooks = ".githooks"                         # Optional: the folder it tracks its git hooks in; turns them on in every clone
            }
        )
    }
)
```

**Group names are freely configurable and never known to code.** Add, rename or remove groups as you like: `Update-Repositories -Group <name>[, <name>]` takes whatever keys you define (matched case-insensitively), `-All` and the interactive menu follow the whole list, and an unknown name is reported with the configured ones rather than guessed at. Repositories are walked in the order the configuration lists them - inside a group and across several requested groups - and a repository listed in more than one selected group is updated only once.

**`Hooks` turns a repository's tracked git hooks on.** Git does not share hooks through a clone: a repository can track them in a folder (by convention `.githooks`), but they run only after `git config core.hooksPath <folder>` in each clone. An entry with `Hooks = "<folder>"` (relative to the repository root, either slash) has that done by `Update-Repositories` and `Initialize-Repository` after every clone and update, written only when the value differs and only into the clone's local configuration. Removing the key unsets the value on the next update, but only where this mechanism wrote it and it is still that value (the writes are recorded in `%LOCALAPPDATA%\WinuX\repository-hooks.state`); a value set by hand is left alone and reported. A folder that is missing from the working tree is reported and never created, and a folder that is absolute or leaves the repository is refused. A repository without the key is never touched: a hook is code that runs on this machine at every commit, so it is opt-in per repository. `Get-RepositoryHooks` lists every marked repository with the value found in its clone.

**Consumer functions:** `Resolve-RepositoryTargets` (expands a selection), `Update-Repositories`, `Initialize-Repository`, `Get-RepositoryHooks` (`Hooks`), `Resolve-ProjectPath -ForRepository` (resolves one entry)

---

## Repository Update

**How** the repositories in [`RepositoryGroups`](#repository-groups) are updated. `RepositoryGroups` says which repositories exist; this section changes no list. Everything ships **off**. Whether the machine refreshes them on its own is a startup task - see [Automatic Update](#automatic-update) below.

**Key:** `RepositoryUpdate` → Hashtable

```powershell
RepositoryUpdate = @{
    IncludeDefaultBranch = $false   # also fast-forward the default branch
    DefaultBranch        = ""       # "" => origin/HEAD => skipped
    ArchiveRoot          = ""       # where -Archive lands: "" => the Desktop
}
```

| Key | Type | Default | What it controls |
| --- | ---- | ------- | ---------------- |
| `IncludeDefaultBranch` | bool | `$false` | After the checked-out branch is pulled, also fast-forward the repository's default branch with `git fetch origin <default>:<default>`. Git refuses anything but a fast-forward and the working tree and stash are never touched. A default branch that was never checked out locally is skipped, never created. `Update-Repositories -IncludeDefaultBranch` or `-IncludeDefaultBranch:$false` overrides it for one call. The Bootstrap repository step follows it too. |
| `DefaultBranch` | string | `""` | The default branch's name. Empty uses what the remote reports (`refs/remotes/origin/HEAD`); when the remote reports nothing the step is skipped with a warning. Leave it empty when your repositories do not share one default branch. Replaces `BootstrapConfig.DefaultBranch`, which was removed in 0.1.86 (it was never read). |
| `ArchiveRoot` | string | `""` | Where `Update-Repositories -Archive` lands: an absolute path, or a path relative to the Desktop (`"repos"`). Empty is the Desktop. No placeholders. `-InCurrentDirectory` replaces it for one call. An entry's `ArchiveFolder` in [`RepositoryGroups`](#repository-groups) nests below it, a relative path of any depth with either slash; without one the copy lands in the root itself. |

**Consumer functions:** `Update-Repositories` (`IncludeDefaultBranch`, `ArchiveRoot`), `Resolve-RepositoryDefaultBranch` (`DefaultBranch`)

### Automatic Update

The automatic update is a [`Startup.Tasks`](#startup-tasks) entry, by convention named `RepositoryUpdate`. Nothing in this section turns it on.

```powershell
Startup = @{
    Tasks = @(
        @{ Name = "RepositoryUpdate"; Command = "Update-Repositories -All -NoClone -Quiet"; Trigger = "TerminalOpen"; Frequency = "OncePerDay" }
    )
}
```

`Frequency = "Interval"` with `IntervalHours` runs it at most once per that many hours instead. Task names must be unique whatever their scope, so to update different groups on different machine types, write one task per scope, each with its own `Name`: for example `RepositoryUpdate-Private` with `Machine = "PC"` and the command `Update-Repositories -Group Private -NoClone -Quiet`. Each task is tracked by its own stamp, `Logs\.startup-task-<Name>.stamp`, written only after a run that succeeded. `Invoke-StartupTask <Name> -Force` runs it here and now, whatever its frequency says (it still runs only where its `Machine` scope covers).

---

## Startup Tasks

Commands this machine runs on its own: at sign-in, at unlock, after waking from sleep, or when a terminal opens. `Tasks` ships **empty**, so nothing runs until `Configuration.local.psd1` lists a task. Nothing runs before sign-in: a task needs your desktop and your saved credentials.

**Key:** `Startup` → Hashtable

```powershell
Startup = @{
    Tasks         = @()             # the startup tasks, run in the order written
    Conditions    = @{              # named tests a task can require
        Network = @{
            Test     = '[bool](Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object { $_.IPv4Connectivity -eq "Internet" -or $_.IPv6Connectivity -eq "Internet" })'
            Timeout  = 60
            Interval = 2
        }
    }
    FailureReport = "Tab"           # "Tab" or "None"
}
```

Hashtables deep-merge, so a `Conditions` entry of yours is added beside `Network`; the `Tasks` array replaces wholesale, so your local file holds the complete list.

### Tasks

**Key:** `Startup.Tasks` → Array of hashtables, run in the order they are written. Each entry is exactly a set of parameters for `Invoke-StartupTask`. An entry that breaks a rule (an unknown key, a missing or repeated `Name`, an unknown value, a number out of range, a `Requires` name with no condition) is reported at every run and never started.

| Key | Type | Default | What it controls |
| --- | ---- | ------- | ---------------- |
| `Name` | string | required | Unique. Letters, digits, `-` and `_`, starting with a letter or digit. Names the task's state files in the Logs directory (`.startup-task-<Name>.stamp`, `.lock`, `.result`) and, for `Elevation = "Silent"`, its scheduled task. |
| `Command` | string | none | The command line to run, as typed at a prompt (aliases and functions work). Without one the task just opens a terminal. A command has failed only when it throws: an error it merely writes, or a non-zero exit code, does not count. |
| `Trigger` | string or array | required | One or several of `"SignIn"` (this user signs in), `"Unlock"` (this user unlocks the workstation), `"Wake"` (the machine resumes from sleep; listens for the System log's Power-Troubleshooter event 1), `"TerminalOpen"` (the first prompt of a new shell is drawn). `"Boot"` is rejected. The first three are fired by the scheduled tasks `Set-StartupTasks` registers; `TerminalOpen` by the profile stage `StartupTasks`. |
| `Machine` | string | absent (every machine) | Machine scope such as `"PC/Laptop"`, matched by `Test-MachineTypeScope` like everywhere else; an unknown token is reported and never matches. |
| `Hostname` | string or array | absent (every machine) | One or several computer names (`$env:COMPUTERNAME`). With `Machine`, both must match. |
| `Requires` | array of strings | `@()` | Names of [`Conditions`](#conditions) entries the task waits for. One that is not met in time makes the task `Skipped`. |
| `Window` | string | `"Tab"` | Where a SignIn, Unlock or Wake run happens: `"Tab"` (a tab of the Windows Terminal window `WinuXStartup`, profile and greeting included) or `"Hidden"` (a shell with no window that cannot ask a question). A TerminalOpen run is always inline, in the shell that just opened. |
| `KeepOpen` | string | `"OnFailure"`; `"Always"` without a `Command` | Whether the task's tab stays when the task is over: `"OnFailure"` closes it unless the task failed, was skipped or was handed off to an Administrator tab; `"Always"`; `"Never"`. |
| `Parallel` | bool | `$false` | `$true` starts the task and goes on to the next without waiting; it is collected when the others are done. |
| `Frequency` | string | `"EveryTime"` | `"EveryTime"`, `"OncePerBoot"` (with Windows Fast Startup only a restart counts), `"OncePerDay"` or `"Interval"`. Measured from the stamp file, which is written only after a run that succeeded, so a failed or skipped task is due again at the next trigger. A TerminalOpen task with `"OncePerDay"` also runs in a shell left open overnight, at its first prompt after the day starts. |
| `DayStartHour` | int | `6` | `OncePerDay` only. The hour (0-23) a new day starts; before it the day is still yesterday's, so work past midnight never counts as a new day. |
| `IntervalHours` | number | `24` | `Interval` only. Minimum hours between two successful runs; `0` or less is always due. |
| `Elevation` | string | absent (unelevated) | Absent (or `"None"`): the task runs unelevated, and a command that asks for Administrator fails at once with a message naming this key. `"Relaunch"`: such a command reruns itself in an Administrator tab (Windows asks for consent). `"Prompt"`: the task starts elevated, one Windows consent dialog. `"Silent"`: no dialog - `Set-StartupTasks` copies the command, its options and the conditions it requires into an elevated scheduled task of its own, frozen until `Set-StartupTasks` runs again. **`Silent` is a standing way to run that command as Administrator; use it deliberately.** `"Prompt"` and `"Silent"` are refused on a task that has the `TerminalOpen` trigger. |
| `Timeout` | number | `600` | Seconds the runner waits for the task before it moves on; `0` waits without limit. The task itself is never stopped. |
| `Enabled` | bool | `$true` | `$false` parks the task. |

Every task takes a lock for the length of its run, so the same task never runs twice at once, whichever trigger or shell asks.

### Conditions

**Key:** `Startup.Conditions` → Hashtable of `<Name> = @{ Test; Timeout; Interval }`. A task names the ones it needs in `Requires`.

| Key | Type | Default | What it controls |
| --- | ---- | ------- | ---------------- |
| `Test` | string | required | A command line. The condition is met when its output is truthy, like the condition of an `if`. A test that throws, prints nothing or does not parse has not met it. For a program whose exit code is the answer, end the test with `$LASTEXITCODE -eq 0`. |
| `Timeout` | number | `60` | Seconds to keep testing. `0` tests once. A TerminalOpen run tests once and never waits, whatever this says. |
| `Interval` | number | `2` | Seconds between two tests. |

`Network` ships as the example: met when a network connection profile reports Internet connectivity.

### FailureReport

**Key:** `Startup.FailureReport` → `"Tab"` (default) or `"None"`. With `"Tab"`, after a SignIn, Unlock or Wake run in which a task failed, was skipped for a condition or timed out, one terminal tab lists them. With `"None"` they are only in the runner's session log. A TerminalOpen run prints its problems in the shell it runs in.

**Consumer functions:** `Invoke-StartupTasks` and `Invoke-StartupTask` (run the tasks), `Get-StartupTaskDefinitions` (reads and validates `Tasks`), `Test-StartupCondition` (`Conditions`), `Set-StartupTasks` (the scheduled tasks behind SignIn, Unlock and Wake - run it, or Bootstrap, when the first task of one of those triggers is added, and after every change to a `Silent` task), `Register-StartupTaskPromptCheck` (TerminalOpen tasks that run once per day), `Test-ConfigurationSchema` (the shape of the section only)

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
Startup = @{
    Conditions = @{
        MyVpn = @{ Test = 'myvpn status *> $null; $LASTEXITCODE -eq 0'; Timeout = 120 }
    }
    Tasks      = @(
        @{ Name = "RepositoryUpdate"; Command = "Update-Repositories -All -NoClone -Quiet"
           Trigger = @("SignIn", "TerminalOpen"); Frequency = "OncePerDay"
           Requires = @("Network"); Window = "Hidden"; Parallel = $true }
        @{ Name = "MyWorkspace"; Command = "Open-Workspace MyWorkspace"; Trigger = "SignIn"
           Hostname = "LAPTOP-PERSONAL"; Requires = @("MyVpn") }
    )
}
```

See [Invoke-StartupTasks](guides/workflow/Invoke-StartupTasks.md) for the walkthrough, from a first task to checking that it ran, and [Set-StartupTasks](guides/bootstrap/Set-StartupTasks.md) for the scheduled tasks.

---

## Login Items

Apps that start when this user signs in - the Windows twin of Foundation's `login-items.conf`. The base ships `LoginItems = @()`, so nothing is added until `Configuration.local.psd1` lists an app. The array replaces wholesale.

| Key | Type | Default | What it does |
| --- | ---- | ------- | ------------ |
| `Path` | string | required | The executable. Takes `{User}`, `{Dev}`, `{MachineType}` and `%VARIABLES%`. |
| `Arguments` | string | none | Appended after the quoted path. Windows has no generic hidden start, so a quiet start is the app's own switch (`--tray`, `--minimized`, `-silent`). |
| `Name` | string | file name of `Path` without extension | The Run value's name, and what "already starts at sign-in" is checked by. |
| `Machine` | string | every machine | A machine scope (`"PC/Laptop"`), checked by `Test-MachineTypeScope`. |

Each missing app becomes a value of `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`. Items are only added, never removed or changed: an app that already starts at sign-in under the same name (any Run key or Startup folder) is left alone, an app that is not installed is skipped with a warning, and an entry with an unknown key or no `Path`, or a `Name` another entry also has, is reported and skipped.

**Consumer functions:** `Set-LoginItems` (bootstrap step `LoginItems`)

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
LoginItems = @(
    @{ Path = "C:\Program Files\MyApp\MyApp.exe"; Arguments = "--minimized" }
    @{ Path = "{User}\AppData\Local\MyTool\MyTool.exe"; Name = "MyTool"; Machine = "PC/Laptop" }
)
```

See [Set-LoginItems](guides/bootstrap/Set-LoginItems.md) for the walkthrough.

---

## Manual Apps

Apps that are in no package manager and have to be installed by hand. `Bootstrap` ends by naming the ones missing on this machine, each with its link; nothing is downloaded or installed. The base ships `ManualApps = @()`, so nothing is printed until `Configuration.local.psd1` lists an app. The array replaces wholesale.

| Key | Type | Default | What it does |
| --- | ---- | ------- | ------------ |
| `Name` | string | required | Shown in the reminder. |
| `Url` | string | required | Where to get the app. |
| `InstalledName` | string | exactly `Name` | Wildcard pattern for the name the app is registered under in Windows' installed programs (`"MyVpn*"`). |
| `DetectionPath` | string | none | Instead of `InstalledName`: a file or folder that exists when the app is installed. Takes `{User}`, `{Dev}`, `{MachineType}`, `{AppData}`, `{RepoRoot}` and `%VARIABLES%`, and must be absolute. |
| `Machine` | string | every machine | A machine scope (`"PC/Laptop"`), checked by `Test-MachineTypeScope`. |

An entry with an unknown key, without `Name` or `Url`, with both `InstalledName` and `DetectionPath`, or with an invalid pattern or path is reported and skipped.

**Consumer functions:** `Show-ManualApps` (called at the end of `Bootstrap`; no step toggle)

**Example (opt-in via `Configuration.local.psd1`):**

```powershell
ManualApps = @(
    @{ Name = "MyVpn"; Url = "https://example.com/download"; InstalledName = "MyVpn*"; Machine = "PC/Laptop" }
    @{ Name = "MyTool"; Url = "https://example.com/tool"; DetectionPath = "{User}\Tools\MyTool\MyTool.exe" }
)
```

See [Show-ManualApps](guides/application/Show-ManualApps.md) for the walkthrough.

---

## External Tools

A command that needs an external tool does not need that tool in an app list. It checks for the tool when it is called ([`Confirm-ExternalTool`](../modules/application.md#confirm-externaltool)) and, when the tool is missing, asks whether to install it now; on Yes the tool is installed and the command carries on. This keeps the base app lists minimal: a tool only one command needs is installed the first time that command is used.

**Key:** `ExternalTools` → Hashtable

```powershell
ExternalTools = @{
    Mode  = "Ask"
    Tools = @{
        'claude'     = @{ WinGet = 'Anthropic.ClaudeCode' }
        'code'       = @{ WinGet = 'Microsoft.VisualStudioCode' }
        'conda'      = @{ WinGet = 'Anaconda.Miniconda3' }
        'docker'     = @{ WinGet = 'Docker.DockerDesktop' }
        'dotnet'     = @{ WinGet = 'Microsoft.DotNet.SDK.10' }
        'dotnet-ef'  = @{ Hint = 'dotnet tool install --global dotnet-ef' }
        'fastfetch'  = @{ WinGet = 'Fastfetch-cli.Fastfetch' }
        'gh'         = @{ WinGet = 'GitHub.cli' }
        'git'        = @{ WinGet = 'Git.Git' }
        'magick'     = @{ WinGet = 'ImageMagick.ImageMagick' }
        'npm'        = @{ WinGet = 'OpenJS.NodeJS.LTS' }
        'obsidian'   = @{ WinGet = 'Obsidian.Obsidian' }
        'oh-my-posh' = @{ WinGet = 'JanDeDobbeleer.OhMyPosh' }
        'onefetch'   = @{ WinGet = 'o2sh.onefetch' }
        'pwsh'       = @{ WinGet = 'Microsoft.PowerShell' }
        'wt'         = @{ WinGet = 'Microsoft.WindowsTerminal' }
        'yt-dlp'     = @{ WinGet = 'yt-dlp.yt-dlp' }
    }
}
```

| Key | Type | Default | Description |
| --- | ---- | ------- | ----------- |
| `Mode` | string | `"Ask"` | `"Ask"` offers the install with one Yes/No question (Enter means No). `"Never"` never offers: a missing tool is reported with its install command and the command stops. Compared case-insensitively; anything else throws. |
| `Tools` | hashtable | the block above | The catalog, keyed by the executable name: every external tool a command of the repository calls, so each can be offered on demand while the base app lists install almost none of them. An entry does nothing until a command asks for its tool with `Confirm-ExternalTool`. A tool that is not listed is reported as missing and never offered. |
| `Tools.<name>.WinGet`, `.Scoop`, `.Chocolatey` | string | - | The package id of the tool in that package manager. The manager used is the first one in [`PackageManagers`](#packagemanagers) that has an id here and is installed on the machine; a manager that is not in `PackageManagers` never installs a tool. |
| `Tools.<name>.Hint` | string | - | Optional. Replaces the install command shown when the tool is missing (by default `winget install <id>`, `scoop install <id>` or `choco install <id>`). An entry with a `Hint` and no id is reported, never offered. |

Nothing is installed without a Yes: with redirected input or in an unattended run no question can be asked, so the tool is reported with its install command and the command stops, exactly as with `"Never"`. When a command needs several tools, one question names all the missing ones, and none is installed unless every one of them can be. A tool installed this way is the latest version, is never pinned and is added to no app list; no elevation is requested (a package that needs it raises its own prompt). A tool you want version-locked, or installed by Bootstrap, belongs in your own app list instead. After the install the session PATH is brought up to date from the registry; a tool that still cannot be found is reported with "open a new terminal".

**Consumer functions:** `Confirm-ExternalTool`, through `Get-ExternalToolSettings` (the mode, the catalog) and `Resolve-ExternalToolPackage` (the package manager, the id and the hint for one tool). Called by `Get-VideoTranscript`.

**Example (`Configuration.local.psd1`):**

```powershell
ExternalTools = @{
    Tools = @{
        'yt-dlp' = @{ Scoop = 'yt-dlp' }                          # merged into the shipped entry
        'mytool' = @{ Hint = 'see https://example.com/mytool' }
    }
}
```

See [Confirm-ExternalTool](guides/application/Confirm-ExternalTool.md) for the walkthrough.

---

## Video Transcript

The settings of `Get-VideoTranscript` (alias `transcript`), which writes the transcript of a video as a Markdown file, or prints it with `-Print`. It needs the external tool `yt-dlp` on PATH, which is not part of the base app lists: the first call that misses it offers to install it (see [External Tools](#external-tools)).

**Key:** `Transcript` → Hashtable

```powershell
Transcript = @{
    OutputRoot          = ""       # where the file lands: "" => the Desktop
    Language            = "en"     # the caption language code
    IncludeHeader       = $true    # start with the title, the channel and the link
    ParagraphGapSeconds = 2        # a pause this long starts a new paragraph; 0 => never
    ParagraphMaxWords   = 120      # a paragraph ends at the first sentence end after this many words
    YouTube             = @{}      # a site block: overrides any of the five keys for that site
}
```

| Key | Type | Default | What it controls |
| --- | ---- | ------- | ---------------- |
| `OutputRoot` | string | `""` | Where the transcript file lands: an absolute path, or a path relative to the Desktop (`"Transcripts"`). Empty is the Desktop. No placeholders. The folder is created when it does not exist. The file is named `<title>_<yyyyMMdd>_<HHmmss>.md` and an existing file is never overwritten. Not used with `-Print`. |
| `Language` | string | `"en"` | The caption language code. A manual track in the language is preferred; the automatic track is used only in the video's own language, never one of the site's machine translations. Must not be empty. `Get-VideoTranscript -Language` overrides it for one call. |
| `IncludeHeader` | bool | `$true` | Start the transcript with the title, the channel and the link. `Get-VideoTranscript -NoHeader` turns it off for one call. Anything but a boolean throws. |
| `ParagraphGapSeconds` | number | `2` | A pause in speech this long starts a new paragraph. `0` turns the rule off. From 0 to 3600. |
| `ParagraphMaxWords` | int | `120` | A paragraph ends at the first sentence end after this many words, or after one and a half times as many when no sentence end comes. A whole number from 1 to 100000. |
| `<Site>` | hashtable | `YouTube = @{}` | A site block. Any other key that holds a hashtable is one: it is named after the site as `yt-dlp` reports it (compared case-insensitively, so `YouTube` matches the reported `Youtube`) and overrides any of the five keys above for videos of that site only. A site without a block uses the keys above. |

Only the json3 caption format (YouTube's) is read, so a video of another site works only when that site offers its captions in json3.

**Consumer functions:** `Get-VideoTranscript`, through `Get-TranscriptSettings` (merges the built-in defaults, the top-level keys and the site block, and validates them)

**Example (`Configuration.local.psd1`):**

```powershell
Transcript = @{
    OutputRoot = "Transcripts"
    YouTube    = @{ ParagraphMaxWords = 80 }
}
```

See [Get-VideoTranscript](guides/helper/Get-VideoTranscript.md) for the walkthrough.

---

## PSReadLine (Interactive Shell Options)

Every editing, history and prediction option the profile applies to PSReadLine on shell start, in one section. Applied by `Initialize-PSReadLine` (System module), which the profile calls after `Import-Module PSReadLine` and **before** `Initialize-OhMyPosh` - `EditMode` installs a whole key map, and applying it after a theme has bound `Enter` for its transient prompt would reset that binding.

Every key is optional. `$null` (or a missing key) means "do not touch it": `Initialize-PSReadLine` makes no call for that key and PSReadLine keeps its own default. The base ships the behaviour the profile always hardcoded and leaves the history limits alone.

**Keys:**

- `EditMode` - `Windows`, `Emacs` or `Vi`. Ships `Windows`. Always applied first.
- `KeyHandlers` - `@{ <Key> = "<PSReadLine function>" }`, one `Set-PSReadLineKeyHandler` per entry. Ships `UpArrow = "HistorySearchBackward"` and `DownArrow = "HistorySearchForward"` (prefix search instead of plain history walk). Merges per key: add a binding by adding a key; drop a base binding by setting that key to `$null`.
- `MaximumHistoryCount` - **Opt-in.** Positive integer. Sets **both** PSReadLine's recall cap (arrow keys, `Ctrl+R`) and the session `$MaximumHistoryCount` (`Get-History`, `Invoke-History`); the latter is clamped to PowerShell's 32767 ceiling, so 32767 makes the two agree exactly. Ships `$null` (PSReadLine's own 4096). Anything that is not a positive integer is reported with a warning at shell start and both limits are left alone. PSReadLine never trims its history file - it appends every command and loads the newest `MaximumHistoryCount` lines at startup - so this is what is recallable, not what is stored.
- `HistorySavePath` - **Opt-in.** Where PSReadLine writes its history file. `%ENV%` variables are expanded. Ships `$null` (PSReadLine's `%APPDATA%\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt`).
- `HistoryNoDuplicates` - `$true`/`$false`. Ships `$true`. Hides repeated commands during recall and search (each distinct line shown once, at its most recent position); every invocation is still written to the file.
- `PredictionSource` - `None`, `History`, `Plugin` or `HistoryAndPlugin`. Ships `History`.
- `PredictionViewStyle` - `InlineView` or `ListView`. Ships `ListView`.
- `Colors` - **Opt-in.** `@{ ListPrediction = ...; ListPredictionSelected = ...; Emphasis = ... }`, each optional. Ships `$null` (PSReadLine's own colours). A value is a colour name (`black`, `red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, `white`, `default`), 0-255 or `#RRGGBB`, converted to the escape sequence PSReadLine stores. Anything else is reported with a warning at shell start and skipped, and the other colours still apply.
    - `ListPrediction` - a row's `>` and its source name, such as `History`. PSReadLine draws the command itself in the terminal's default colour, and no option changes that.
    - `ListPredictionSelected` - the selected row's background.
    - `Emphasis` - the typed text inside the rows. PSReadLine also uses this colour for other matches, such as the `Ctrl+R` search.

The prediction keys and `Colors` are applied last and inside a `try`/`catch`: the prediction options throw on a console without virtual-terminal support (redirected output, CI, automation hosts), the list colours throw on a PSReadLine older than the list (Windows PowerShell's 2.0.0), and everything above them has already applied when they do.

**Consumer function:** `Initialize-PSReadLine`

**Example:**

```powershell
# Configuration.local.psd1 - raise both recall limits, keep everything else
PSReadLine = @{
    MaximumHistoryCount = 32767
}
```

See [Initialize-PSReadLine](guides/system/Initialize-PSReadLine.md).

---

## Terminal Greeting (startup and the `c` alias)

What a shell greets you with, and what `c` (`Show-TerminalGreeting`, System module) redraws. Three steps, each its own exported function and each switchable on its own: `Clear` (`Clear-Host`, ships on), `Fastfetch` (the fastfetch system info panel, font-fitted, ships on) and `Onefetch` (the onefetch repository panel, ships **off**).

Onefetch is opt-in: it is only meaningful inside a git repository, and not every machine has the binary. Turned on, it is still skipped silently outside a repository, so there is no directory where the greeting errors. Every step skips itself silently when its binary is missing, and `Set-LogLevel Verbose { c }` says why.

Resolved by `Resolve-TerminalGreetingSettings`, per key: an explicit parameter on the `Show-TerminalGreeting` call beats the configured value, which beats the built-in default. A value outside its range, or not an integer, is reported with a warning at the prompt and the built-in default is used for that key; `$null` (or a missing key) means "use the default" silently. The base ships the built-in defaults, so a vanilla install, a missing section and a fork that has not migrated all behave identically.

**Keys:**

- `Clear.Enabled` - Boolean. Whether the screen is cleared. Ships `$true`.
- `Fastfetch.Enabled` - Boolean. Whether the system info panel is shown. Ships `$true`.
- `Onefetch.Enabled` - Boolean. Whether the repository panel is shown. Ships `$false`.
- `Onefetch.IncludeInAutoFit` - Boolean. Whether onefetch's height counts towards the font fit, so both panels are fitted together. Ships `$true`. Off fits fastfetch alone, and onefetch then scrolls the top of the panel away when the two do not both fit.
- `Onefetch.InProjectTerminals` - Boolean. Whether `Open-ProjectTerminals` appends `Invoke-Onefetch` to each project tab's command, after the `Set-Location`. Ships `$true`. The terminal greeting cannot cover those tabs and no configuration can make it: a tab is spawned as `pwsh -NoExit -EncodedCommand <Set-Location ...>`, and PowerShell runs the profile BEFORE the encoded command, so the greeting tests whatever directory Windows Terminal started the tab in rather than the project it is about to move to. Appending the call after `Set-Location` is the only point at which the tab is standing in the repository. `-InvokeOnefetch` on the call wins over this key.
- `Onefetch.Arguments` - Array of strings. Extra arguments for the onefetch binary, for example `@("--no-art")` or `@("--no-merges")`. Ships `@()`. **Arrays replace wholesale on merge**, so write the whole list. This is onefetch's only configuration surface: it has no configuration file, so unlike fastfetch there is nothing to dotfile and symlink, and this array is where its whole appearance lives.
- `Onefetch.Style` - Hashtable. What the command line cannot say, rewritten in onefetch's output afterwards by `Format-OnefetchPanel`. Ships off. Needs the all-hosts profile linked (the global `onefetch` wrapper lives there) and a terminal that renders a true colour - Windows Terminal or WezTerm, the same guard the fastfetch image logo sits behind.
- `Onefetch.Style.Enabled` - Boolean. Whether the panel is restyled at all. Ships `$false`.
- `Onefetch.Style.Separator` - String. Replaces the hardcoded `:` after each field name, which no onefetch flag can: in `--text-colors`, "colon" is a *colour* slot rather than a string, and `--number-separator` is the thousands separator inside numbers. `" -> "` reads like a fastfetch separator. Ships `""`, which keeps the colon. A separator wider than the `:` shifts every value right, and the continuation lines are re-padded to follow it.
- `Onefetch.Style.Colors` - Hashtable keyed by the ANSI index onefetch was told to use, valued by the SGR parameters to paint it with instead, as `@{ "12" = "38;2;30;144;255" }`. Ships `@{}`. This is the only route to a true colour: `--text-colors` takes indices `0-15` and rejects anything above with `33 is not in 0..16`, so `38;2;30;144;255` cannot be passed to the binary at all. Pair it with `Arguments`, which is where you tell onefetch *which* index to use for each slot.

`Fastfetch.AutoFit` is how the panel is fitted into the Windows Terminal window. The function resets the font to the profile default, then presses `Ctrl+Minus` one step at a time - waiting for the terminal to reflow after each - until the panel fits, `MaxShrinkSteps` steps have been taken, or the terminal stops shrinking (its minimum font). Nothing in this branch is per machine: the fit is measured against the live window on every call, so a small laptop display or a high DPI scale needs no value of its own. The image logo follows the font on its own, because `Get-FastfetchLogoArgument` re-reads the cell size at display time.

- `Fastfetch.AutoFit.Enabled` - Boolean. Whether the font is fitted at all. Ships `$true`. Off sends no keystrokes whatsoever and shows the panel at whatever font the tab is on - distinct from `MaxShrinkSteps = 0`, which still presses `Ctrl+0` to reset to the default.
- `Fastfetch.AutoFit.MaxShrinkSteps` - Integer, 0-50. `Ctrl+Minus` steps allowed below the default font. Ships `10`. `0` resets the font to the default and never shrinks, which shows whether the panel fits at all at the default size.
- `Fastfetch.AutoFit.ReflowTimeoutMilliseconds` - Any positive integer, no upper bound. How long `Wait-ConsoleReflow` polls the window size after a keystroke before assuming the terminal is not going to change. Ships `10`. This is the knob to tweak and test per terminal and machine: too short and a shrink step reads the old size before the terminal has reflowed, so the loop stops early with `cannot shrink further` in the verbose log; too long and every `c` waits the full value once, because the reset when the font is already at the default changes nothing. Every shrink step that does reflow returns as soon as the change is seen.
- `Fastfetch.AutoFit.PromptReserve` - Integer, 0-20. Rows kept free below the panel for the upcoming prompt when judging vertical overflow (one further row is always kept for the line the cursor ends on). Ships `1`.

**Consumer functions:** `Show-TerminalGreeting`, `Invoke-Clear`, `Invoke-Fastfetch`, `Invoke-Onefetch`, `Format-OnefetchPanel`, `Resolve-TerminalGreetingSettings`, `Open-ProjectTerminals` (which appends `Invoke-Onefetch` to each project tab, gated on `Onefetch.InProjectTerminals`)

**Example:**

```powershell
# Configuration.local.psd1 - the repository panel on, at most three shrink steps, two prompt rows
TerminalGreeting = @{
    Fastfetch = @{
        AutoFit = @{
            MaxShrinkSteps = 3
            PromptReserve  = 2
        }
    }
    Onefetch  = @{
        Enabled            = $true
        InProjectTerminals = $true
        Arguments          = @("--no-art")
    }
}
```

```powershell
# Configuration.local.psd1 - the repository panel restyled to match a fastfetch palette exactly.
# Arguments picks which ANSI index paints each slot; Style.Colors maps those indices to the true
# colours --text-colors cannot take, and Style.Separator replaces the colon no flag can.
TerminalGreeting = @{
    Onefetch = @{
        Enabled   = $true
        Arguments = @("--text-colors", "12", "9", "9", "12", "9", "15", "--nerd-fonts", "--no-bold")
        Style     = @{
            Enabled   = $true
            Separator = " -> "
            Colors    = @{
                "12" = "38;2;30;144;255"  # dodger blue - fastfetch keyColor
                "9"  = "38;2;255;0;0"     # neon red    - fastfetch display.color.separator
            }
        }
    }
}
```

See [Show-TerminalGreeting](guides/system/Show-TerminalGreeting.md), [Invoke-Fastfetch](guides/system/Invoke-Fastfetch.md), [Invoke-Onefetch](guides/system/Invoke-Onefetch.md), [Format-OnefetchPanel](guides/system/Format-OnefetchPanel.md) and [Resolve-TerminalGreetingSettings](guides/system/Resolve-TerminalGreetingSettings.md).

---

## UI & Display Configuration

### Console Colors

Colors used by various output functions.

**Keys:**

- `ListFunctionsColors` - Colors for `List-Functions`
- `ShowFunctionDetailsColors` - Colors for `Show-FunctionDetails`

### Loading Spinners

Animation styles for long-running operations.

**Keys:**

- `LoadingSpinners` → Hashtable of style name → `@{ Symbols = @(...); Delay = <ms> }`, deep-merged with the local override
- `DefaultSpinner` → Style name used only when `Loading-Spinner -Style ""` is passed (the parameter defaults to `Dots`)

**Consumer function:** `Loading-Spinner`

---

## Window Management & FancyZones

### Layout Numbers & Zone Mappings

**Keys:**

- `LayoutNumbers` - Maps layout names (from `custom-layouts.json`) to `Win+Ctrl+Alt+[Number]` hotkey slots. Layout names are arbitrary; up to 10 layouts, values 0-9, each value unique, and every name must exist in `custom-layouts.json`. Each entry must also stay in sync with `layout-hotkeys.json`: the same-numbered hotkey there must point at that layout's uuid, or `Apply-FancyZones` applies the wrong layout.
- `ZoneNameMappings` → Human-readable zone names to zone indices, per layout. Indices must exist in the layout's `custom-layouts.json` definition (for canvas layouts, a zone's index is its position in the `zones` array); update the mappings in lockstep when adding or reshaping layouts.
- `FancyZonesApplyMethod` - How `Apply-FancyZones` puts a workspace's zone layouts onto its virtual desktops. `"File"` (the shipped default) writes the entries for every desktop into FancyZones' `applied-layouts.json`, lets FancyZones reload the file and proves the reload with one probe shortcut on the current desktop, so no desktop is switched to; any desktop that does not verify falls back to the shortcut pass automatically. `"Hotkeys"` is the previous behaviour: switch to every desktop and send `Win+Ctrl+Alt+[Number]` there. Set it in `Configuration.local.psd1` when a PowerToys update changes the file format or the file watcher; anything other than these two values is treated as `"File"` with a note in the verbose log.
- `WorkspaceLayoutPipelining` - Whether `Set-WorkspaceWindowLayout` positions and snaps each virtual desktop as soon as every window on it is stable, while the slower windows on other desktops are still loading (`$true`, the shipped default), or waits for the slowest window of the whole workspace and does all of it afterwards (`$false`). Verification stays global and the in-process retry runs the full layout either way; the flag exists to compare the two orders with `Get-WorkspaceBenchmark` and as an escape hatch.
- `WorkspaceLayoutPrepareEarly` - Whether `Open-Workspace` runs the layout preamble - the RPC probe, the layout file and its validation, the virtual desktop resize and the FancyZones zone layouts (`Set-WorkspaceWindowLayout -PrepareOnly`) - BEFORE the launch actions (`$true`, the shipped default) or leaves all of it to the layout action after them (`$false`). That work depends on no window and ran at 3.4 s under the start-up load of a dozen applications against 0.2 s idle; the layout action then finds the desktops and zone layouts in place and skips them. A window-only retry is never prepared, and a failed preparation leaves the action to do the work as before.

`Test-FancyZonesConfiguration` validates all of these constraints (plus `custom-layouts.json` internal consistency) automatically at the start of every workspace open.

Whether any of the three flags actually makes a workspace open faster on a given machine is a question for `Measure-WorkspaceOpen`, which opens the workspace under each value in interleaved rounds and compares medians, not for two opens compared by eye - the spread between two opens of the same configuration is larger than any flag's effect.

**Consumer functions:** `Apply-FancyZones`, `Get-FancyZone`, `Open-Workspace`, `Set-WorkspaceWindowLayout`, `Test-FancyZonesConfiguration`

### Reset-Windows Defaults

Per-machine defaults for `Reset-Windows`, keyed by machine type (`PC`, `Laptop`, `Work`, `Test`, plus a `Default` fallback). Explicit `-VirtualDesktop` / `-Monitor` parameters override these.

The key used is the one `Get-LayoutMachineType` resolves, not the raw detected type: a [layout set override](#layout-set-overrides) (or a small primary display) selects the matching reset profile, so a machine on a borrowed monitor setup does not consolidate windows onto a monitor it no longer has. Give the override name its own entry when its setup needs different targeting.

**Key:** `ResetAllWindowsDefaults`

Each entry holds:

- `VirtualDesktop` → 1-based desktop to consolidate all windows onto
- `Monitor` → Target monitor for the move pass - index (`"2"`), label (`"Primary"`/`"Secondary"`), or device name; `""` skips monitor targeting

```powershell
ResetAllWindowsDefaults = @{
    PC      = @{ VirtualDesktop = 1; Monitor = "2" }  # consolidate onto monitor 2
    Laptop  = @{ VirtualDesktop = 1; Monitor = "" }   # single-monitor, no targeting
    Work    = @{ VirtualDesktop = 1; Monitor = "" }
    Test    = @{ VirtualDesktop = 1; Monitor = "" }
    Temp    = @{ VirtualDesktop = 1; Monitor = "" }   # matches a LayoutMachineTypeOverrides value
    Default = @{ VirtualDesktop = 1; Monitor = "" }
}
```

**Consumer function:** `Reset-Windows`

### Display-Aware Window Sizing

Three sections decide how large windows end up. Two of them are **display-aware**: they are hashtables of rows, and the row that applies is resolved in this order.

1. `SmallDisplay` - present **and** the live primary display is at most 3000px wide (laptop-class)
2. The row named after the machine type `Get-LayoutMachineType` resolves, so a [layout set override](#layout-set-overrides) or `SmallDisplayMachineType` steers these sections too
3. `Default`
4. Nothing matched → the function's own built-in value

`SmallDisplay` is checked first because the machine type cannot express it. A laptop reports the machine type `Laptop` both on its own panel and docked to a large external monitor, so a `Laptop` row alone can only be right in one of those two states. `SmallDisplay` is the state-dependent one: it wins while the small panel is primary and disappears the moment a big display takes over. A machine that never uses a laptop-class display simply omits the row - the display is only measured when the row exists.

An invalid value never throws; it falls back to the built-in default, so a typo cannot abort a workspace open mid-loop.

#### `CenterTerminalSizing`

The on-screen pixel size `Center-Terminal` aims the Windows Terminal at. `Center-Terminal` converts it to per-monitor percentages at run time, so **one target already produces the same physical terminal size on every display** - the rows exist to *tune* that target per machine, not to make it uniform.

Each row holds `TargetWidthPx` / `TargetHeightPx` (desired on-screen size) plus `Min*Percent` / `Max*Percent` clamps. The shipped `Default` targets 1376x700 px, which is exactly what the legacy 40% x 50% yields on a 3440x1440 ultrawide.

The **legacy flat shape** - `TargetWidthPx` and friends directly in the section, with no rows - is still accepted and applies to every machine. It is detected first and wins outright, which is what keeps the hybrid case correct: `Configuration.local.psd1` deep-merges over the base, so a flat local override on top of a keyed base leaves both in one hashtable, and the flat keys are the ones the user actually edited.

```powershell
CenterTerminalSizing = @{
    Default      = @{ TargetWidthPx = 1376; TargetHeightPx = 700; MinWidthPercent = 25; MaxWidthPercent = 72; MinHeightPercent = 35; MaxHeightPercent = 75 }
    SmallDisplay = @{ TargetWidthPx = 1152; TargetHeightPx = 624; MinWidthPercent = 25; MaxWidthPercent = 90; MinHeightPercent = 35; MaxHeightPercent = 90 }
}
```

**Consumer functions:** `Center-Terminal` (via `Resolve-CenterTerminalSizing`), `Kill-All`

#### `ResizeWindowsPercent`

The percentage `Resize-Windows` shrinks windows by when it is called **without** an explicit `-Percent` - which is how `Set-WorkspaceWindowLayout`'s first-open normalization and its retry passes call it. An explicit `-Percent` always wins.

Valid range is 10-500; a missing section, an unmatched row, or an invalid value all fall back to the built-in `70`. A laptop panel typically wants a gentler shrink than a wide monitor, since it has far less room to give up - that is the `SmallDisplay` row's job.

```powershell
ResizeWindowsPercent = @{
    Default      = 70
    SmallDisplay = 80   # shrink less on a laptop-class panel
}
```

**Consumer function:** `Resize-Windows` (via `Resolve-ResizeWindowsPercent`)

#### `SnapInsetPercent`

A plain number, not a keyed section. The fraction of a target zone trimmed off **each side** before a window is handed to FancyZones for snapping, so the snap target stays unambiguous.

Valid range is `0.0`-`0.49` (two insets of `0.5` would leave a zero-width window); an invalid or missing value falls back to the built-in `0.05`. This is the single source of truth for all seven placement paths - previously the same `0.05` was hardcoded in each of them.

```powershell
SnapInsetPercent = 0.05
```

**Consumer functions:** `Get-WindowInsetPercent`, read by `Resize-Windows`, `Get-InsetWindowBounds`, `Resize-PositionedWindows`, `Invoke-MultiZoneWindowSnap`, `Invoke-SingleZoneWindowSnap`, `Set-WindowLayouts`, `Snap-AllWindows`

---

## WSL Configuration

**Key:** `DefaultWSLDistribution` → WSL distro name

**Consumer functions:** `Configure-WSL`, `Initialize-WSLEnvironment`, `Test-WSLEnabled`

The base ships it empty; WSL provisioning (`Configure-WSL`, `Initialize-WSLEnvironment`,
`Configure-WSLSSH`), `Open-WSLTab`, and WSL symlinks all no-op until you set a distribution
(e.g. `"Ubuntu"`) in `Configuration.local.psd1`. All provisioning targets this distribution
explicitly (`wsl -d <distro>`) and `Configure-WSL` pins it as the WSL default on every run -
Docker Desktop and podman machines routinely steal the default distribution, which would
otherwise silently redirect bare `wsl` commands into the wrong distro.

**Key:** `DefaultWSLUsername` → WSL account username (lowercase)

**Consumer function:** `Configure-WSL`

Optional. When set (e.g. `"alice"` in `Configuration.local.psd1`), `Configure-WSL` creates the
account non-interactively on first installation and makes it the distribution's default user
via `/etc/wsl.conf`; only the sudo password is still prompted - passwords never live in
configuration. The base ships it empty, which falls back to the distribution's interactive
first-launch account wizard. Mixed-case values are lowercased automatically (Linux usernames
are lowercase - note the WSL user routinely differs from the Windows username, e.g. Windows
`Alice` vs WSL `alice`).

---

## Customization Guide

### Adding a New Machine

1. Add hostname → machine type mapping in `HostnameToMachineType`
2. Add base paths in `BasePaths`
3. Add machine-specific theme in `Themes`
4. Add wallpaper settings in `WallpaperDarkSettings` / `WallpaperLightSettings`
5. Add taskbar apps (optional) in `TaskbarConfiguration`
6. Create layout files in `Layouts/{MachineType}/` folder

### Adding a New Project

1. Add project path in `PathTemplates.Projects`
2. Add a `ProjectActions` entry - it defines what opening does AND puts the project in the `Open-Project` menu
3. (Optional) Add to `VSCodeProjects`, `VisualStudioSolutions`, `ProjectTerminals`, `RunnableProjectMappings`

### Adding a New Browser Group

1. Add group to `BrowserGroups` using one of the four supported formats
2. Ensure URL names are unique across all groups
3. Test with `Open-Browser -Groups "GroupName"`

### Adding a New Symbolic Link

1. Add entry to `PathTemplates.SymbolicLinks`
2. Use `{RepoRoot}` placeholder for source files
3. Use `/` for WSL symlinks, `\` for Windows symlinks
4. Run `SymbolicLinkMaker` to create the links
