# First Run

After `Install-Bootstrap` completes, the main `Bootstrap` function runs with `-WithInitialSetup`. Here's everything that happens.

## What a Vanilla First Run Actually Does

The base configuration ships **empty by default**: a vanilla install applies nothing personal - no
theme or wallpaper, no locale, keyboard layout, or display language, no power settings, no taskbar
pins, no personal symlinks. Every consumer function no-ops with a "not configured" warning when its
section is empty, and Microsoft Activation Scripts and Win11Debloat no longer prompt - they are
opt-in via `BootstrapConfig.Steps`. Personalization is opted into per feature via
`Configuration.local.psd1` (see the [Configuration Overview](../configuration/overview.md)).

What a vanilla run DOES do: install the framework apps (PowerShell 7, Windows Terminal, PowerToys)
at their pinned versions, install the PowerShell modules, and create the framework symlinks (the
PowerShell profile + configuration and the FancyZones files). It does **not** clone or pull other
repositories - `RepositoryUpdate` is opt-in (see below) - it does not upgrade the software already
on the machine - `UpgradeAll` is opt-in too - and it does not throw away whatever it links over: a
real file already sitting at a link path is backed up first.

Every step is individually toggleable via `BootstrapConfig.Steps` (or per invocation with
`Bootstrap -Skip <steps>` / `-Include <steps>`) - see the
[Bootstrap module](../modules/bootstrap.md#resolve-bootstrapsteps).

## Complete Bootstrap Flow

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                      BOOTSTRAP -WithInitialSetup                            │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                             │
│  QUESTIONS FIRST: Request-BootstrapAnswers                                  │
│  └─→ Asks everything the enabled steps need, the rest runs on its own       │
│                                                                             │
│  PHASE 1: INITIAL SETUP (only with -WithInitialSetup flag)                  │
│  ├─→ Rename-Machine                                                         │
│  │   └─ No-op on a first run: Initialize-Configuration mapped the hostname  │
│  ├─→ Start-MicrosoftActivationScripts                                       │
│  │   └─ Optional Windows/Office activation (opt-in via Steps)               │
│  └─→ Start-Win11Debloat                                                     │
│      └─ Runs local vendored Win11Debloat (opt-in via Steps)                 │
│                                                                             │
│  PHASE 2: REPOSITORY SYNCHRONIZATION                                        │
│  ├─→ Git identity guarantee (restored from GitConfig when unset)            │
│  └─→ Update-Repositories (opt-in via Steps.RepositoryUpdate)                │
│      ├─ Clone the groups RepositoryUpdateScope names for this machine       │
│      └─ Pull latest changes for existing repos                              │
│                                                                             │
│  PHASE 3: SYSTEM CONFIGURATION                                              │
│  ├─→ Set-CustomExecutionPolicy                                              │
│  ├─→ Enable-DeveloperMode (opt-in via Steps; for symlinks w/o admin)        │
│  ├─→ Enable-ClassicContextMenu (opt-in via Steps; classic right click menu) │
│  ├─→ Set-PowerPlan -Auto                                                    │
│  ├─→ Set-PowerButtonActions -Auto                                           │
│  ├─→ Set-AutoLock -Auto                                                     │
│  ├─→ Set-WindowsUpdate -Auto                                                │
│  ├─→ Set-SystemTheme -Auto (Dark/Light based on Themes config)              │
│  ├─→ Set-KeyboardLayouts (from KeyboardLayouts config)                      │
│  ├─→ Set-Locale (from Locales config)                                       │
│  ├─→ Set-DisplayLanguage (from DisplayLanguages config)                     │
│  ├─→ Copy-LanguageSettingsToSystem (opt-in, SystemLanguageSettings)         │
│  ├─→ Display-SystemLanguageSettings                                         │
│  ├─→ Configure-NerdFont (from NerdFonts config)                             │
│  ├─→ Install-PowerShellModules                                              │
│  ├─→ Set-SpecialFolders (from SpecialFolders config)                        │
│  ├─→ Restart-Explorer                                                       │
│  └─→ Configure-WSL (config-gated: Steps.WSL)                                │
│                                                                             │
│  PHASE 4: PACKAGE MANAGEMENT                                                │
│  │   Only managers in play run: listed in PackageManagers AND holding at    │
│  │   least one app for this machine. Base config => WinGet alone.           │
│  ├─→ Install-WinGetPackageManager                                           │
│  ├─→ Install-WingetApps (from WinGetApps.csv)                               │
│  ├─→ Install-ScoopPackageManager (skipped: empty ScoopApps.csv)             │
│  ├─→ Install-ScoopApps (from ScoopApps.csv)                                 │
│  ├─→ Install-ChocolateyPackageManager (skipped: empty ChocolateyApps.csv)   │
│  ├─→ Install-ChocolateyApps (from ChocolateyApps.csv)                       │
│  └─→ Upgrade-All (opt-in via Steps.UpgradeAll; OFF by default)              │
│                                                                             │
│  PHASE 5: DEVELOPMENT TOOLS                                                 │
│  ├─→ PersonalSteps (fork-defined functions or commands; base runs none)     │
│  └─→ Install-DotnetEf (Entity Framework tools)                              │
│                                                                             │
│  PHASE 6: ENVIRONMENT CONFIGURATION                                         │
│  ├─→ Set-EnvironmentVariables -Auto                                         │
│  │   └─ From AutoEnvironmentVariables config                                │
│  ├─→ Create-CondaEnvironments                                               │
│  ├─→ Configure-NuGetConfig (opt-in via Steps)                               │
│  └─→ Configure-NpmConfig (opt-in via Steps)                                 │
│                                                                             │
│  PHASE 7: TASKBAR & VISUAL CONFIGURATION                                    │
│  ├─→ Configure-Taskbar -FromBootstrap                                       │
│  │   └─ Pins configured apps in order                                       │
│  ├─→ Set-TaskbarSettings (config-gated: TaskbarSettings)                    │
│  └─→ Set-VisualEffects (config-gated: VisualEffects)                        │
│                                                                             │
│  PHASE 8: WSL & SYMBOLIC LINKS                                              │
│  ├─→ Initialize-WSLEnvironment                                              │
│  │   └─ Shell setup inside WSL (Configure-WSL installs the distro)          │
│  ├─→ SymbolicLinkMaker                                                      │
│  │   └─ Creates all symlinks from SymbolicLinks config                      │
│  ├─→ Set-StartupTasks                                                       │
│  │   └─ Scheduled tasks of the configured startup tasks (none by default)   │
│  ├─→ Set-LoginItems                                                         │
│  │   └─ Adds the LoginItems apps to the user's Run key (none by default)    │
│  ├─→ Deploy-AiArtifacts (opt-in via Steps.AiArtifacts)                      │
│  │   └─ Links AI/<Kind>/<source>/<item> into the apps AiArtifacts.Deploy    │
│  │      names (skills, mods, rules, prompts, agents), Windows and WSL       │
│  ├─→ Deploy-AiMarketplaces (opt-in via Steps.AiMarketplaces)                │
│  │   └─ Claude Code plugin marketplaces + their plugins                     │
│  ├─→ Deploy-AiMcpServers (opt-in via Steps.AiMcpServers)                    │
│  │   └─ MCP servers into Claude Code (its CLI) and Codex (config.toml)      │
│  ├─→ Initialize-AiProfile (opt-in via Steps.AiProfileInit)                  │
│  │   └─ The AI profile's sign-ins at the terminal (Plan login, gh, /mcp)    │
│  ├─→ Enable-ObsidianCli (opt-in via Steps.ObsidianCli)                      │
│  ├─→ Deploy-VSCodeProfiles (opt-in via Steps.VSCodeProfiles)                │
│  └─→ Configure-WSLSSH                                                       │
│      └─ Sets up SSH keys in WSL                                             │
│                                                                             │
│  PHASE 9: FINALIZATION                                                      │
│  ├─→ Lock taskbar layout (opt-in via Steps)                                 │
│  ├─→ Restart-Explorer                                                       │
│  ├─→ Show-PackageSummary                                                    │
│  ├─→ Show-ManualApps                                                        │
│  │   └─ Names the missing ManualApps apps with their links (none by default)│
│  └─→ Restart-Machine (asked at the start)                                   │
│                                                                             │
└─────────────────────────────────────────────────────────────────────────────┘
```

## Running with Initial Setup

First-time installation automatically uses:

```powershell
Bootstrap -WithInitialSetup
```

This adds the first-time-only steps:

| Step                               | Description                             | Default                                                    |
| ---------------------------------- | --------------------------------------- | ---------------------------------------------------------- |
| `Rename-Machine`                   | Set hostname for machine type detection | On, but a no-op on a first run: `Initialize-Configuration` has already mapped the current hostname to `Test`; rename later with `Rename-Machine -Override` |
| `Start-MicrosoftActivationScripts` | Windows/Office activation               | Off - opt in via `BootstrapConfig.Steps` (no prompt)       |
| `Start-Win11Debloat`               | Runs local vendored Win11Debloat        | Off - opt in via `BootstrapConfig.Steps` (no prompt)       |

Steps that run on **every** Bootstrap but ship off, because they act the moment they run (in
execution order):

| Step                 | Description                                                     | Default                                       |
| -------------------- | --------------------------------------------------------------- | --------------------------------------------- |
| `RepositoryUpdate`   | Clones and pulls every repository `BootstrapConfig.RepositoryUpdateScope` names for this machine | Off - opt in via `BootstrapConfig.Steps` |
| `DeveloperMode`      | Enables Developer Mode (symlinks without admin)                 | Off - opt in via `BootstrapConfig.Steps`      |
| `ClassicContextMenu` | Right click opens the classic context menu on Windows 11        | Off - opt in via `BootstrapConfig.Steps`      |
| `SystemLanguageSettings` | Copies your display language, keyboards and formats to the sign-in screen and new users (needs administrator privileges) | Off - opt in via `BootstrapConfig.Steps` |
| `UpgradeAll`         | Upgrades every WinGet, Scoop and Chocolatey app that has an update, so **every** package already on the machine, not just WinuX's | Off - opt in via `BootstrapConfig.Steps` |
| `NuGetConfig`        | Writes a NuGet config (prompts for a GitHub PAT)                | Off - opt in via `BootstrapConfig.Steps`      |
| `NpmConfig`          | Writes the npm registry tokens into the user npmrc (prompts for a GitHub PAT) | Off - opt in via `BootstrapConfig.Steps` |
| `AiArtifacts`        | Machine-global AI skills, mods, rules, prompts and agents linked into the apps `AiArtifacts.Deploy` names | Off - opt in via `BootstrapConfig.Steps` |
| `AiMarketplaces`     | Claude Code plugin marketplaces in the user settings, and their plugins installed through the CLI | Off - opt in via `BootstrapConfig.Steps` |
| `AiMcpServers`       | MCP servers added to Claude Code through its CLI and to Codex's `config.toml` | Off - opt in via `BootstrapConfig.Steps` |
| `AiProfileInit`      | Walks the AI profile's one-time sign-ins (`Initialize-AiProfile`); waits at the terminal | Off - opt in via `BootstrapConfig.Steps` |
| `ObsidianCli`        | Turns the Obsidian command line interface on (per-machine Obsidian app setting) | Off - opt in via `BootstrapConfig.Steps` |
| `VSCodeProfiles`     | Links VS Code profile files from the repository and installs their extensions | Off - opt in via `BootstrapConfig.Steps` |
| `LockedStartLayout`  | Locks the taskbar layout via registry policy                    | Off - opt in via `BootstrapConfig.Steps`      |

Every other step defaults on, because its function no-ops while its configuration section is empty: `RenameMachine`, `ExecutionPolicy`, `PowerPlan`, `PowerButtonActions`, `AutoLock`, `WindowsUpdate`, `SystemTheme`, `KeyboardLayouts`, `Locale`, `DisplayLanguage`, `NerdFont`, `PowerShellModules`, `SpecialFolders`, `WSL`, `WinGetApps`, `ScoopApps`, `ChocolateyApps`, `DotnetEf`, `EnvironmentVariables`, `CondaEnvironments`, `Taskbar`, `SymbolicLinks`, `StartupTasks` and `LoginItems`. The base `Configuration.psd1` spells `RepositoryUpdate` and `UpgradeAll` out as `$false` and sets `WSL` per machine type.

`StartupTasks` runs right after `SymbolicLinks`: `Set-StartupTasks` registers the Windows scheduled tasks that run your [startup tasks](../configuration/guides/workflow/Invoke-StartupTasks.md) at sign-in, unlock and wake, and removes the ones nothing needs any more. `Startup.Tasks` ships empty, so a vanilla run registers nothing. Keeping the repositories current between Bootstrap runs is one such task, if you add it: `Update-Repositories -All -NoClone -Quiet`, once a day, when a terminal opens.

## What Gets Installed

### PowerShell Modules

| Module           | Purpose                            |
| ---------------- | ---------------------------------- |
| `Terminal-Icons` | File/folder icons in terminal      |
| `PSReadLine`     | Advanced command-line editing      |
| `z`              | Smart directory jumping (frecency) |
| `VirtualDesktop` | Virtual desktop management         |
| `ps2exe`         | Convert scripts to .exe            |
| `Pester`         | Testing framework                  |

### Package Managers

| Manager        | Purpose                              |
| -------------- | ------------------------------------ |
| **WinGet**     | Microsoft's official package manager |
| **Scoop**      | Developer-focused CLI tools          |
| **Chocolatey** | Community-maintained packages        |

### Applications

Applications are defined in CSV files and **filtered by machine type**:

| File                 | Manager    | Format                                         |
| -------------------- | ---------- | ---------------------------------------------- |
| `WinGetApps.csv`     | WinGet     | `App,Version,Scope,Interactive,Source,Machine` |
| `ScoopApps.csv`      | Scoop      | `App,Version,Global,Machine`                   |
| `ChocolateyApps.csv` | Chocolatey | `App,Version,Params,Force,Machine`             |

The committed CSVs hold only the software WinuX itself needs. **Your own apps go in a sibling
`<name>.local.csv`**, which is layered over the committed list at read time and is gitignored - so
you never edit a tracked file and upstream pulls never conflict on an app choice. See
[Software List: Machine-Local Overlay](../reference/software-list.md#machine-local-overlay).

**Machine column values:**

The values are not a fixed set - each row is matched against the machine types you define in
`Configuration.psd1` (`HostnameToMachineType` / `ValidMachineTypes`). Only `All` is special, and
`/` combines several types:

- `All` - install on every machine
- `Test` - install only on machines that resolve to your `Test` type
- `PC/Laptop` - install on your `PC` and `Laptop` types, and nothing else

See [Software List](../reference/software-list.md) for all installed applications.

## Symbolic Links Created

The base configuration ships only the framework links - what persists WinuX into every new shell
and what the window layouts need:

| Application        | Source (WinuX)                                        | Target (System)                     |
| ------------------ | ----------------------------------------------------- | ----------------------------------- |
| PowerShell Profile | `Windows\PowerShell\Microsoft.PowerShell_profile.ps1` | Documents\PowerShell                |
| PowerShell Config  | `Windows\PowerShell\Configuration.psd1`               | Documents\PowerShell                |
| FancyZones         | `Windows\FancyZones\*.json` (three files)             | PowerToys FancyZones settings       |

Everything else (Git, FastFetch, Oh-My-Posh, Windows Terminal, LazyGit, LazyDocker, ...) ships as
commented examples in the `SymbolicLinks` section - copy the ones you want into
`Configuration.local.psd1`.

### What happens to a file already sitting at a link path

Two of the framework links land on paths a machine may well already be using: the PowerShell 7
profile, and the PowerToys FancyZones files (the same bootstrap installs PowerToys, so a machine
that already ran it has them).

Nothing is thrown away. Before a link replaces a **real** file or directory, WinuX copies it to
the unified backup sink:

```
<repo>\Backups\Windows\SymbolicLinks\<entry key>\<yyyy-MM-dd_HH-mm-ss>\
```

One folder per link entry, one timestamped folder per replacement, so every version ever displaced
sits side by side with the newest last. For example, a profile replaced by the `PowerShell.Profile`
entry lands in `Backups\Windows\SymbolicLinks\PowerShell.Profile\2026-08-24_18-30-00\`.

`Backups/` is gitignored (only a `.gitkeep` is tracked): the copies hold your own data and possibly
secrets, so they stay on your machine and are never committed. The sink is bounded by configurable
retention that never deletes the newest backup of anything - the [Backups](../reference/backups.md)
reference covers the full policy and the restore recipes.

Two details worth knowing:

- If the backup **cannot** be written, the link is skipped and the existing file is left alone. A
  file that could not be saved is never removed.
- An existing **symlink** is replaced without a backup. It carries no content of its own, so
  archiving it would just deposit a copy of WinuX's own link on every re-run.

WSL links behave the same way: a real file inside the distribution is copied out to the same
Windows-side folder before it is replaced, which matters most for files that only ever existed in
the distro (a shell profile, an SSH config) and so have no Windows copy to fall back on.

## Logging

All output is logged to Desktop:

```
BootstrapLog_2026-01-21_14-30-25.log
```

Review this file if any step fails.

## Handling Errors

### Package Installation Fails

```powershell
# Retry specific package manager
Install-WingetApps
Install-ScoopApps
Install-ChocolateyApps
```

### Symlink Creation Fails

Ensure Developer Mode is enabled:

```powershell
Enable-DeveloperMode
```

Then retry:

```powershell
SymbolicLinkMaker
```

### WSL Issues

WSL provisioning is optional and config-gated: `BootstrapConfig.Steps.WSL` in `Configuration.psd1`
is a plain boolean or a per-machine-type hashtable with a `Default` fallback (absent => `$true`).
Even with the step on, `Configure-WSL`, `Initialize-WSLEnvironment`, and `Configure-WSLSSH`
no-op until `DefaultWSLDistribution` is set (the base ships it empty - opt in via
`Configuration.local.psd1`, e.g. `"Ubuntu"`), and `SymbolicLinkMaker` skips WSL symlinks whenever
no distribution is present. Setting `DefaultWSLUsername` alongside it makes the first-install
account setup non-interactive (only the sudo password is asked, at the start of the run).

```powershell
# Check WSL status
wsl --status

# Redo the whole WSL setup from scratch (unregisters the distribution - deletes its data! -
# reinstalls, recreates the user, and re-runs the environment and SSH steps)
Configure-WSL -Force
```

## Next Steps

After the restart:

1. Open a new PowerShell 7 window (`pwsh`). Windows Terminal's default profile is still Windows PowerShell 5.1 until you link the Terminal settings or pick PowerShell 7 as its default profile
2. You should see the WinuX startup output; the Oh My Posh prompt appears once Oh My Posh is opted in (`JanDeDobbeleer.OhMyPosh` in `WinGetApps.local.csv` and the `OhMyPosh` symlink)
3. Run `List-Functions` to see all available commands
4. Continue to [Subsequent Runs](subsequent-runs.md)
5. Explore the [Configuration](../configuration/overview.md) to customize