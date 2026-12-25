# Bootstrap Module

The Bootstrap module is the **heart of WinuX** - it orchestrates the entire system setup process, manages PowerShell profile initialization, and handles the two-stage bootstrap architecture.

## [Bootstrap](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Bootstrap.ps1)

- **Description:** The main orchestration function and heart of WinuX. Provisions a complete machine - installs software, configures Windows, and creates symlinks - by running all setup steps in a fixed order. Requires administrator privileges and an active internet connection, and is safe to re-run since every installation and configuration step is idempotent.
- **Parameters:** -RepoRoot, -WithInitialSetup, -Skip, -Include
- **Usage:** `Bootstrap`, `Bootstrap -WithInitialSetup`, `Bootstrap -RepoRoot "<DevRoot>\WinuX"`, `Bootstrap -Skip WSL`

Transforms a fresh Windows installation into a fully configured development environment. The `-WithInitialSetup` switch adds first-time-only steps - [Initialize-Configuration](#initialize-configuration) (captures the Git identity and paths into `Configuration.local.psd1` from the `WINUX_*` environment variables or a prompt, then reloads the configuration), machine rename, Windows activation and Win11Debloat - and should be omitted on subsequent runs. If `-RepoRoot` is not supplied it defaults to `$global:MachineSpecificPaths.Projects.Self.Root`. Logging runs via `Start-Logging` / `Stop-Logging` for the duration of the run.

Every step is individually toggleable via `BootstrapConfig.Steps`, resolved once per run by [Resolve-BootstrapSteps](#resolve-bootstrapsteps); `-Skip`/`-Include` override the config per invocation. Most steps also no-op on their own when their configuration section is empty, so an enabled step on the empty base config applies nothing. The opt-in steps that act the moment they run default off: `MicrosoftActivationScripts`, `Win11Debloat`, `RepositoryUpdate`, `DeveloperMode`, `ClassicContextMenu`, `NuGetConfig`, `NpmConfig`, `UpgradeAll`, `AiArtifacts`, `AiMarketplaces`, `AiMcpServers`, `AiProfileInit`, `ObsidianCli`, `VSCodeProfiles`, `LockedStartLayout`. Before any step, `Bootstrap` runs [Test-ConfigurationSchema](configuration.md#test-configurationschema), which reports missing keys and every deprecated configuration key or step name still in use.

The three package-manager steps are additionally gated by [Resolve-PackageManagers](#resolve-packagemanagers), called once per run: a manager is installed only when it is listed in `PackageManagers` **and** has at least one app for this machine type. The step toggle can therefore only turn a manager off - enabling `ScoopApps` does not install Scoop if `PackageManagers` omits it or its app list is empty. On the base configuration that means WinGet alone, because `ScoopApps.csv` and `ChocolateyApps.csv` ship empty.

Every question of the run is asked at the start by [Request-BootstrapAnswers](#request-bootstrapanswers), the restart at the end included, so the rest needs nobody at the keyboard. Still asked later, because another program asks: the menus of Microsoft Activation Scripts and of the `Debloat` option of Win11Debloat (both open right after the questions), an installer window, the sign-ins of `AiProfileInit`, a `PersonalSteps` `Command`, and the first-launch setup of a WSL distribution without `DefaultWSLUsername`.

After the package steps and again after the personal steps the session PATH is put in registry order ([Update-SessionPath](helper.md#update-sessionpath) `-RegistryOrder`), so the later steps find what was just installed and run the same copy of a program a new terminal would.

Execution sequence:

1. `Request-BootstrapAnswers` (with `-WithInitialSetup` right after `Initialize-Configuration`), then (`-WithInitialSetup` only) `Rename-Machine`, `Start-MicrosoftActivationScripts`, `Start-Win11Debloat` (the latter two opt-in via `Steps`)
2. Git identity guarantee (a missing global `user.name` / `user.email` is restored from `GitConfig`), then `Update-Repositories` - pulls the configured repositories (opt-in via `Steps.RepositoryUpdate`); which groups it pulls is governed by `BootstrapConfig.RepositoryUpdateScope`, and whether each repository's default branch is fast-forwarded too by `RepositoryUpdate.IncludeDefaultBranch`. It runs with `-Quiet`: one line per repository and a totals line, while a repository that is cloned still shows what git prints
3. Execution policy, Developer Mode, classic context menu, power plan, power button actions
4. System theme, keyboard layouts, locale, display language (from `DefaultKeyboardLayoutSet`, `DefaultLocale`, `DefaultDisplayLanguage`; the keyboard step is the one language list write, so it runs first), the sign-in screen copy of the language settings (opt-in via `Steps.SystemLanguageSettings`, [Copy-LanguageSettingsToSystem](system.md#copy-languagesettingstosystem)), then a summary of the language settings
5. Nerd Font (`DefaultNerdFont`), PowerShell modules, special folder redirections, then an Explorer restart
6. WSL configuration
7. WinGet, Scoop, and Chocolatey - install each manager in play then its apps from CSVs
8. Upgrade all packages (opt-in via `Steps.UpgradeAll`), fork-defined personal steps (BootstrapConfig.PersonalSteps, each entry optionally machine-gated like the app CSVs' `Machine` column), .NET EF CLI. The results of steps 7 and 8 are collected and shown once, as a [package summary](system.md#show-packagesummary) at the end of the run
9. Environment variables, Conda environments, NuGet config, taskbar pins, then `Set-TaskbarSettings` and `Set-VisualEffects` (no step toggle - both no-op until their configuration sections are set)
10. WSL environment initialization, symbolic links, the scheduled tasks of the configured startup tasks (step `StartupTasks`, on by default, runs [Set-StartupTasks](#set-startuptasks); registers nothing while `Startup.Tasks` is empty), the login items (step `LoginItems`, on by default, runs [Set-LoginItems](#set-loginitems); adds nothing while `LoginItems` is empty), AI artifacts - skills, mods, rules, prompts and agents, on Windows and in WSL (opt-in via `Steps.AiArtifacts`, runs [Deploy-AiArtifacts](ai.md#deploy-aiartifacts)), Claude Code plugin marketplaces and their plugins (opt-in via `Steps.AiMarketplaces`, runs [Deploy-AiMarketplaces](ai.md#deploy-aimarketplaces)), the MCP servers of Claude Code and Codex (opt-in via `Steps.AiMcpServers`, runs [Deploy-AiMcpServers](ai.md#deploy-aimcpservers)), the AI profile's one-time sign-ins (opt-in via `Steps.AiProfileInit`, runs [Initialize-AiProfile](ai.md#initialize-aiprofile) when a profile is active; it waits at the terminal, so with the step off a run stays unattended and only names the function), Obsidian CLI flag (opt-in via `Steps.ObsidianCli`, runs [Enable-ObsidianCli](application.md#enable-obsidiancli) with `-CreateIfMissing`), VS Code profiles (opt-in via `Steps.VSCodeProfiles`, runs [Deploy-VSCodeProfiles](application.md#deploy-vscodeprofiles)), WSL SSH setup
11. Lock taskbar layout, restart Explorer, the package summary, the apps to install by hand that are missing ([Show-ManualApps](application.md#show-manualapps); nothing while `ManualApps` is empty), restart machine

| Parameter           | Type     | Required | Description                                                                                                                  |
| ------------------- | -------- | -------- | ---------------------------------------------------------------------------------------------------------------------------- |
| `-RepoRoot`         | String   | No       | Absolute path to the WinuX repository root. Auto-detected from `$global:MachineSpecificPaths.Projects.Self.Root` if omitted. |
| `-WithInitialSetup` | Switch   | No       | Includes first-time-only steps: machine rename, Windows activation, and Win11Debloat. Omit on subsequent runs.               |
| `-Skip`             | String[] | No       | Step names forced off for this run, overriding `BootstrapConfig.Steps`. See `Resolve-BootstrapSteps` for the step list.      |
| `-Include`          | String[] | No       | Step names forced on for this run, overriding `BootstrapConfig.Steps`.                                                       |

```powershell
# Re-provision the machine (safe for repeated use after initial setup)
Bootstrap

# First-time provisioning on a new machine
Bootstrap -WithInitialSetup

# Provision using an explicit dotfiles repository path
Bootstrap -RepoRoot "<DevRoot>\WinuX"

# Re-provision without touching WSL
Bootstrap -Skip WSL

# Force a config-disabled or default-off step on for one run
Bootstrap -Include UpgradeAll
```

## [DetermineMachineType](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/DetermineMachineType.ps1)

- **Description:** Resolves the current machine type from the Windows hostname, or interactively if the hostname is not mapped. Looks up `$env:COMPUTERNAME` in the `HostnameToMachineType` table in `Configuration.psd1`; if unmapped, prompts the user to select from `ValidMachineTypes` (PC, Laptop, Work, Test). Sets `$global:MachineType` and returns it, short-circuiting immediately if it is already set and valid.
- **Usage:** `DetermineMachineType`

Determines the machine type from the Windows hostname. The lookup runs against `HostnameToMachineType` in `Configuration.psd1`; when the hostname is not found, it displays the available types and **prompts the user interactively** until a valid selection is made, then stores the result in `$global:MachineType`. If `$global:MachineType` is already set to a valid value, it is returned without prompting; if it is set but invalid, the stale value is discarded and resolution proceeds normally.

```
$env:COMPUTERNAME → HostnameToMachineType lookup → MachineType
"MyMachine"       → HostnameToMachineType["MyMachine"] → "PC"
"Unknown"         → Not found → Interactive prompt → User selects type
```

```powershell
# Resolve and return the machine type (e.g. "PC" or "Laptop");
# prompts interactively only when the hostname is not in HostnameToMachineType
DetermineMachineType
```

Relevant `Configuration.psd1` keys:

| Key                     | Description                                                                                                   |
| ----------------------- | ------------------------------------------------------------------------------------------------------------- |
| `ValidMachineTypes`     | Allowed machine types (e.g. `@("PC", "Laptop", "Work", "Test")`); selections are validated against this list. |
| `HostnameToMachineType` | Maps a hostname to a machine type for automatic resolution.                                                   |

> Note: `DetermineMachineType` does **not** fall back to `DefaultMachineType`; it prompts the user instead. `DefaultMachineType` is only used by `Load-PathConfiguration` for silent profile loading, so shell startup never blocks on input.

## [Expand-ConfigPaths](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Expand-ConfigPaths.ps1)

- **Description:** Expands placeholder tokens (`{Dev}`, `{User}`, `{MachineType}`, `{RepoRoot}`, `{AppData}`) in configuration paths with their actual values based on machine type and base paths, then applies machine-specific overrides. Lives in the Bootstrap module (imported eagerly at startup) so `Load-PathConfiguration` can expand paths without autoloading the larger Helper module.
- **Parameters:** -Configuration, -MachineType, -RepoRoot
- **Usage:** `Expand-ConfigPaths -Configuration $Configuration -MachineType "PC"`

Reads `PathTemplates` and `BasePaths` from the full `Configuration.psd1` hashtable and delegates the recursive token substitution to `Expand-Hashtable`, using the selected machine type's `Dev` and `User` base paths. If `MachineType` is not present in `BasePaths`, it warns and falls back to `Test`. After expansion, any entries in `Configuration.MachineOverrides[MachineType]` are merged into the result via `Merge-Hashtable`.

| Token           | Meaning                                                       |
| --------------- | ------------------------------------------------------------- |
| `{Dev}`         | Development directory for the machine type (e.g. `<DevRoot>`) |
| `{User}`        | User-specific directory (e.g. `C:\Users\<User>`)              |
| `{MachineType}` | The current machine type (PC, Laptop, Work, Test)             |
| `{RepoRoot}`    | Root of the WinuX repository                                  |
| `{AppData}`     | User AppData directory                                        |

| Parameter        | Description                                                                                                                          |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| `-Configuration` | The full `Configuration.psd1` hashtable.                                                                                             |
| `-MachineType`   | The machine type (PC, Laptop, Work, Test) used to select base paths and overrides. Falls back to `Test` if not found in `BasePaths`. |
| `-RepoRoot`      | Optional explicit repository root for the `{RepoRoot}` token; passed in by `Load-PathConfiguration` from the self-located root.      |

```powershell
# Expand all placeholder paths for the PC machine type
$paths = Expand-ConfigPaths -Configuration $Configuration -MachineType "PC"
```

**See also:** [Expand-Hashtable](#expand-hashtable), [Merge-Hashtable](#merge-hashtable)

## [Expand-Hashtable](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Expand-Hashtable.ps1)

- **Description:** Recursively walks a hashtable (or nested array, list, or string) and replaces placeholder tokens with actual values: `{Dev}` -> development path, `{User}` -> user path, `{MachineType}` -> machine type name, `{RepoRoot}` -> WinuX repository root, and `{AppData}` / `%APPDATA%` / `%ALLUSERSPROFILE%` / `%LOCALAPPDATA%` -> their environment paths. Also converts Windows paths to WSL `/mnt/...` paths when the original string contains forward slashes. Non-placeholder tokens pass through unchanged. Used internally by `Expand-ConfigPaths`; rarely called directly.
- **Parameters:** -Source, -DevPath, -UserPath, -MachineTypeName, -RepoRoot
- **Usage:** `Expand-Hashtable -Source $config -DevPath "<DevRoot>" -UserPath "C:\Users\<User>" -MachineTypeName "MyMachine"`

Recurses into nested hashtables and `IList` collections, expanding every string value it encounters while preserving structure and null entries. Pass `-RepoRoot` to expand `{RepoRoot}`: without it the function falls back to `Source.Projects.Self.Root` (with `{Dev}` resolved first), but that key ships as `{RepoRoot}` itself, so on the shipped configuration the fallback resolves nothing and `{RepoRoot}` tokens are left untouched. When a source string contains a forward slash and expands to a Windows drive path, it is rewritten to the equivalent WSL mount path (for example `C:\foo` becomes `/mnt/c/foo`).

| Parameter          | Description                                                                                   |
| ------------------ | --------------------------------------------------------------------------------------------- |
| `-Source`          | The hashtable, array/list, string, or value to expand. May be deeply nested. (Mandatory)      |
| `-DevPath`         | Development directory path substituted for `{Dev}`. (Mandatory)                               |
| `-UserPath`        | User directory path substituted for `{User}`. (Mandatory)                                     |
| `-MachineTypeName` | Machine type name substituted for `{MachineType}`. (Mandatory)                                |
| `-RepoRoot`        | WinuX root for `{RepoRoot}`. Without it `{RepoRoot}` tokens stay unexpanded (see above).      |

```powershell
# Expand all placeholder tokens in a config hashtable
$expanded = Expand-Hashtable -Source $config -DevPath "<DevRoot>" -UserPath "C:\Users\<User>" -MachineTypeName "MyMachine"
```

## [Import-AppCsv](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Import-AppCsv.ps1)

- **Description:** The single read path for the three app lists. Parses the committed CSV named by `BootstrapConfig.DataFiles`, layers the sibling machine-local `<name>.local.csv` over it when one exists, and returns the combined active rows. It is for app lists exactly what `Configuration.local.psd1` is for settings: the committed CSV stays the shipped baseline upstream can keep improving, everything a person chose for this machine lives in the overlay beside it, so a fork never has to edit a tracked CSV and pulling upstream never conflicts on one.
- **Parameters:** -DataFileKey, -RepoRoot
- **Usage:** `Import-AppCsv -DataFileKey WinGetApps`, `Import-AppCsv -DataFileKey ScoopApps | Where-Object { $_.Global -eq 'true' }`

Called by `Install-WinGetApps`, `Install-ScoopApps`, `Install-ChocolateyApps` and `Get-PinnedApps` in place of a plain `Import-Csv`, so every reader sees the same effective list and the comment-and-blank-row filtering each of them used to do individually now lives in one place.

Layering rules:

| Overlay row                        | Effect                                                                                                                                                        |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `App` matches a base row           | **Replaces** that row in place, which is what lets the overlay pin a version, change the install scope, or re-target a machine without touching the base.      |
| `App` is new                       | **Added**, after the committed rows.                                                                                                                          |
| `App` is `-<id>`                   | **Removes** the matching base row. Without this there would be no way to opt out of a shipped app, since a layer that can only add or replace cannot subtract. |
| `App` starts with `#`, or is blank | Dropped, in the committed file and the overlay alike.                                                                                                          |

Matching is **case-insensitive**, because package ids are. Row order is base-first, then overlay-only additions, so the shipped install order is preserved and this machine's own apps follow it. A row whose `App` still carries the `-` marker is never returned - the marker is an instruction, not a package id. When an overlay both removes and replaces the same `App`, the **removal wins**, whichever order the two rows appear in.

A missing overlay is the normal case and is **not** an error; most machines never write one. A missing **base** file is an error, since it is a tracked file the repository is supposed to ship.

| Parameter      | Type   | Required | Description                                                                                                                                                                                                       |
| -------------- | ------ | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-DataFileKey` | String | Yes      | Which list to read: `WinGetApps`, `ScoopApps` or `ChocolateyApps`. Resolved through `BootstrapConfig.DataFiles`, so the location stays configuration-driven. Anything outside that set is rejected by `ValidateSet`. |
| `-RepoRoot`    | String | No       | Repository root the relative data-file path is resolved against. Defaults to `$global:MachineSpecificPaths.Projects.Self.Root`.                                                                                     |

```powershell
# The active WinGet rows, with any machine-local overlay applied
Import-AppCsv -DataFileKey WinGetApps

# Filter the combined list exactly as a plain Import-Csv result would be filtered
Import-AppCsv -DataFileKey ScoopApps | Where-Object { $_.Global -eq 'true' }
```

> [!IMPORTANT]
> The column header must be **line 1** of the committed file and of the overlay, with any commentary after it. `Import-Csv` takes line 1 as the header unconditionally, so a leading comment line becomes the header and every real row then parses under a bogus column name with an empty `App` - which this function's own blank-`App` filter would then silently discard.

This function only reads. [Save-AppCsvOverlay](configuration.md#save-appcsvoverlay) writes the overlay, and the committed CSV is never modified by either.

**See also:** [Save-AppCsvOverlay](configuration.md#save-appcsvoverlay), [Software List: Machine-Local Overlay](../reference/software-list.md#machine-local-overlay), [Test-MachineTypeScope](#test-machinetypescope), [Fork Model](../contributing/fork-model.md)

## [Initialize-Configuration](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Initialize-Configuration.ps1)

- **Description:** First-run writer that captures your personal identity and paths into a sibling `Configuration.local.psd1` override - never into the committed `Configuration.psd1`. WinuX ships a generic base config (blank Git identity, placeholder paths) and commits no personal data; this function writes only the keys that differ - `GitConfig.UserName`/`UserEmail`, the `BasePaths.<MachineType>` `{Dev}`/`{User}` roots, and this machine's `HostnameToMachineType` entry - which `Load-PathConfiguration` deep-merges over the base at load time. Because the base file is never edited, pulling upstream updates into a fork never conflicts on configuration. Validates that the generated override parses before writing. **An existing override is never replaced**: if `Configuration.local.psd1` is there at all, the function logs that it is leaving it alone and returns, whatever the file contains. Existence alone is the guard, deliberately not "exists and parses and carries an identity" - that older test let a file which was mid-edit, identity-less, or committed by a fork be regenerated down to the three keys below, silently discarding every other key it held. `-Force` still rewrites, but first copies the current file into the unified backup sink (`Backups\Windows\Config\Configuration.local\<timestamp>\`, via [`Backup-RepositoryItem`](helper.md#backup-repositoryitem)) and aborts without writing if that copy fails.
- **Parameters:** -Owner, -GitName, -GitEmail, -DevPath, -MachineType, -ConfigPath, -LocalConfigPath, -BackupRoot, -Force, -WhatIf
- **Usage:** `Initialize-Configuration`, `Initialize-Configuration -GitName "Jane Doe" -GitEmail "jane@example.com" -DevPath "D:\Dev"`

Run once after cloning to make WinuX yours. Any value not passed as a parameter is requested interactively; in a non-interactive session missing values fall back to sensible defaults (your `%USERNAME%`, `%USERPROFILE%\Development\GitHub`) instead of prompting, so automated runs never block. The override file is gitignored by WinuX - keep it on your machine or in your own fork; your Git email never lands in the WinuX repository. See the [Fork Model](../contributing/fork-model.md) for how this override keeps a personal fork conflict-free.

| Parameter          | Type   | Required | Description                                                                            |
| ------------------ | ------ | -------- | -------------------------------------------------------------------------------------- |
| `-Owner`           | String | No       | Your GitHub username/owner; defaults the Git name and informs the prompts.             |
| `-GitName`         | String | No       | Git `user.name` written into `GitConfig.UserName`.                                     |
| `-GitEmail`        | String | No       | Git `user.email` written into `GitConfig.UserEmail` (local override only).             |
| `-DevPath`         | String | No       | Development root for the `{Dev}` placeholder (e.g. `C:\Users\You\Development\GitHub`). |
| `-MachineType`     | String | No       | Machine type to map this hostname to and set `BasePaths` for. Defaults to `Test`.      |
| `-ConfigPath`      | String | No       | Path to the base `Configuration.psd1`; used only to locate the override beside it.     |
| `-LocalConfigPath` | String | No       | Path to the override file to write. Defaults to `Configuration.local.psd1` beside it.  |
| `-BackupRoot`      | String | No       | Backup sink root for the `-Force` backup. Defaults to `<Repo>\Backups\Windows`.        |
| `-Force`           | Switch | No       | Rewrite the override even though it already exists, after backing it up first.         |

```powershell
# Interactive first run: prompts for owner, Git name/email, and dev path
Initialize-Configuration

# Non-interactive: supply everything up front (nothing is prompted)
Initialize-Configuration -GitName "Jane Doe" -GitEmail "jane@example.com" -DevPath "D:\Dev"
```

## [Install-Bootstrap](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Install-Bootstrap.ps1)

- **Description:** The self-contained Stage 1 first-run script. Ensures PowerShell 7 is installed (relaunching as Administrator if needed; a missing one is installed at the exact version the committed `WinGetApps.csv` pins, the script's `$PinnedPowerShellVersion`, so the app list never adds a second install), installs and configures Git, clones the WinuX repository for the specified branch (on a re-run, where the clone already exists, it only fast-forwards it with `git fetch` and `git merge --ff-only --no-overwrite-ignore @{upstream}`, which refuses rather than touch local changes or overwrite an ignored local file, and leaves the clone as it is with a warning), resolves your Git identity from the cloned configuration, then imports the full Bootstrap module and hands off to `Bootstrap -WithInitialSetup`.
- **Parameters:** -Branch, -Token
- **Usage:** `Install-Bootstrap`, `Install-Bootstrap -Branch master`, `irm '.../Install-Bootstrap.ps1' -Headers @{ Authorization = "Bearer $Pat" } | iex`

`Install-Bootstrap` is the entry point of WinuX's two-stage bootstrap, downloaded and piped to `Invoke-Expression` via a one-liner on a fresh machine. It solves the chicken-and-egg problem where no modules yet exist by inlining the essential helper functions (`Loading-Spinner`, `Install-Git`, `Initialize-Repository`, and others) it needs to get the system to a usable state. The script ensures PowerShell 7 is present, relaunching itself elevated in `pwsh` and carrying the GitHub token across the relaunch when started under Windows PowerShell. It installs and configures Git, clones the WinuX repository (checking out `-Branch` if it differs from `master`), resolves your Git identity from the clone's committed configuration (falling back to `WINUX_GIT_*`, the existing global git config, or a prompt), imports the full Bootstrap module from the clone, and finally invokes `Bootstrap -RepoRoot <clone> -WithInitialSetup` to enter Stage 2.

| Parameter | Type         | Description                                                                                                                                       |
| --------- | ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Branch` | String       | Branch to clone and check out. Defaults to `master`. Populated from `$env:WINUX_BRANCH` by the trailing invocation when set.                      |
| `-Token`  | SecureString | GitHub Personal Access Token used to authenticate the clone of the private repository. Cached into `$global:GithubPat` for the elevated relaunch. |

```powershell
# Public repo: no token needed
irm 'https://raw.githubusercontent.com/IvanPavlak/WinuX/master/Windows/PowerShell/Modules/Bootstrap/Install-Bootstrap.ps1' | iex

# Private repo: pass a PAT as a Bearer header (fetches the script and clones)
$Headers = @{ Authorization = "Bearer $Pat" }
irm 'https://raw.githubusercontent.com/<owner>/<repo>/master/Windows/PowerShell/Modules/Bootstrap/Install-Bootstrap.ps1' -Headers $Headers | iex

# Bootstrap from a non-default branch (set before downloading the script)
$env:WINUX_BRANCH = 'OtherBranch'
```

**See also:** [Getting Started: First Run](../getting-started/first-run.md), [Getting Started: Installation](../getting-started/installation.md)

## [Install-WinGetPackageManager](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Install-WinGetPackageManager.ps1)

- **Description:** Installs the WinGet package manager if it is not already present. Checks whether the `winget` command is available; if so, reports the current version and returns. Otherwise it installs the community `winget-install` script from the PowerShell Gallery via `Install-Script` and runs it to provision WinGet. Requires administrator privileges (checked up front via `Test-AdminPrivileges`).
- **Usage:** `Install-WinGetPackageManager`

Invoked automatically by Bootstrap as the first of the package-manager setup steps, when WinGet is in play ([Resolve-PackageManagers](#resolve-packagemanagers)) and `Steps.WinGetApps` is on.

```powershell
# Install WinGet, or report that it is already installed
Install-WinGetPackageManager
```

## [Invoke-PersonalStepCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Invoke-PersonalStepCommand.ps1)

- **Description:** Runs one external program or script of a `BootstrapConfig.PersonalSteps` `Command` entry, waits for it and returns its exit code as the only pipeline output. A `.ps1` runs in a child `pwsh -NoProfile -File` (the one in `$PSHOME`), so it cannot change the calling session; a `.exe`, `.cmd` or `.bat` starts directly; any other file type is refused with an error and exit code 1. Each argument is passed as one argument (quoted when it holds a space or a double quote). What the program prints, errors included, is shown line by line through [Invoke-LoggedCommand](logging.md#invoke-loggedcommand), so the Bootstrap log has it too; the program may leave out colour and progress, and a question it asks can stay hidden. `-Interactive` gives it the current console instead, and the log then has none of its output. Only the program itself is waited for, not an app it leaves running (without `-Interactive`, that app loses its output pipe once the program has exited). Called by `Invoke-PersonalSteps`, which validates and expands the entry first.
- **Parameters:** -Path, -Arguments, -WorkingDirectory, -Interactive
- **Usage:** `Invoke-PersonalStepCommand -Path "C:\Dev\MyRepo\install.ps1" -Arguments "deploy" -WorkingDirectory "C:\Dev\MyRepo"`

**See also:** [Invoke-PersonalSteps](#invoke-personalsteps), [Invoke-LoggedCommand](logging.md#invoke-loggedcommand)

## [Invoke-PersonalSteps](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Invoke-PersonalSteps.ps1)

- **Description:** Runs the fork-defined personal install steps from `BootstrapConfig.PersonalSteps`. Each entry is a plain function name (runs on every machine type), `@{ Function = "Name"; Machine = "PC/Laptop" }`, or an external program or script `@{ Command = "{Dev}\MyRepo\install.ps1"; Arguments = @("deploy"); Machine = "All"; Elevation = "Administrator" }` run through `Invoke-PersonalStepCommand`. `Machine` gates an entry per machine type exactly like the app CSVs' `Machine` column, with scope tokens validated via `Test-MachineTypeScope`; out-of-scope entries are skipped silently. Placeholders and `%VARIABLES%` are expanded in `Command` and `Arguments`; a path must be absolute after expansion and exist, and runs in its own folder; a bare name is looked up on `PATH`. `Elevation = "Administrator"` (only on `Command` entries) is announced before the entry runs. A `Command`'s output is kept in the Bootstrap log; `Interactive = $true` (only on `Command` entries) gives the program the console itself, for one that asks something, draws a menu or prints what must not be logged. Entries with neither `Function` nor `Command`, and functions or bare names that do not resolve, are skipped with a warning. An invalid entry (unknown key, both `Function` and `Command`, `Arguments`, `Elevation` or `Interactive` on a function, another `Elevation` value, an `Interactive` that is not a boolean), a missing or relative path, a non-zero exit code and a function that throws are logged as errors and fail that entry without stopping the others; the failed entry names are the function's only pipeline output, and `Bootstrap` reports them at the end instead of success. Step output goes to the console and the Bootstrap log, never to the pipeline. When nothing applies - the list is empty (the base config ships it empty) or every entry is gated to other machine types - it reports so with a warning naming the current machine type. Requires administrator privileges (asserted up front via `Test-AdminPrivileges`, so a non-elevated run fails fast instead of mid-step). Called automatically by `Bootstrap` right after `Upgrade-All`.
- **Parameters:** -Answers (what [Request-BootstrapAnswers](#request-bootstrapanswers) returned; a `Function` entry found in it runs with those parameters)
- **Usage:** `Invoke-PersonalSteps`

```powershell
# Run every configured personal step applicable to the current machine type
Invoke-PersonalSteps

# Keep the names of the entries that failed
$failed = @(Invoke-PersonalSteps)
```

**See also:** [Invoke-PersonalStepCommand](#invoke-personalstepcommand), [Test-MachineTypeScope](#test-machinetypescope)

## [Load-PathConfiguration](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Load-PathConfiguration.ps1)

- **Description:** Loads `Configuration.psd1`, detects the machine type, expands path placeholders, and registers the custom Modules directory for autoload. Called automatically by the PowerShell profile on every shell start and by Bootstrap during provisioning; not intended for direct invocation in normal use. `Configuration.local.psd1` is merged over the base through `Merge-Hashtable`, except `WorkspaceTemplates`, which merges template by template: a local template replaces the base template of the same name whole (a deep merge would keep the base template's `Variables` under a local `Actions` list). Right after the merge, [Expand-MenuGroups](helper.md#expand-menugroups) takes the workspaces out of their groups (the menu reads the groups from the runtime key `MenuGroups`), and [Expand-WorkspaceTemplates](helper.md#expand-workspacetemplates) then turns every templated `WorkspaceActions` entry into a plain action list and substitutes `{Workspace}`. No reader of `WorkspaceActions` has to know about groups or templates. A broken group or template is never fatal to the load; the load warns (unless `-Quiet`) when a template is broken or the groups could not be flattened, and [Test-ConfigurationSchema](configuration.md#test-configurationschema) reports a repeated name.
- **Parameters:** -RepoRoot, -Configuration, -Quiet
- **Usage:** `Load-PathConfiguration -RepoRoot "C:\Users\<User>\Development\GitHub\WinuX"`, `Load-PathConfiguration -RepoRoot $path -Quiet`

This is the single function that brings the entire WinuX system online. It reads the provided `$Configuration` hashtable (or imports `Configuration.psd1` from disk via `Import-PowerShellDataFile` when omitted), looks up `$env:COMPUTERNAME` in the `HostnameToMachineType` mapping, and falls back **silently** to `DefaultMachineType` when the hostname is not mapped - so profile loading never blocks on user input. It expands environment variables such as `%USERPROFILE%` in the `BasePaths` values, ensures the `Modules\` folder is in `$env:PSModulePath` for first-use autoload (and `Modules\Custom` after it, for whole fork-owned modules), then expands the `Universal` section with `Expand-Hashtable` and resolves all placeholder paths via `Expand-ConfigPaths` (both are Bootstrap functions, so this no longer autoloads any other module). Returns `$true` on success and `$false` on failure.

On a successful load it sets three global variables:

- `$global:Configuration` - full configuration hashtable with `Universal` paths expanded
- `$global:MachineType` - detected machine type (PC, Laptop, Work, Test)
- `$global:MachineSpecificPaths` - all PathTemplate paths expanded for the current machine

| Parameter        | Type      | Required | Description                                                                                                                                                 |
| ---------------- | --------- | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-RepoRoot`      | String    | Yes      | Absolute path to the WinuX repository root. Used to locate `Windows\PowerShell\Configuration.psd1` and the `Modules\` folder.                               |
| `-Configuration` | Hashtable | No       | An already-parsed configuration hashtable. When provided, skips re-reading the file from disk (the profile uses this to avoid a second parse). |
| `-Quiet`         | Switch    | No       | Suppresses all console output. Used when loading configuration in background or startup contexts.                                                           |

```powershell
# Called automatically by the profile, but can be run manually
Load-PathConfiguration -RepoRoot "C:\Users\<User>\Development\GitHub\WinuX"

# Load silently, reusing an already-parsed configuration
Load-PathConfiguration -RepoRoot $path -Configuration $global:Configuration -Quiet

# Verify loaded configuration
$global:MachineType                              # e.g. "PC"
$global:MachineSpecificPaths.Projects.Self   # Expanded paths
```

**See also:** [DetermineMachineType](#determinemachinetype) (interactive machine-type prompt used during Bootstrap)

## [Merge-Hashtable](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Merge-Hashtable.ps1)

- **Description:** Recursively merges override values into a target hashtable (by reference). When both the target and override hold a hashtable for the same key, those nested hashtables are merged recursively; otherwise the override value replaces the target value. Used by `Load-PathConfiguration` to merge `Configuration.local.psd1` over the base configuration and by `Expand-ConfigPaths` to apply machine-specific configuration overrides.
- **Parameters:** -Target, -Overrides
- **Usage:** `Merge-Hashtable -Target $config -Overrides $overrides`

| Parameter    | Description                                                                           |
| ------------ | ------------------------------------------------------------------------------------- |
| `-Target`    | The target hashtable to modify (passed by reference and mutated in place). Mandatory. |
| `-Overrides` | The overrides hashtable whose values are merged into `-Target`. Mandatory.            |

```powershell
# Deep merge: nested hashtables are combined, scalar values are replaced
$config    = @{ Dev = "<DevRoot>"; Projects = @{ Path = "<DevRoot>\MyProject" } }
$overrides = @{ Projects = @{ Path = "C:\Users\<User>\MyProject" } }
Merge-Hashtable -Target $config -Overrides $overrides
# $config now has Dev = "<DevRoot>", Projects.Path = "C:\Users\<User>\MyProject" (deeply merged)
```

**See also:** [Expand-ConfigPaths](#expand-configpaths)

## [Request-BootstrapAnswers](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Request-BootstrapAnswers.ps1)

- **Description:** Asks every question a Bootstrap run needs, in one go, before the first long step, so the rest of the run can be left alone. It goes over the steps that may ask something and calls each one that is on with `-AskOnly`: the step decides whether its question is needed on this machine, asks it and returns the answer as a hashtable of its own parameters, which `Bootstrap` passes to the step when its turn comes. Returns a hashtable of function name to those parameters. When nobody can answer (`Test-InteractiveSession`) nothing is asked and the result is empty; a question that fails is a warning, and that step behaves as it does on its own.
- **Parameters:** -Steps (the map [Resolve-BootstrapSteps](#resolve-bootstrapsteps) returns), -WithInitialSetup (includes the first-time-only steps)
- **Usage:** `Request-BootstrapAnswers -Steps (Resolve-BootstrapSteps)`

| Step                         | Question                                                                                    |
| ---------------------------- | ------------------------------------------------------------------------------------------- |
| `RenameMachine`              | Whether to rename the machine, and the name (`-WithInitialSetup`)                           |
| `MicrosoftActivationScripts` | Whether to run them (`-WithInitialSetup`)                                                   |
| `Win11Debloat`               | Which option to run (`-WithInitialSetup`)                                                   |
| `WSL`                        | The password of the account, when the distribution is new and `DefaultWSLUsername` is set   |
| `PersonalSteps`              | Whatever a `Function` entry with an `-AskOnly` switch asks                                  |
| `CondaEnvironments`          | Whether to accept the Terms of Service, when a channel needs it or conda is not installed yet |
| `NuGetConfig`, `NpmConfig`   | The GitHub username and token, when the file is not configured yet; Enter skips the step    |
| (always)                     | Whether to restart when everything is done; after a failed personal step a Yes is asked again |

Passwords and tokens are held as secure strings and are never logged. To let a function of your own join in, give it an `-AskOnly` switch that asks, changes nothing and returns a hashtable of its other parameters (or nothing when it has no question). It should print nothing but the question, since its title and status come with the real run. List it in `BootstrapConfig.PersonalSteps`:

```powershell
function Install-MyTool {
    param([string]$Edition, [switch]$AskOnly)
    if ($AskOnly) { return @{ Edition = Custom-ReadHost "Which edition? " } }
    # ... the installation, using $Edition
}
```

**See also:** [Bootstrap](#bootstrap), [Invoke-PersonalSteps](#invoke-personalsteps)

## [Resolve-BootstrapSteps](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Resolve-BootstrapSteps.ps1)

- **Description:** Resolves which Bootstrap provisioning steps should run, in a single pass. A thin wrapper over the Helper module's generic [Resolve-Steps](helper.md#resolve-steps): per step, `-Skip` beats `-Include` beats config (`BootstrapConfig.Steps.<Name>` in `$global:Configuration` - a plain boolean, or a per-machine-type hashtable with a `Default` fallback) beats the built-in defaults. Returns an ordered hashtable of step name → boolean, in Bootstrap execution order. `Bootstrap` calls this exactly once per invocation; the only side effect is a warning per step that appears in both `-Skip` and `-Include` (the step is skipped), so it is also safe to call ad hoc to inspect what a Bootstrap invocation would do with the current config.
- **Parameters:** -Skip (step names forced off), -Include (step names forced on)
- **Usage:** `Resolve-BootstrapSteps`, `Resolve-BootstrapSteps -Skip WSL`, `Resolve-BootstrapSteps -Include UpgradeAll`

Step names, in execution order: `RenameMachine`, `MicrosoftActivationScripts`, `Win11Debloat` (these three only run with `-WithInitialSetup`), `RepositoryUpdate`, `ExecutionPolicy`, `DeveloperMode`, `ClassicContextMenu`, `PowerPlan`, `PowerButtonActions`, `AutoLock`, `WindowsUpdate`, `SystemTheme`, `KeyboardLayouts`, `Locale`, `DisplayLanguage`, `SystemLanguageSettings`, `NerdFont`, `PowerShellModules`, `SpecialFolders`, `WSL`, `WinGetApps`, `ScoopApps`, `ChocolateyApps`, `UpgradeAll`, `DotnetEf`, `EnvironmentVariables`, `CondaEnvironments`, `NuGetConfig`, `NpmConfig`, `Taskbar`, `SymbolicLinks`, `StartupTasks`, `LoginItems`, `AiArtifacts`, `AiMarketplaces`, `AiMcpServers`, `AiProfileInit`, `ObsidianCli`, `VSCodeProfiles`, `LockedStartLayout`.

Most steps default **on**, because their functions no-op when their configuration section is empty - an enabled step on the empty base config applies nothing. `StartupTasks` is one of them: it runs [Set-StartupTasks](#set-startuptasks), which registers the scheduled tasks behind the `SignIn`, `Unlock` and `Wake` startup tasks, and `Startup.Tasks` ships empty. So is `LoginItems`: it runs [Set-LoginItems](#set-loginitems), which adds the apps of `LoginItems` to the user's Run key, and that list ships empty. The opt-in exceptions default **off**, because they have no configuration to be empty and act the moment they run: `MicrosoftActivationScripts`, `Win11Debloat`, `DeveloperMode`, `ClassicContextMenu` (overrides Explorer's context menu classes for the current user through [Enable-ClassicContextMenu](system.md#enable-classiccontextmenu) and restarts Explorer, so right click opens the classic menu on Windows 11), `SystemLanguageSettings` (copies the user's display language, keyboards and formats to the sign-in screen and new users through [Copy-LanguageSettingsToSystem](system.md#copy-languagesettingstosystem), which needs administrator privileges), `NuGetConfig` (prompts for a GitHub PAT), `NpmConfig` (prompts for a GitHub PAT and writes it into the user npmrc through [Configure-NpmConfig](system.md#configure-npmconfig)), `UpgradeAll` (runs `winget upgrade --all` and its Scoop/Chocolatey equivalents, so it touches every package already on the machine, not only the ones WinuX installs), `AiArtifacts` (machine-global AI skills, mods, rules, prompts and agents linked into the apps `AiArtifacts.Deploy` names - see [AI Artifacts](../ai/artifacts.md)), `AiMarketplaces` (registers Claude Code plugin marketplaces in the user's Claude Code settings and installs their plugins through the CLI - see [AI Mods - Marketplaces](../ai/mods.md#marketplaces)), `AiMcpServers` (adds the MCP servers under `AiMcpServers` to Claude Code through its CLI and to Codex's `config.toml` - see [AI MCP Servers](../ai/mcp-servers.md)), `AiProfileInit` (walks the AI profile's one-time sign-ins through [Initialize-AiProfile](ai.md#initialize-aiprofile), which waits at the terminal for each login, so an unattended run leaves it off - see [AI Profiles](../ai/profiles.md#setting-up-a-machine)), `ObsidianCli` (writes `"cli": true` into Obsidian's per-machine `%APPDATA%\obsidian\obsidian.json` through `Enable-ObsidianCli -CreateIfMissing`, so `Open-Obsidian` can load workspaces on the machine - another application's settings file, hence opt-in), `VSCodeProfiles` (links VS Code profile files from the repository, registers missing profiles in VS Code's own state and installs extensions through [Deploy-VSCodeProfiles](application.md#deploy-vscodeprofiles)), `RepositoryUpdate` (clones and pulls every repository the machine's scope names, which reaches outside this repository the moment it runs) and `LockedStartLayout`. `RepositoryUpdate` decides **whether** the repository step runs; **which** groups it then pulls stays `BootstrapConfig.RepositoryUpdateScope`'s job, resolved by [`Resolve-RepositoryUpdateScope`](#resolve-repositoryupdatescope).

The `PromptForActivation` / `PromptForDebloat` keys are gone entirely - MAS and Win11Debloat no longer prompt on a vanilla install and are opted into via `Steps`.

| Parameter  | Type       | Default | Description                                                      |
| ---------- | ---------- | ------- | ----------------------------------------------------------------- |
| `-Skip`    | `string[]` | -       | Step names forced off for this invocation; wins over `-Include`. |
| `-Include` | `string[]` | -       | Step names forced on for this invocation, overriding config.     |

```powershell
# What would a parameterless Bootstrap do with the current config?
Resolve-BootstrapSteps

# Parameter override beats a config-disabled step
Resolve-BootstrapSteps -Include Win11Debloat
```

**See also:** [Bootstrap](#bootstrap), [Resolve-Steps](helper.md#resolve-steps), [Configuration Reference: BootstrapConfig](../configuration/configuration-reference.md#bootstrapconfig)

## [Resolve-PackageManagers](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Resolve-PackageManagers.ps1)

- **Description:** The single gate deciding which of WinGet, Scoop and Chocolatey WinuX installs and upgrades. Returns the managers in play, in canonical spelling and canonical order (WinGet, Scoop, Chocolatey - the order Bootstrap installs them in), so callers can switch on the returned strings directly. Consumed by [`Bootstrap`](#bootstrap) and [`Upgrade-All`](system.md#upgrade-all).
- **Parameters:** -PackageManager (explicit override), -MachineType
- **Usage:** `Resolve-PackageManagers`, `Resolve-PackageManagers -PackageManager "Chocolatey"`

A manager is in play when **both** conditions hold:

- It is listed in `PackageManagers` in `Configuration.psd1`. That list is the opt-in: a manager absent from it is never installed and never upgraded.
- Its effective app list holds at least one row applicable to this machine type. The list is read through [`Import-AppCsv`](#import-appcsv), so the machine-local `<name>.local.csv` overlay counts, and each row's `Machine` column is checked with [`Test-MachineTypeScope`](#test-machinetypescope), so a manager whose only apps target other machines counts as empty.

The second condition is what keeps a package manager off a machine that has no use for it. Installing one is not free - it is a download, a PATH entry and a shim directory that then sit there managing nothing - and the base Scoop and Chocolatey lists ship empty, so a vanilla bootstrap used to install two managers for zero apps. Deriving it from the data rather than from the list alone also means the two cannot drift: a fork that empties its Scoop overlay stops installing Scoop without having to remember to also edit `PackageManagers`.

Unknown entries are reported through `Write-LogError` with the valid values, the same way `Test-MachineTypeScope` reports a misspelled machine scope, so a typo like `"Chocolatley"` is surfaced instead of silently dropping a manager. An empty `PackageManagers` returns nothing with a warning.

| Parameter          | Type       | Default               | Description                                                                                                                                    |
| ------------------ | ---------- | --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `-PackageManager`  | `string[]` | -                     | Explicit manager(s) to use instead of resolving from configuration. Honoured as given - neither the opt-in list nor the empty-list check applies. Backs `Upgrade-All -PackageManager`. |
| `-MachineType`     | `string`   | `$global:MachineType` | Machine type the app lists are filtered against.                                                                                               |

```powershell
# What would Bootstrap install on this machine?
Resolve-PackageManagers

# Base configuration => WinGet alone (Scoop and Chocolatey ship empty lists)
```

**See also:** [Bootstrap](#bootstrap), [Import-AppCsv](#import-appcsv), [Test-MachineTypeScope](#test-machinetypescope), [Upgrade-All](system.md#upgrade-all), [Configuration Reference: PackageManagers](../configuration/configuration-reference.md#packagemanagers)

## [Resolve-RepositoryUpdateScope](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Resolve-RepositoryUpdateScope.ps1)

- **Description:** Resolves which repository groups Bootstrap updates on this machine, from `BootstrapConfig.RepositoryUpdateScope`. The machine type's own value wins, falling back to `Default`, falling back to `"All"` when the key is absent entirely - so a fork that configures nothing pulls every repository it defines. Returns `@{ All = <bool>; Groups = <string[]> }`, which [`Bootstrap`](#bootstrap) turns into `Update-Repositories -All -Quiet` or `Update-Repositories -Group <names> -Quiet`. `-Path` reads a scope of the same shape from another key, with the same fallbacks, for a fork that keeps one under its own key.
- **Parameters:** -Path
- **Usage:** `Resolve-RepositoryUpdateScope`, `Resolve-RepositoryUpdateScope -Path 'MyFork.RepositoryScope'`

The configured value is either `"All"` (matched case-insensitively) or one or more group names from `RepositoryGroups`, written either as a comma-separated string (`"Work, Private"`) or as an array (`@("Work", "Private")`). Names are trimmed and kept in the order given. `"All"` only means "every repository" when it stands alone, so a fork is free to define a group whose name happens to be `All` and list it alongside others. A value that names nothing at all is treated like the absent key.

Group names are deliberately **not** validated here - nothing in Bootstrap knows what groups a fork defines. An unknown name surfaces from [`Update-Repositories -Group`](git.md#update-repositories), which lists the configured groups and updates nothing, rather than silently falling back to updating everything.

Whether the step runs at all is the separate `Steps.RepositoryUpdate` toggle (opt-in, default off), resolved by [`Resolve-BootstrapSteps`](#resolve-bootstrapsteps) like every other step - so `Bootstrap -Skip RepositoryUpdate` and `-Include RepositoryUpdate` work for free.

```powershell
# What would Bootstrap pull on this machine?
Resolve-RepositoryUpdateScope

# Base configuration => @{ All = $true; Groups = @() }

# The scope a fork keeps under its own key, same shape and fallbacks (absent key => All)
Resolve-RepositoryUpdateScope -Path 'MyFork.RepositoryScope'
```

| Parameter | Type     | Default                                 | Description                                         |
| --------- | -------- | --------------------------------------- | --------------------------------------------------- |
| `-Path`   | `string` | `'BootstrapConfig.RepositoryUpdateScope'` | The configuration key holding the per-machine-type scope. |

**See also:** [Bootstrap](#bootstrap), [Resolve-BootstrapSteps](#resolve-bootstrapsteps), [Update-Repositories](git.md#update-repositories), [Configuration Reference: BootstrapConfig](../configuration/configuration-reference.md#bootstrapconfig)

## [Set-LoginItems](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Set-LoginItems.ps1)

- **Description:** Makes the apps listed in `LoginItems` start when this user signs in - the Windows twin of Foundation's `Set-LoginItems`. Each entry names an app by `Path`, with optional `Arguments`, `Name` and `Machine` scope. An entry whose `Name` already starts at sign-in is left alone, a missing one is added as a value of the current user's Run key (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run`) holding the quoted path and its arguments, and an app that is not installed is skipped with a warning. Items are only added, never removed or changed, so an entry turned off in Task Manager stays off. An app counts as starting at sign-in when a value of that name is in the user's or the machine's Run key (64-bit or 32-bit), or a file of that base name is in the user's or the common Startup folder; names compare case-insensitively. Windows has no generic hidden start, so a quiet start is the app's own switch in `Arguments` (`--tray`, `--minimized`, `-silent`). `Path` takes `{User}`, `{Dev}`, `{MachineType}` ([Expand-Hashtable](#expand-hashtable)) and `%VARIABLES%`; `Name` defaults to the file name of `Path` without its extension; `Machine` is a machine scope checked by [Test-MachineTypeScope](#test-machinetypescope). An entry with an unknown key (such as a `Hidden` copied from the Mac) or without `Path`, an entry that is not a hashtable, and entries that share one `Name` are reported and skipped. Writing to HKCU needs no Administrator privileges. [Bootstrap](#bootstrap) calls it as the step `LoginItems`, right after the startup tasks; on the empty base list it adds nothing.
- **Parameters:** -List, -DryRun
- **Usage:** `Set-LoginItems`, `Set-LoginItems -List`, `Set-LoginItems -DryRun`

`-List` changes nothing and returns one object per entry of `LoginItems` with `Name`, `State`, `Source` and `Command`, then one per app that already starts at sign-in without being listed:

| State          | Meaning                                                                        |
| -------------- | ------------------------------------------------------------------------------ |
| `Present`      | It already starts at sign-in; `Source` names the Run key or Startup folder.    |
| `Missing`      | Installed and not starting at sign-in yet - the next `Set-LoginItems` adds it. |
| `NotInstalled` | `Path` does not exist; it is skipped with a warning.                           |
| `OtherMachine` | Its `Machine` scope does not name this machine type.                           |
| `Invalid`      | An unknown key, no `Path`, not a hashtable, or a `Name` another entry also has; reported and skipped. |
| `Unlisted`     | Starts at sign-in today but is not in `LoginItems`; left alone.                |

| Parameter | Type     | Default | Description                                  |
| --------- | -------- | ------- | -------------------------------------------- |
| `-List`   | `switch` | off     | Show the login items and change nothing.     |
| `-DryRun` | `switch` | off     | Log what would be added and change nothing.  |

```powershell
# Add the listed apps that do not start at sign-in yet
Set-LoginItems

# What starts at sign-in, listed or not?
Set-LoginItems -List

# What would a real run add?
Set-LoginItems -DryRun
```

**See also:** [Set-StartupTasks](#set-startuptasks), [Bootstrap](#bootstrap), [Resolve-BootstrapSteps](#resolve-bootstrapsteps), [Set-LoginItems configuration guide](../configuration/guides/bootstrap/Set-LoginItems.md)

## [Set-StartupTasks](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Set-StartupTasks.ps1)

- **Description:** Registers the Windows scheduled tasks that run the configured startup tasks, and removes the ones no longer needed. Startup tasks (`Startup.Tasks`) are run by [Invoke-StartupTasks](workflow.md#invoke-startuptasks); this function is what makes Windows call it. It keeps ONE scheduled task per trigger in use, not one per startup task, under the Task Scheduler folder `\WinuX\`: `StartupTasks-SignIn` (at this user's sign-in), `StartupTasks-Unlock` (when this user unlocks the workstation) and `StartupTasks-Wake` (when the machine resumes from sleep - the System log's Power-Troubleshooter event 1). Each runs `Invoke-StartupTasks -Trigger <Trigger>` in a shell with no window, as the signed-in user, unelevated, on battery too. The list of startup tasks is read when the trigger fires, so editing `Startup.Tasks` needs no second run of this function - only starting or stopping to use a whole trigger does. The `TerminalOpen` trigger needs no scheduled task: the profile runs it. A startup task with `Elevation = "Silent"` gets a scheduled task of its own per trigger (`StartupTask-Silent-<Name>-<Trigger>`) that runs with the highest privileges, so Windows shows no consent dialog. Its command, its options and the conditions it requires are copied into that scheduled task when this function runs: a later edit of the configuration changes nothing for it until this function runs again, which keeps a configuration edit from becoming Administrator rights without consent. The command still loads this repository's modules when it runs, so a `Silent` task is a standing way to run that command elevated - use it only for a command you would run elevated without looking. Only valid, enabled tasks in this machine's scope count ([Get-StartupTaskDefinitions](workflow.md#get-startuptaskdefinitions)). Scheduled tasks of the two name patterns above that nothing needs any more are removed, so a machine whose last startup task was deleted ends up with none, and running it again changes nothing but the registration time. Registering and removing need Administrator privileges ([Test-AdminPrivileges](helper.md#test-adminprivileges)); `-List`, `-WhatIf` and a run that finds nothing to do do not. [Bootstrap](#bootstrap) calls it as the step `StartupTasks`.
- **Parameters:** -List, -Remove, -WhatIf
- **Usage:** `Set-StartupTasks`, `Set-StartupTasks -List`, `Set-StartupTasks -Remove`, `Set-StartupTasks -WhatIf`

`-List` changes nothing and returns one object per scheduled task with `TaskName`, `Trigger`, `RunLevel` (`Limited`, or `Highest` for a `Silent` task) and `State`:

| State        | Meaning                                                                                   |
| ------------ | ----------------------------------------------------------------------------------------- |
| `Registered` | The configuration needs the scheduled task and it exists.                                  |
| `Outdated`   | It exists but starts another `pwsh.exe` than this shell resolves - run `Set-StartupTasks`. |
| `Missing`    | The configuration needs it and it does not exist yet - run `Set-StartupTasks`.             |
| `Stale`      | It exists and nothing needs it any more - the next `Set-StartupTasks` removes it.          |

Every scheduled task starts the `pwsh.exe` that [Get-PwshPath](helper.md#get-pwshpath) returns for the shell running `Set-StartupTasks`: the MSI's fixed `C:\Program Files\PowerShell\7\pwsh.exe`, or the MSIX package's version-free app execution alias, never the versioned `WindowsApps` package folder the next PowerShell update removes. Run it from the PowerShell the tasks should use, and again after moving between the MSI and the MSIX; `-List` marks a task built for the other one `Outdated`. It starts that shell through `conhost --headless`, so the shell has a console without a window and nothing flashes on screen when the trigger fires; the shell loads the profile without its interactive stages ([New-StartupTaskShellCommand](workflow.md#new-startuptaskshellcommand) `-LoadProfile`) and exits when the run is over. A second firing of a trigger while its run is still going is ignored, and a run has no execution time limit. A scheduled task that could not be registered or removed is logged and counted in a closing warning; the others are still handled.

| Parameter | Type     | Default | Description                                                                                                       |
| --------- | -------- | ------- | ----------------------------------------------------------------------------------------------------------------- |
| `-List`   | `switch` | off     | Show what would be registered and what is, and change nothing.                                                    |
| `-Remove` | `switch` | off     | Remove every startup scheduled task, whatever the configuration says.                                             |
| `-WhatIf` | `switch` | off     | Name each scheduled task that would be registered or removed, without changing anything or asking for Administrator. |

```powershell
# Register the scheduled tasks the configured startup tasks need on this machine
Set-StartupTasks

# Which scheduled tasks exist, which are missing and which are left over?
Set-StartupTasks -List

# Remove every startup scheduled task from this machine
Set-StartupTasks -Remove
```

**See also:** [Invoke-StartupTasks](workflow.md#invoke-startuptasks), [Invoke-StartupTask](workflow.md#invoke-startuptask), [Get-StartupTaskDefinitions](workflow.md#get-startuptaskdefinitions), [Bootstrap](#bootstrap), [Resolve-BootstrapSteps](#resolve-bootstrapsteps), [Set-StartupTasks configuration guide](../configuration/guides/bootstrap/Set-StartupTasks.md)

## [Test-MachineTypeScope](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Bootstrap/Functions/Test-MachineTypeScope.ps1)

- **Description:** Tests whether a machine-scope string (`All`, `PC`, `PC/Laptop`, ...) applies to a machine type, validating every token against `ValidMachineTypes` plus the `All` wildcard. Unknown tokens - e.g. a `Labtop` typo - are reported via `Write-LogError` together with the valid values and contribute nothing to the match, so a misspelled scope can never silently install or skip anything. Matching is case-insensitive. The single gate behind the app CSVs' `Machine` column (`Install-WingetApps`, `Install-ScoopApps`, `Install-ChocolateyApps`), `BootstrapConfig.PersonalSteps` entries (via `Invoke-PersonalSteps`), the `TaskbarConfiguration` rows (`Configure-Taskbar`), the `Machine` / `LayoutMachine` scopes of `WorkspaceActions` entries (via [Resolve-WorkspaceActions](workflow.md#resolve-workspaceactions)) and the `Machine` scope of `Startup.Tasks` entries (via [Get-StartupTaskDefinitions](workflow.md#get-startuptaskdefinitions) and [Invoke-StartupTask](workflow.md#invoke-startuptask)). `-AdditionalValidTypes` widens the accepted token set for scopes that name something other than a machine type - the layout sets a `LayoutMachine` scope can name (`LayoutMachineTypeOverrides` values, `SmallDisplayMachineType`).
- **Parameters:** -Scope, -MachineType, -Context, -AdditionalValidTypes
- **Usage:** `Test-MachineTypeScope -Scope "PC/Laptop" -MachineType "Laptop"`, `Test-MachineTypeScope -Scope "Temp" -MachineType "Temp" -AdditionalValidTypes "Temp"`

| Parameter               | Description                                                                                                                                                                       |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Scope`                | Machine-scope string: machine types separated by `/`, or `All`. A blank scope is reported and never matches.                                                                      |
| `-MachineType`          | Machine type to test the scope against. Defaults to `$global:MachineType`; when empty, only `All` scopes match.                                                                   |
| `-Context`              | Optional data-source label (e.g. `WinGetApps.csv [Git.Git]`) included in error messages for instant diagnosis.                                                                    |
| `-AdditionalValidTypes` | Extra tokens accepted alongside `ValidMachineTypes` (blanks ignored, duplicates collapsed). Supplying them turns validation on even when the configuration lists no machine types. |

```powershell
# True - the scope covers Laptop
Test-MachineTypeScope -Scope "PC/Laptop" -MachineType "Laptop"

# False, and reports the unknown token [Labtop] with the list of valid values
Test-MachineTypeScope -Scope "Labtop" -MachineType "Laptop" -Context "WinGetApps.csv [MyApp]"

# True - "Temp" is a layout set, not a machine type; accepted only because it was passed in
Test-MachineTypeScope -Scope "Temp" -MachineType "Temp" -AdditionalValidTypes "Temp"
```

**See also:** [DetermineMachineType](#determinemachinetype), [Resolve-WorkspaceActions](workflow.md#resolve-workspaceactions)

## Two-Stage Architecture

WinuX uses a two-stage bootstrap to solve the chicken-and-egg problem - on a fresh machine, no modules exist yet:

```
┌─────────────────────────────────────────────────────────────────────────┐
│  STAGE 1: Install-Bootstrap.ps1 (self-contained first-run script)       │
├─────────────────────────────────────────────────────────────────────────┤
│  • Fetched via a one-liner or WinuX.exe (WinuX.ps1 entry point)         │
│  • Contains inline copies of essential functions                        │
│    (Loading-Spinner, Install-Git, Initialize-Repository, etc.)          │
│  • Ensures PowerShell 7 is installed (relaunches as admin if needed)    │
│  • Clones the WinuX repository                                          │
│  • Imports the full Bootstrap module from the cloned repo               │
│  • Calls Bootstrap -WithInitialSetup to hand off to Stage 2             │
├─────────────────────────────────────────────────────────────────────────┤
│  STAGE 2: Bootstrap function (full module system)                       │
├─────────────────────────────────────────────────────────────────────────┤
│  • All modules are available                                            │
│  • Runs the complete setup sequence (see Execution Flow below)          │
│  • Can be re-run anytime: Bootstrap (without -WithInitialSetup)         │
└─────────────────────────────────────────────────────────────────────────┘
```

### WinuX.ps1 Entry Point

`Windows/WinuX/WinuX.ps1` is the installer entry point and the source compiled into `WinuX.exe` - the double-clickable installer that `.github/workflows/release.yml` builds (via `Windows/WinuX/New-WinuXExecutable.ps1`) and attaches to every tagged GitHub release. The binary itself is gitignored, never committed - `releases/latest/download/WinuX.exe` always serves the newest build (see `Windows/WinuX/ExecutableCreation.md`).

It stays Windows PowerShell 5.1-compatible (the engine ps2exe-compiled executables host) and decides by **where it runs**:

- **Standalone** (a fresh machine): forces TLS 1.2, resolves the repository from `WINUX_REPO_URL` (default: the public WinuX repository), downloads `Install-Bootstrap.ps1` **anonymously**, and pipes it to `Invoke-Expression`. When the anonymous download fails (a **private** repository or fork), it prompts for a GitHub PAT, retries with a `Bearer` header, and keeps the PAT as a `SecureString` in `$Token` - which `Install-Bootstrap`'s trailing invocation picks up for the authenticated clone, exactly like the documented private one-liner.
- **Inside a clone** (`<root>\Windows\WinuX\`): skips the download entirely and relaunches an elevated PowerShell 7 that imports the clone's Bootstrap module and runs `Bootstrap -WithInitialSetup` - the same reprovisioning `Install-Bootstrap` ends with.

To install a **fork**, a **private** repository (with a PAT), or a specific **branch**, either set `WINUX_REPO_URL` / `WINUX_BRANCH` before launching the script/executable, or use the parameterized `Install-Bootstrap.ps1` one-liners in [Installation](../getting-started/installation.md).

## SymbolicLinkMaker (System Module)

`SymbolicLinkMaker` is defined in the [System Module](system.md) but is a key part of the bootstrap flow. It creates all configured symbolic links from the WinuX repository.

```
Configuration.psd1 → SymbolicLinks = @{
    Git = @{
        Path   = "{User}\.gitconfig"          # Created here
        Target = "{RepoRoot}\Git\.gitconfig" # Points to this
    }
}

Result: C:\Users\<User>\.gitconfig → WinuX\Git\.gitconfig
```

| Path Type                | Handler                           |
| ------------------------ | --------------------------------- |
| Windows paths (`C:\...`) | `New-Item -ItemType SymbolicLink` |
| WSL paths (`/home/...`)  | `wsl ln -sf`                      |
| Nested configs           | Recursive processing              |

See [Add Symbolic Link Guide](../configuration/guides/system/add-symbolic-link.md) for details.

## Profile Initialization

When PowerShell starts, `Microsoft.PowerShell_profile.ps1` runs:

```
┌─────────────────────────────────────────────────────────────────┐
│  Profile Startup                                                │
├─────────────────────────────────────────────────────────────────┤
│  1. Minimal Bootstrap                                           │
│     ├─→ Import Configuration.psd1 → $global:Configuration       │
│     ├─→ Determine MachineType from $env:COMPUTERNAME            │
│     ├─→ Build modules path, add to $env:PSModulePath            │
│     └─→ Import Logging, then Bootstrap module                   │
│                                                                 │
│  2. Load-PathConfiguration -Configuration $global:Configuration │
│     ├─→ Reuses pre-loaded config (no second file read)          │
│     ├─→ Registers Modules/ in PSModulePath for autoload         │
│     ├─→ Expands placeholders → $global:MachineSpecificPaths     │
│     └─→ Sets $global:Configuration, $global:MachineType         │
│                                                                 │
│  3. Test-ConfigurationSchema (warnings only, dot-sourced)       │
│                                                                 │
│  4. Console Enhancement                                         │
│     ├─→ Oh-My-Posh (WinuX_{MachineType}.omp.json theme)         │
│     ├─→ FastFetch (system info display)                         │
│     ├─→ PSReadLine (history, predictions, key bindings)         │
│     └─→ Terminal-Icons (file/folder icons)                      │
│                                                                 │
│  5. Register Aliases                                            │
│     ├─→ Git: gb, gbd, gwd, gsw, gp, gmm, gs, gdf                │
│     ├─→ Workflow: w, cw, b, efm, rp, t, translate               │
│     └─→ Dev tools: dnr, dnbr, dnp, nir, c, l                    │
│                                                                 │
│  6. Startup Checks                                              │
│     └─→ Test-PowerPlan (dot-sourced directly, no module import) │
│                                                                 │
│  7. Deferred until the prompt is idle (one OnIdle event)        │
│     ├─→ Terminal-Icons import                                   │
│     ├─→ Invoke-LogMaintenance                                   │
│     └─→ Invoke-StartupTasks TerminalOpen (+ prompt check)       │
└─────────────────────────────────────────────────────────────────┘
```

> [!NOTE]
> WinuX modules are **not imported at startup**. Each `.psd1` manifest declares `FunctionsToExport`, enabling PowerShell autoload. A module loads automatically the first time one of its exported functions is called - keeping shell startup fast. This includes the fork-owned `Custom` module, which autoloads via its own `FunctionsToExport` (maintained by the fork, empty upstream - see [Fork Model: the Custom area](../contributing/fork-model.md)). The exceptions are `Logging` and `Bootstrap`, imported explicitly in that order (so every module can log from the start, and Bootstrap's `Expand-Hashtable` / `Expand-ConfigPaths` functions perform path expansion in `Load-PathConfiguration`).

> [!NOTE]
> `Test-PowerPlan` is dot-sourced directly from its `.ps1` file rather than importing the entire `System` module at startup. This avoids loading ~46 system functions just for one startup check.

### Global Variables After Initialization

| Variable                       | Description             | Example   |
| ------------------------------ | ----------------------- | --------- |
| `$global:MachineType`          | Current machine type    | `"PC"`    |
| `$global:MachineSpecificPaths` | Expanded path templates | Hashtable |
| `$global:Configuration`        | Raw configuration       | Hashtable |

### Accessing Configuration

```powershell
# Machine type
$MachineType
# Output: PC

# Specific project path
$MachineSpecificPaths.Projects.Self.Root
# Output: C:\Users\<User>\Development\GitHub\WinuX

# Configuration value
$Configuration.Themes[$MachineType]
# Output: Dark

# List all projects, in menu order
Get-OrderedNames $Configuration.ProjectActions
# Output: MyProject, OtherProject, ThirdProject, ...
```

## Data Files

Bootstrap uses CSV files for package definitions:

| File                 | Location                  | Purpose             |
| -------------------- | ------------------------- | ------------------- |
| `WinGetApps.csv`     | `Modules/Bootstrap/Data/` | WinGet packages     |
| `ScoopApps.csv`      | `Modules/Bootstrap/Data/` | Scoop packages      |
| `ChocolateyApps.csv` | `Modules/Bootstrap/Data/` | Chocolatey packages |

Each of the three may have a machine-local `<name>.local.csv` beside it, which [Import-AppCsv](#import-appcsv) layers over the committed list and [Save-AppCsvOverlay](configuration.md#save-appcsvoverlay) writes. Nothing ever edits the committed CSV, so a fork's own app choices never touch a tracked file and upstream can keep improving the baseline. WinuX gitignores the overlays, exactly as it gitignores `Configuration.local.psd1`. See [Software List: Machine-Local Overlay](../reference/software-list.md#machine-local-overlay).

### WinGetApps.csv Format

```csv
App,Version,Scope,Interactive,Source,Machine
Microsoft.PowerShell,7.7.0.0,d,n,w,All
Microsoft.WindowsTerminal,1.25.2733.0,d,n,w,All
Microsoft.PowerToys,0.102.3001.0,d,n,w,All
```

| Column      | Values                       | Description               |
| ----------- | ---------------------------- | ------------------------- |
| App         | Package ID                   | WinGet package identifier |
| Version     | Latest / 1.2.3               | Version to install        |
| Scope       | d/m/u                        | default, machine, user    |
| Interactive | y/n                          | Requires user interaction |
| Source      | w/s                          | winget, msstore           |
| Machine     | All/PC/Laptop/Work/PC/Laptop | Target machines           |
