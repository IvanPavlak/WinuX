# Helper Module

The Helper module provides **utility functions** used across all other WinuX modules. It's the foundational toolkit for path resolution, user interaction, and common operations. (Logging now lives in its own [Logging](/winux/modules/logging.md) module.)

## [Backup-RepositoryItem](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Backup-RepositoryItem.ps1)

- **Description:** Copies an item into the repository's unified backup sink before a writer replaces it. Every WinuX function that overwrites or displaces an existing file calls this first, so all replaced originals land in one findable, OS-namespaced, gitignored place: `<Repo>\Backups\Windows\<Category>\<Key>\<yyyy-MM-dd_HH-mm-ss>\` - one folder per key, one timestamped folder per replacement, newest last. Returns the timestamped backup folder on success. On any failure it removes the partial folder and **throws**, so a caller's `try/catch` can skip the replacement and leave the original untouched - a file that could not be backed up is never removed. After a successful copy it opportunistically prunes the key's folder down to `Backups.Retention.MaxBackupsPerKey` entries.
- **Parameters:** -Path, -Category, -Key, -BackupRoot, -DirectoryOnly
- **Usage:** `Backup-RepositoryItem -Path $PROFILE -Category SymbolicLinks -Key "PowerShell.Profile"`

| Parameter        | Description                                                                                                            |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `-Path`          | The existing file or directory to back up. Directories are copied recursively. Mandatory.                               |
| `-Category`      | Taxonomy folder inside the sink: `SymbolicLinks`, `Config`, or `System`. Mandatory.                                      |
| `-Key`           | Display key naming what was backed up, typically the dotted configuration key (e.g. `PowerShell.Profile`). Mandatory.   |
| `-BackupRoot`    | Sink root override. Defaults to `<Repo>\Backups\Windows` resolved via `Get-RepositoryPath`.                              |
| `-DirectoryOnly` | Create and return the timestamped folder without copying - for callers that copy themselves (e.g. `New-WSLSymbolicLink`). |

```powershell
# Back up an existing profile before a symlink replaces it; skip the replacement if the backup fails
try {
    $backupDir = Backup-RepositoryItem -Path $PROFILE -Category SymbolicLinks -Key "PowerShell.Profile"
}
catch {
    Write-LogError "Skipped (could not back up) => $($_.Exception.Message)"
    return
}
```

**See also:** [Clear-OldBackups](helper.md#clear-oldbackups), [Backups reference](../reference/backups.md)

## [BranchExists](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/BranchExists.ps1)

- **Description:** Checks whether a Git branch exists in the local repository. Queries the repo for a branch with the specified name and returns `$true` if found, `$false` otherwise.
- **Parameters:** -Branch
- **Usage:** `BranchExists -Branch MyRepo`, `if (BranchExists -Branch "feature/my-feature") { ... }`

```powershell
# Guard logic on whether a branch is present locally
if (BranchExists -Branch "feature/my-feature") {
    Write-Host "Branch exists"
}
```

## [Cd-Desktop](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Cd-Desktop.ps1)

- **Description:** Navigates the shell to the user's Desktop directory. Sets the current location to the Desktop folder resolved by `[Environment]::GetFolderPath('Desktop')`, so a redirected Desktop (for example one moved into OneDrive) is honored - usually equivalent to `cd ~/Desktop`.
- **Usage:** `Cd-Desktop`

## [Clear-OldBackups](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Clear-OldBackups.ps1)

- **Description:** Enforces backup retention so `Backups\Windows` stays bounded but never loses the last copy of anything. Prunes the timestamped folders `Backup-RepositoryItem` creates by three independent limits applied in order - maximum age in days, maximum backups per key, then maximum total sink size in MB (oldest removed first) - with one invariant no limit can break: **the newest backup of every key is never deleted**, because a replaced original is not regenerable. Folders left empty by pruning are removed. Limits default from `$Configuration.Backups.Retention` (`MaxAgeDays 0`, `MaxBackupsPerKey 10`, `MaxTotalSizeMB 500`; `0` disables a limit). Called automatically by the idle-time `Invoke-LogMaintenance` sweep; safe to run manually.
- **Parameters:** -MaxAgeDays, -MaxBackupsPerKey, -MaxTotalSizeMB, -BackupRoot
- **Usage:** `Clear-OldBackups`, `Clear-OldBackups -MaxBackupsPerKey 3`

```powershell
# Prune with the configured retention limits
Clear-OldBackups

# Keep only the three newest backups of every key
Clear-OldBackups -MaxBackupsPerKey 3
```

**See also:** [Backup-RepositoryItem](helper.md#backup-repositoryitem), [Invoke-LogMaintenance](logging.md#invoke-logmaintenance), [Backups reference](../reference/backups.md)

## [Clear-PublishPackageFolder](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Clear-PublishPackageFolder.ps1)

- **Description:** Helper of [Publish-Project](#publish-project)'s re-run rules. Deletes every file and folder directly inside a package folder except the items named in `-Keep`, and returns the names of the deleted items. Nothing outside the folder is touched and a missing folder is no error; a folder that holds a git repository is refused with an error, nothing removed. [Save-PublishPackage](#save-publishpackage) calls it with an empty `-Keep` on an `All` run (the package is rebuilt whole), and on an `Api` or `Ui` run whose part writes straight into the package folder (an empty `ApiName` / `UiName`), keeping the other part's zip or folder. Supports `-WhatIf`.
- **Parameters:** -Path, -Keep
- **Usage:** `Clear-PublishPackageFolder -Path "C:\Users\You\Desktop\my-client-test-package"`, `Clear-PublishPackageFolder -Path $packageFolder -Keep "my-client-test-ui.zip"`

**See also:** [Save-PublishPackage](#save-publishpackage), [Publish-Project](#publish-project)

## [Close-WindowsTerminalTab](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Close-WindowsTerminalTab.ps1)

- **Description:** Closes one Windows Terminal tab by exact title via its UI Automation close button - no focus changes, no keystrokes. Finds the `TabItem` whose name exactly matches the given title in the given window and invokes its close button through `InvokePattern`, replacing the focus-then-Ctrl+W pattern whose synthesized keystrokes landed in whatever window actually had focus (closing the user's browser tab if they clicked mid-flow). Returns `$false` when the tab or its close button cannot be found or invoked, so callers can fall back to the legacy SendKeys path.
- **Parameters:** -WindowHandle, -TabTitle
- **Usage:** `Close-WindowsTerminalTab -WindowHandle $wtWindow.Handle -TabTitle "MyProject.Api"`

Locates the matching `TabItem` among the window's UI Automation descendants, then scans that tab's `Button` descendants for one exposing `InvokePattern` and invokes it, so closing the tab never depends on which window has focus. Returns `$true` when the close button was found and invoked; a zero handle, an unreadable UIA tree, a missing tab, or a close button without `InvokePattern` all return `$false` instead of throwing. Used by `Terminate-WindowsTerminalTabs`, `Close-Workspace` and `Close-ProjectTerminals` to close matching tabs without stealing focus.

| Parameter       | Description                                                                                 |
| --------------- | ------------------------------------------------------------------------------------------- |
| `-WindowHandle` | `IntPtr` handle of the Windows Terminal top-level window that owns the tab. Mandatory.      |
| `-TabTitle`     | Exact title of the tab to close (as reported by `Get-WindowsTerminalTabTitles`). Mandatory. |

```powershell
# Close a project tab by exact title, falling back to the legacy path on failure
if (-not (Close-WindowsTerminalTab -WindowHandle $wtWindow.Handle -TabTitle "MyProject.Api")) {
    Write-Verbose "fall back to focus + Ctrl+W"
}
```

**See also:** [Get-WindowsTerminalTabTitles](helper.md#get-windowsterminaltabtitles), [Terminate-WindowsTerminalTabs](system.md#terminate-windowsterminaltabs)

## [Collect-BrowserUrls](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Collect-BrowserUrls.ps1)

- **Description:** Recursively collects all URLs from nested browser group hashtables, flattening a hierarchical `BrowserGroups` value into a flat URL array. Handles nested hashtables with `Name`/`Url` pairs and tracks the opened subgroup names. Helper function for `Open-Browser`, which passes it the group value; it reads no configuration itself.
- **Parameters:** -Value, -Depth
- **Usage:** `Collect-BrowserUrls -Value $Configuration.BrowserGroups.GroupName`

Walks the supplied group structure (array, hashtable, or string). For arrays it iterates each item: a string contributes itself as a URL, a hashtable with both `Name` and `Url` keys contributes its URL (and its name to the subgroup list at depth 0), while any other hashtable is recursed into key by key, accumulating both URLs and subgroup names (each key is recorded as a subgroup at depth 0). A hashtable passed directly as `-Value` contributes only its own `Url` (it is not recursed into), and a string passed directly contributes itself. Returns a hashtable with two keys: `Urls` (the flat list of collected URLs) and `Subgroups` (the top-level subgroup names that were opened). Subgroup names are only tracked at the outermost level (`-Depth 0`); the `-Depth` parameter is incremented internally during recursion and is not intended to be set by callers.

| Parameter | Description                                                                                                               |
| --------- | ------------------------------------------------------------------------------------------------------------------------- |
| `-Value`  | The browser group structure (array, hashtable, or string) to process. Mandatory.                                          |
| `-Depth`  | Recursion depth counter (internal use, default `0`). Tracks nesting so subgroup names are only recorded at the top level. |

```powershell
# Flatten a configured browser group into its URLs
$result = Collect-BrowserUrls -Value $Configuration.BrowserGroups.GroupName
Write-Host "Found $($result.Urls.Count) URLs"

# Inspect the top-level subgroups that were opened
$result.Subgroups
```

**See also:** [Open-Browser](application.md#open-browser), [Add Browser Group](../configuration/guides/application/add-browser-group.md)

## [Complete-DeferredActions](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Complete-DeferredActions.ps1)

- **Description:** Runs every tail [Register-DeferredAction](#register-deferredaction) queued, in registration order, and empties the queue. The drain half of the deferral seam: the flow calls it at the point where deferred work must have landed. The queue is taken and cleared before the first tail runs, so a tail that throws neither strands the ones behind it nor survives into the next flow; each tail runs in its own try/catch and a throw is reported as a warning under the tail's label. A no-op returning `0` when nothing is queued, so every caller can call it unconditionally. Returns how many tails ran.
- **Parameters:** none
- **Usage:** `$null = Complete-DeferredActions`

[Open-Workspace](workflow.md#open-workspace) drains immediately before the `Set-WorkspaceWindowLayout` action - the layout holds a window stable only while its title and dimensions stop changing, and a tail may retitle a window (an Obsidian workspace load does) - and again when an action list ends without a layout action, so a tail never outlives the open that queued it. A tail registered while draining is queued for the next drain, never run in the current walk.

```powershell
if ((Complete-DeferredActions) -gt 0) { "the openers left work behind, and it has now run" }
```

**See also:** [Register-DeferredAction](#register-deferredaction)


## [Complete-StartupStage](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Complete-StartupStage.ps1)

- **Description:** The second half of the profile's stage guard (see [Test-StartupStage](#test-startupstage)). Stops the running stage clock and appends a record - the stage name and its elapsed milliseconds, one decimal - to `$global:WinuXStartupTimings`, which is how a running shell answers what its startup spent its time on (`$WinuXStartupTimings | Format-Table`). When the `WINUX_STARTUP_TRACE` environment variable names a file, the same record is appended to it as one tab-separated line, which is how the per-stage times of a shell that has already exited reach [Measure-ShellStartup](system.md#measure-shellstartup). Does nothing when no stage clock is running; a trace file that cannot be written is ignored, because measurement must never break a shell start.
- **Parameters:** -TracePath (defaults to `$env:WINUX_STARTUP_TRACE`; empty means no file)
- **Usage:** `Complete-StartupStage`, `$WinuXStartupTimings | Sort-Object Milliseconds -Descending | Format-Table`

**See also:** [Test-StartupStage](#test-startupstage), [Read-ShellStartupTrace](system.md#read-shellstartuptrace)


## [Confirm-ConfigValue](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Confirm-ConfigValue.ps1)

- **Description:** The standard unconfigured-section guard for the empty-by-default configuration: `Test-ConfigValue` plus the "not configured" warning in one call. Returns `$true` when the value is configured; otherwise writes the given warning via `Write-LogWarning` (unless `-Quiet`) and returns `$false`. PowerShell cannot return across scopes, so the early `return` stays at the call site. Use plain `Test-ConfigValue` when no warning should be emitted (pure checks, Debug-level paths, or custom log formatting).
- **Parameters:** -Value (accepts `$null`), -WarningMessage, -Quiet
- **Usage:** `if (-not (Confirm-ConfigValue $Configuration.Themes "Themes not configured - leaving system theme as-is!")) { return }`, `if (-not (Confirm-ConfigValue $wolConfig "Wake-on-LAN not configured!" -Quiet:$Quiet)) { return $false }`

## [Convert-GlobalVariablesToParameters](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Convert-GlobalVariablesToParameters.ps1)

- **Description:** Analyzes a PowerShell function definition and converts every `$global:Variable` reference into a regular parameter with an inferred default value. This makes the function self-contained and suitable for creating standalone executables.
- **Parameters:** -FunctionDefinition, -GlobalVariables
- **Usage:** `Convert-GlobalVariablesToParameters -FunctionDefinition $definition`, `Convert-GlobalVariablesToParameters -FunctionDefinition $definition -GlobalVariables MachineSpecificPaths`

Uses regex to find all `$global:` references in the supplied definition, then rewrites the `param()` block via the PowerShell AST (creating one after `[CmdletBinding()]` or at the function body start if none exists) and replaces each global reference with its new parameter. Default values are inferred from known patterns: for example, `$global:MachineSpecificPaths.DotnetProjectsSearchPath` becomes a parameter defaulting to `"$env:USERPROFILE\Development"`, while other paths default to `$null`. If no global variables are found (or none match `-GlobalVariables`), the original definition is returned unchanged.

| Parameter             | Description                                                                                                              |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| `-FunctionDefinition` | Mandatory. The function definition (script block or string) to process.                                                  |
| `-GlobalVariables`    | Optional array of global variable base names to convert. If omitted, all global variables in the function are converted. |

```powershell
# Convert all global variables in a function to parameters
$definition = (Get-Command Determine-DotnetDependencies).Definition
Convert-GlobalVariablesToParameters -FunctionDefinition $definition

# Restrict conversion to specific global variables by base name
Convert-GlobalVariablesToParameters -FunctionDefinition $definition -GlobalVariables MachineSpecificPaths
```

## [ConvertTo-TranscriptText](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/ConvertTo-TranscriptText.ps1)

- **Description:** Pure helper of [Get-VideoTranscript](#get-videotranscript). Takes the `events` of a json3 caption file (parsed with `ConvertFrom-Json -AsHashtable`) and returns the transcript body as lines: paragraphs separated by one empty line, with a `## <title>` heading where a chapter starts (written only for a chapter that has text). A new paragraph starts where a chapter starts, after a pause in speech of `-ParagraphGapSeconds` or more (`0` turns the pause rule off), where the captions mark a change of speaker (a word that starts with `>>`, which is removed from the text), and once the paragraph holds `-ParagraphMaxWords` words: at the next sentence end (`.`, `?` or `!`), or after one and a half times that many words when no sentence end comes. Both caption shapes are read: automatic captions carry one word per segment with its own offset, so the pause is measured between words; manual captions carry a whole line per event, so the pause is measured from the end of one line to the start of the next. Line breaks inside a caption become spaces, events without text are skipped, and `$null` or empty `-Events` give no lines. Reads no configuration: the two paragraph settings are passed in by the caller.
- **Parameters:** -Events (the `events` array of the json3 file), -Chapters (the `chapters` array of the video metadata, optional), -ParagraphGapSeconds (0 to 3600, default 2), -ParagraphMaxWords (1 to 100000, default 120)
- **Usage:** `ConvertTo-TranscriptText -Events $captions.events -Chapters $info.chapters`, `ConvertTo-TranscriptText -Events $captions.events -ParagraphGapSeconds 0 -ParagraphMaxWords 80`

**See also:** [Get-VideoTranscript](#get-videotranscript), [Resolve-TranscriptTrack](#resolve-transcripttrack)

## [Countdown](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Countdown.ps1)

- **Description:** Displays a colored countdown timer, printing one number per second from the given number of seconds down to 1 (zero itself is not printed), with an optional message shown in white before it begins. Counts greater than 3 render in dark cyan and 3 or fewer render in red. Typically used to give a brief pause before destructive operations.
- **Parameters:** -Seconds, -Message
- **Usage:** `Countdown -Seconds 5`, `Countdown -Seconds 5 -Message "Restarting in:"`

## [Create-CenteredBorder](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Create-CenteredBorder.ps1)

- **Description:** Generates a decorative border line centered to the console width, with an optional title wrapped in brackets. Useful for section headers in CLI output. Falls back to a width of 120 characters when the console width is unavailable.
- **Parameters:** -Title, -BorderChar
- **Usage:** `Create-CenteredBorder`, `Create-CenteredBorder -Title "Main Menu"`, `Create-CenteredBorder -Title "Main Menu" -BorderChar "="`

| Parameter     | Description                                                                                    |
| ------------- | ---------------------------------------------------------------------------------------------- |
| `-Title`      | Optional text to center in the border (wrapped in brackets). Omit for a plain full-width line. |
| `-BorderChar` | Character used to draw the border (default: `=`).                                              |

```powershell
# Plain full-width border line
Create-CenteredBorder

# Centered title with the default '=' border
Create-CenteredBorder -Title "Main Menu"
# Output: ===================== [Main Menu] =====================

# Centered title with a custom border character
Create-CenteredBorder -Title "Main Menu" -BorderChar "-"
```

## [Create-Executable](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Create-Executable.ps1)

- **Description:** Creates a standalone executable from a PowerShell function and its dependencies. It analyzes the named function, discovers all its custom dependencies, bundles them together, converts global variables to parameters, and produces a self-contained `.exe` via the `ps2exe` module. The result includes all custom function dependencies so the user only needs to run the `.exe`.
- **Parameters:** -FunctionName, -OutputPath, -NoConsole, -RequireAdmin, -IconFile, -Title, -Description, -Company, -Version
- **Usage:** `Create-Executable -FunctionName MyFunction`, `Create-Executable -FunctionName MyFunction -OutputPath C:\Tools\MyFunction.exe -Title "My Tool"`, `Create-Executable -FunctionName MyFunction -RequireAdmin -NoConsole`

Requires the `ps2exe` module (install with `Install-PowerShellModules` or `Install-Module ps2exe -Scope CurrentUser`). The target function must be loaded in the current session. Dependencies are resolved recursively via `Get-PowerShellFunctionDependencies`, and global variable references in both the main function and its dependencies are rewritten into parameters by `Convert-GlobalVariablesToParameters`. External module dependencies are reported but not bundled, so the target machine must have those modules installed. If `-OutputPath` is omitted, the `.exe` is written to the current directory as `FunctionName.exe`; a missing `.exe` extension is appended automatically. The generated script forwards the executable's command-line arguments to the function, exits with code `1` on an unhandled error, and always waits 60 seconds before the console closes. The bundled script is written to a temporary file that is deleted after `ps2exe` runs.

| Parameter       | Description                                                                                   |
| --------------- | --------------------------------------------------------------------------------------------- |
| `-FunctionName` | Name of the PowerShell function to convert to an executable. Mandatory.                       |
| `-OutputPath`   | Optional output path for the `.exe`. Defaults to `FunctionName.exe` in the current directory. |
| `-NoConsole`    | Builds a Windows Forms application with no console window.                                    |
| `-RequireAdmin` | Requires the executable to run with administrator privileges.                                 |
| `-IconFile`     | Path to a custom `.ico` file for the executable (silently ignored when the file is missing).  |
| `-Title`        | Title shown in the executable's file properties (defaults to `FunctionName`).                 |
| `-Description`  | Description in the file properties (defaults to `PowerShell executable for FunctionName`).    |
| `-Company`      | Company name in the executable metadata (defaults to `WinuX`).                                |
| `-Version`      | Version number in the metadata (defaults to `1.0.0.0`).                                       |

```powershell
# Bundle a function and its dependencies into FunctionName.exe in the current directory
Create-Executable -FunctionName "Determine-DotnetDependencies"

# Custom output path and metadata
Create-Executable -FunctionName "List-Functions" -OutputPath "C:\Tools\ListFunctions.exe" -Title "Function Lister"

# GUI executable that requires administrator privileges
Create-Executable -FunctionName "MyFunction" -RequireAdmin -NoConsole
```

## [Custom-ReadHost](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Custom-ReadHost.ps1)

- **Description:** Wrapper around `Read-Host` that prompts the user for input with customizable colors and formatting. Supports a colored prompt message, an optional leading newline, and secure string input for passwords. Used throughout the modules for consistent, styled user interaction.
- **Parameters:** -PromptMessage, -ForegroundColor, -AddNewLine, -AsSecureString
- **Usage:** `Custom-ReadHost -PromptMessage "Enter value: "`, `Custom-ReadHost -PromptMessage "Enter value: " -ForegroundColor Yellow`, `Custom-ReadHost -PromptMessage "Enter password: " -AsSecureString`

Writes the prompt with `Write-Host -NoNewLine` in the chosen foreground color (prefixing a newline when `-AddNewLine` is set) and then defers to `Read-Host` for the actual input, returning a plain string or, with `-AsSecureString`, a `SecureString`.

| Parameter          | Description                                               |
| ------------------ | --------------------------------------------------------- |
| `-PromptMessage`   | The message to display (required).                        |
| `-ForegroundColor` | Console color for the prompt text (default: `White`).     |
| `-AddNewLine`      | Add a newline before the prompt (default: `$true`; pass `-AddNewLine:$false` to suppress it). |
| `-AsSecureString`  | Return the input as a `SecureString`, e.g. for passwords. |

```powershell
# Simple colored prompt returning a string
$value = Custom-ReadHost -PromptMessage "Enter value: " -ForegroundColor Yellow

# Secure prompt for a password (returns a SecureString)
$password = Custom-ReadHost -PromptMessage "Enter password: " -AsSecureString
```

## [DotnetBuildAndRun](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/DotnetBuildAndRun.ps1)

- **Description:** Builds and runs a .NET project in sequence. Invokes `dotnet build` followed by `dotnet run` in the current directory, running in the current shell rather than the background. `dotnet run` is invoked even when the build fails. Needs `dotnet` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command.
- **Usage:** `DotnetBuildAndRun`
- **Alias:** dnbr

**See also:** [DotnetRun](#dotnetrun)

## [DotnetPublish](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/DotnetPublish.ps1)

- **Description:** Publishes a .NET API into its deployment package: a thin wrapper over [Publish-Project](#publish-project) with `-Part Api`, passing every other parameter through. Finds the project with publish profiles (in the configured project's `Projects.<Name>.Api` folder, or in the solution around the current folder, searched up to 5 levels up and down as before), offers its `.pubxml` profiles (several can be picked), runs `dotnet publish -p:PublishProfile=<Profile>` into a staging folder under `%TEMP%`, prunes the appsettings files, checks for `web.config`, and writes `{Profile}-api.zip` into each profile's package folder (default `{Desktop}\{Profile}-package`), keeping the UI zip already there and printing when that one was built. Then it offers to open the output folder (the `OpenFolder` step).
- **Parameters:** -Project, -Profile, -Skip, -Include, -PassThru
- **Usage:** `DotnetPublish`, `DotnetPublish MyProject -Profile my-client-test`, `dnp MyProject -Profile my-client-test -Skip OpenFolder`
- **Alias:** dnp

Before 3.6.0 `DotnetPublish` published straight into a Desktop folder named `<Project>_<Profile>_<yyyy_MM_dd>`. That layout stays reachable through the project's `PublishProject.Projects` entry: `Archive = $false` writes folders instead of zips, `PackageFolder` names the dated folder and an empty `ApiName` writes the API straight into it.

```powershell
# Prompts for the project and profile(s), writes <Profile>-api.zip into <Profile>-package on the Desktop
DotnetPublish

# One profile of a configured project, no menus
dnp MyProject -Profile my-client-test

# Configuration.local.psd1 - the previous Desktop\<Project>_<Profile>_<date> folder layout
PublishProject = @{
    Projects = @(
        @{ MyProject = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }
    )
}
```

**See also:** [Publish-Project](#publish-project), [NpmRunBuild](#npmrunbuild), [PublishProject configuration](../configuration/configuration-reference.md#publish-project)

## [DotnetRun](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/DotnetRun.ps1)

- **Description:** Runs a .NET project in the current directory by invoking `dotnet run`, assuming the project is already built. Needs `dotnet` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command.
- **Usage:** `DotnetRun`
- **Alias:** dnr

## [Expand-MenuGroups](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Expand-MenuGroups.ps1)

- **Description:** Takes the entries of every menu section of a configuration out of their groups, and keeps the groups for the menus. [Load-PathConfiguration](bootstrap.md#load-pathconfiguration) runs it once per load, right after `Configuration.local.psd1` is merged and before [Expand-WorkspaceTemplates](#expand-workspacetemplates). A section with groups is replaced by its entries as one flat list, so everything that reads the section ([Get-OrderedEntry](#get-orderedentry), [Get-OrderedNames](#get-orderednames), [Open-Workspace](workflow.md#open-workspace)) needs to know nothing about groups; a section without groups is left as it is. It writes two runtime keys, which are not settings: `MenuGroups` holds, for every section with groups, its names still grouped - what the menu hands to [Resolve-Selection](#resolve-selection) as `-OptionGroups` - and `MenuGroupErrors` the problems found, which [Test-ConfigurationSchema](configuration.md#test-configurationschema) reports: a name used more than once in a section, group names included, and an entry that looks like a group with a mistake in it. Nothing is dropped over a repeated name: the first entry of that name is the one that opens, and an entry goes before a group. Running it again changes nothing. Sections that may have groups: `WorkspaceActions`.
- **Parameters:** -Configuration
- **Usage:** `Expand-MenuGroups -Configuration $global:Configuration`

**See also:** [Split-MenuSection](#split-menusection) (the rule that tells a group from an entry), [Menu Groups](../configuration/configuration-reference.md#menu-groups)

## [Expand-PublishName](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Expand-PublishName.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Replaces every `{Token}` in a name or command template with its value from `-Values` (`{Profile}`, `{Project}`, `{Part}`, `{Date}`, `{Version}` and `{Environment}` where the caller supplies them, and the path tokens from [Get-PublishPathTokens](#get-publishpathtokens) such as `{Desktop}` and `{Dev}`); token names match case-insensitively. An unknown token, or a known one without a value, throws an error that lists the known tokens, so a literal `{Token}` never reaches a file or folder name. `-NameTransform` applies to the `{Profile}` value only: `None` keeps it as-is, `Kebab` turns `My Client Test` and `MyClientTest` into `my-client-test`, `Lower` lower-cases it. Callers expanding a command or a file pattern that must match the real profile (the `dotnet publish` profile, the npm `--mode`, the appsettings files) pass `None`. An empty template returns an empty string.
- **Parameters:** -Template, -Values, -NameTransform
- **Usage:** `Expand-PublishName -Template "{Profile}-api" -Values @{ Profile = "My Client Test" } -NameTransform Kebab`

```powershell
# Returns "my-client-test-api"
Expand-PublishName -Template "{Profile}-api" -Values @{ Profile = "My Client Test" } -NameTransform Kebab

# Throws: the token {Nope} is unknown
Expand-PublishName -Template "{Desktop}\{Nope}" -Values @{ Desktop = "C:\Users\You\Desktop" }
```

**See also:** [Resolve-PublishPackageLayout](#resolve-publishpackagelayout), [Get-PublishPathTokens](#get-publishpathtokens)

## [Expand-WorkspaceTemplates](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Expand-WorkspaceTemplates.ps1)

- **Description:** Expands every templated `WorkspaceActions` entry of a configuration in place, once per configuration load (`Load-PathConfiguration` calls it right after `Configuration.local.psd1` is merged). Every templated entry (`@{ MyProject = @{ Template = "Project" } }`) is replaced by the plain action list [Resolve-WorkspaceTemplate](#resolve-workspacetemplate) stamps out of its `WorkspaceTemplates` entry, and every plain entry gets its `{Workspace}` token substituted, so every reader of `WorkspaceActions` (`Open-Workspace`, `Close-Workspace`, `Measure-WorkspaceOpen`, `Open-Obsidian`, `Get-OrderedEntry` and the rest) sees plain action lists only. The raw templated definitions are kept under the runtime key `WorkspaceTemplateEntries` (of two workspaces with the same name only the first counts) and the problems found under `WorkspaceTemplateErrors` (both written by this function only, never configuration settings): `Open-Workspace` expands from `WorkspaceTemplateEntries` again when the command line sets a template variable, and `Test-ConfigurationSchema` reports `WorkspaceTemplateErrors` instead of expanding everything a second time. The profile dot-sources this function and `Resolve-WorkspaceTemplate` before the prompt (like `Get-ConfigSetting`), so the load-time expansion never autoloads the whole Helper module. A templated entry that cannot be expanded is reported through `Write-LogError` naming the workspace and the problem ("the workspace opens nothing until this is fixed") and resolves to an empty action list - it stays in the workspace menu. Returns an object with `Expanded` (the templated names that expanded cleanly) and `Errors`. Running it again on a configuration it already expanded is a no-op that keeps the recorded `WorkspaceTemplateEntries` / `WorkspaceTemplateErrors` and returns an empty summary; a `$null` configuration also returns an empty summary.
- **Parameters:** -Configuration (defaults to `$global:Configuration`), -Quiet (suppresses the error output; the errors are still returned)
- **Usage:** `Expand-WorkspaceTemplates -Configuration $global:Configuration`, `Expand-WorkspaceTemplates -Quiet`

**See also:** [Resolve-WorkspaceTemplate](#resolve-workspacetemplate), [Load-PathConfiguration](bootstrap.md#load-pathconfiguration), [Open-Workspace](workflow.md#open-workspace)

## [Find-EfMigrationProjects](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-EfMigrationProjects.ps1)

- **Description:** Discovers EF Core migration projects within a solution using two patterns: dedicated migration projects whose `.csproj` name or directory name contains `Migration` or `Migrations` (e.g. `Domain.PostgreMigrations`), and the legacy layout where a `Domain` project contains a `Migrations` folder with a `*ModelSnapshot.cs` file. For each candidate it resolves the database type via `Get-DatabaseTypeFromProject`, locates the `*ModelSnapshot.cs` file, and returns descriptor objects (`Name`, `Path`, `ProjectFile`, `DbType`, `HasMigrations`, `SnapshotFile`, `RelativePath`, `MigrationsSubfolder`, `IsDedicatedProject`; legacy entries are named `<Project> (Legacy)`) consumed by the EfCoreMigrationWizard.
- **Parameters:** -SolutionRoot, -CsprojFiles
- **Usage:** `$csproj = Get-ChildItem -Path <DevRoot>\MySolution -Recurse -Filter "*.csproj" -File`, `Find-EfMigrationProjects -SolutionRoot <DevRoot>\MySolution -CsprojFiles $csproj`

Accepts a pre-enumerated list of `.csproj` files so the caller can walk the solution tree once and reuse it across discovery steps. The legacy-folder pattern only adds a project when it is not already covered by a dedicated migrations project (matched by path or snapshot file), keeping results de-duplicated.

| Parameter       | Description                                                                                                  |
| --------------- | ------------------------------------------------------------------------------------------------------------ |
| `-SolutionRoot` | Absolute path to the solution root, used to compute relative project paths. (Mandatory)                      |
| `-CsprojFiles`  | Pre-enumerated collection of `*.csproj` `FileInfo` objects from the solution tree; may be empty. (Mandatory) |

```powershell
# Enumerate the solution's project files once, then discover migration projects
$csproj = Get-ChildItem -Path <DevRoot>\MySolution -Recurse -Filter "*.csproj" -File
$projects = Find-EfMigrationProjects -SolutionRoot <DevRoot>\MySolution -CsprojFiles $csproj
```

**See also:** [Find-EfStartupProject](#find-efstartupproject)

## [Find-EfStartupProject](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-EfStartupProject.ps1)

- **Description:** Resolves the best EF Core startup project (the one passed to `dotnet ef --startup-project`) for migration commands. Selects from a solution's API/Web/Startup projects using a layered strategy that prefers projects referencing EF Core Design, falling back to the migrations project and finally any API/Web/Startup project. Accepts a pre-enumerated list of .csproj files so the solution tree is walked only once. Used internally by the EF Core migration wizard.
- **Parameters:** -SolutionRoot, -CsprojFiles, -MigrationsProjectPath, -MigrationsProjectFile
- **Usage:** `Find-EfStartupProject -SolutionRoot $root -CsprojFiles $csproj -MigrationsProjectPath "src\MyMigrations" -MigrationsProjectFile $projFile`

Picks the startup project by working through four strategies in order:

1. An `*.Api.*` / `*Api` project that references EF Core Design.
2. Any API/Web/Startup project that references EF Core Design.
3. If none qualify but the migrations project has Design, use the migrations project.
4. Last resort: any API/Web/Startup project, even without Design (emits a warning).

Returns a hashtable with keys `StartupProject` (a `FileInfo` or `$null`) and `StartupProjectPath` (a relative path string or `$null`).

| Parameter                | Description                                                                                        |
| ------------------------ | -------------------------------------------------------------------------------------------------- |
| `-SolutionRoot`          | Absolute path to the solution root, used to compute the relative startup path.                     |
| `-CsprojFiles`           | Pre-enumerated collection of `*.csproj` `FileInfo` objects from the solution tree (may be empty).  |
| `-MigrationsProjectPath` | Relative path of the selected migrations project; used as the fallback startup when it has Design. |
| `-MigrationsProjectFile` | Full path to the migrations `.csproj`, checked for the EF Core Design package.                     |

```powershell
# Resolve the startup project for a solution, reusing an already-enumerated .csproj list
$startup = Find-EfStartupProject -SolutionRoot $root -CsprojFiles $csproj `
    -MigrationsProjectPath "src\MyMigrations" -MigrationsProjectFile $projFile

# Hashtable result: $startup.StartupProject (FileInfo) and $startup.StartupProjectPath (relative path)
$startup.StartupProjectPath
```

## [Find-GitRoot](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-GitRoot.ps1)

- **Description:** Returns the root folder of the git working tree that holds a path: walks upward from `-Path` (default the current location) to the first folder holding a `.git` directory or file (a worktree or submodule has a `.git` file) and returns it, or `$null` outside a working tree. Reads the filesystem only - no git process is started. [Publish-Project](#publish-project) uses it as the root of its npm discovery when no project is named.
- **Parameters:** -Path
- **Usage:** `Find-GitRoot`, `Find-GitRoot -Path "C:\Repos\MyProject\src"`

## [Find-Item](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-Item.ps1)

- **Description:** A robust recursive search for files or directories by pattern with bidirectional search capability: it searches both downward (into subdirectories) and upward (through parent directories) until it finds a match. Supports multiple matches with an interactive selection menu and flexible filtering. Returns a custom object with `Name`, `FullName`, `Path`, `BaseName`, `Extension`, and the raw `Item` (or the full `FileInfo`/`DirectoryInfo` object with `-ReturnFullObject`), or `$null` when nothing is found.
- **Parameters:** -Pattern (required), -StartPath, -MaxUpwardDepth, -MaxDownwardDepth, -SearchTarget, -NameFilter, -SelectFirst, -MenuTitle, -PromptMessage, -SearchMessage, -SuccessMessage, -ErrorMessage, -ReturnFullObject
- **Usage:** `Find-Item -Pattern "*.sln"`, `Find-Item -Pattern "*.csproj" -NameFilter "Domain"`, `Find-Item -Pattern "*" -SearchTarget "Directory" -NameFilter "Database" -MaxDownwardDepth 3`

Starting from `-StartPath` (the current directory by default), the search first scans downward up to `-MaxDownwardDepth` levels. If no match is found, it walks up to the parent directory and searches again, repeating until a match is found or `-MaxUpwardDepth` parent levels have been traversed. The first level that yields any matches stops the traversal. When exactly one item matches (or `-SelectFirst` is given) it returns immediately; multiple matches trigger an interactive selection menu via `Resolve-Selection`.

| Parameter           | Description                                                                                                        |
| ------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `-Pattern`          | File or directory pattern to search for, e.g. `*.csproj`, `*.sln`, `*Domain*`. Required.                           |
| `-StartPath`        | Starting path for the search. Defaults to the current directory.                                                   |
| `-MaxUpwardDepth`   | Maximum number of parent directories to traverse upward. Default `5`.                                              |
| `-MaxDownwardDepth` | Maximum depth to recurse downward. Default `5`.                                                                    |
| `-SearchTarget`     | What to search for: `File`, `Directory`, or `Both`. Default `File`.                                                |
| `-NameFilter`       | Additional name filter; matches against the item name for directories, or the containing directory name otherwise. |
| `-SelectFirst`      | Automatically selects the first match without prompting.                                                           |
| `-MenuTitle`        | Custom title for the selection menu when multiple items are found.                                                 |
| `-PromptMessage`    | Custom prompt for the selection menu. Default `"Select an item"`.                                                  |
| `-SearchMessage`    | Custom message shown when the search starts.                                                                       |
| `-SuccessMessage`   | Custom format string for the success message. `{0}` = item name, `{1}` = path.                                     |
| `-ErrorMessage`     | Custom message shown when no items are found.                                                                      |
| `-ReturnFullObject` | Returns the full `FileInfo`/`DirectoryInfo` object instead of the custom result object.                            |

```powershell
# Find a solution file, searching down then up from the current directory
Find-Item -Pattern "*.sln"

# Find .csproj files only within directories whose name contains "Domain"
Find-Item -Pattern "*.csproj" -NameFilter "Domain"

# Find directories named like "Database" up to 3 levels deep
Find-Item -Pattern "*" -SearchTarget "Directory" -NameFilter "Database" -MaxDownwardDepth 3

# Auto-select the first match and get back the raw FileInfo object
$proj = Find-Item -Pattern "*.csproj" -SelectFirst -ReturnFullObject
```

## [Find-NpmBuildCandidates](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-NpmBuildCandidates.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project)'s UI discovery. Walks `-Root` (the git root of the picked API project or of the current folder, or the configured `Projects.<Name>.Ui` folder) up to `-MaxDepth` levels (default 6) for `package.json` files whose `scripts` hold a script matching `-ScriptPattern` (default `build*`, read through [Get-NpmBuildScripts](#get-npmbuildscripts)). It never descends into `node_modules` or a folder whose name starts with a dot (`.git`, a tool's worktree copies of the repository), nor into a folder named in `-Exclude` (the `UiExclude` setting: `e2e` and `docs` by default) at any depth. Returns the matching folders sorted by path, `-Root` first when it is one.
- **Parameters:** -Root, -ScriptPattern, -Exclude, -MaxDepth
- **Usage:** `Find-NpmBuildCandidates -Root "C:\Repos\MyProject" -ScriptPattern "build" -Exclude e2e, docs`

**See also:** [Select-PublishUiFolder](#select-publishuifolder), [Get-NpmScriptPattern](#get-npmscriptpattern)

## [Find-PublishApiProjects](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Find-PublishApiProjects.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Walks `-Path` up to `-MaxDepth` levels (default 6), never entering `bin`, `obj`, `node_modules` or a folder whose name starts with a dot (`.git`, `.vs`, a tool's worktree copies of the repository), for `*.csproj` files and keeps the ones whose `Properties\PublishProfiles` folder holds at least one `*.pubxml`. Returns one record per project, sorted by path: `Name` (the `.csproj` base name), `ProjectFile`, `Path` (its folder) and `Profiles` (the `.pubxml` base names, as-is with spaces, sorted). Returns nothing when no project has a profile or the folder does not exist.
- **Parameters:** -Path, -MaxDepth
- **Usage:** `Find-PublishApiProjects -Path "C:\Repos\MyProject"`

**See also:** [Select-PublishApiProject](#select-publishapiproject)

## [Format-MenuView](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Format-MenuView.ps1)

- **Description:** Builds the screen rows of a menu's option list for [Read-MenuSelection](#read-menuselection), and writes nothing itself. At most `-PageSize` options (15) are shown, and a last row counts the hidden ones (`... 12 more`). While nothing is highlighted these are the first options as [Resolve-Selection](#resolve-selection) printed them. With a highlight every option takes one row, the highlighted one is inverted behind a `>`, a menu that takes several shows `[x]` or `[ ]` in front of each, and the list scrolls around the highlight. Options inside a closed group are left out; a closed group has a `+` and the number of options in it, an open one a `-`. Reads no configuration.
- **Parameters:** -Option, -State, -Width, -Height, -PageSize
- **Usage:** `Format-MenuView -Option $options -State $state -Width 80 -Height 20`

**See also:** [Step-MenuState](#step-menustate), [Split-ConsoleText](#split-consoletext)

## [Format-PublishSummary](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Format-PublishSummary.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Turns the per-profile result records of a run (`Profile`, `Api`, `Ui`, `Status`, `Package`) into aligned table rows indented by two spaces: one record per line, a header line of bracketed column names (`[Profile]`, `[Api]`, ...) first, each with `Text` (the padded row) and `Style` (`Title` for the header, `Success` for an `OK` profile, `Warning` for a `Partial` one, `Error` otherwise), ready for `Write-LogSegments`.
- **Parameters:** -Results
- **Usage:** `Format-PublishSummary -Results $results | ForEach-Object { Write-LogSegments @(@{ Text = $_.Text; Style = $_.Style }) -NoLeadingNewline }`

## [Get-ConfigSetting](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-ConfigSetting.ps1)

- **Description:** Reads one value from the configuration by dotted path (`'Universal.VisibleWindowExclusions'`), returning `-Default` when any segment is absent or the leaf is `$null`, and the configured value verbatim otherwise - `$false`, `0`, an empty string, an empty array and an empty hashtable are real values, not defaults. The one seam every function reads `Configuration.psd1` through: the walk is null-safe at every segment, so no caller writes the `if ($Configuration -and $Configuration.Universal -and ...)` guard. Reads `$global:Configuration` unless `-Configuration` names another source (a function's own `[hashtable]$Configuration` parameter, a test's fake, or `$global:MachineSpecificPaths`). A key containing a dot is reached by passing the segments as separate strings.
- **Parameters:** -Path, -Default, -Configuration
- **Usage:** `@(Get-ConfigSetting -Path 'Universal.VisibleWindowExclusions' -Default @())`, `@(Get-ConfigSetting -Path 'WorkspaceActions' -Default @())`, `Get-ConfigSetting -Path $entry.Solution -Configuration $global:MachineSpecificPaths`

Output is enumerated like any command's, so an array-valued key is wrapped at the call site - `@(Get-ConfigSetting -Path 'Universal.VisibleWindowExclusions' -Default @())` is one element per configured name and zero for an empty list. A single `-Path` string is split on `.`; several strings are taken as literal segments, which is how a browser-group host key such as `claude.ai` is read. An empty segment (`'A..B'`) throws rather than silently reading the wrong key.

| Parameter        | Type       | Default                  | Description                                                                              |
| ---------------- | ---------- | ------------------------ | ---------------------------------------------------------------------------------------- |
| `-Path`          | `string[]` | -                        | Dotted path, or the individual segments when a key contains a dot. Mandatory.           |
| `-Default`       | `object`   | `$null`                  | Returned when the path does not resolve.                                                 |
| `-Configuration` | `object`   | `$global:Configuration`  | The hashtable or object to read. Pass a function's own parameter, a test fake, or the machine-specific paths. |

```powershell
# A list, wrapped at the call site like any command output
$exclusions = @(Get-ConfigSetting -Path 'Universal.VisibleWindowExclusions' -Default @())

# A whole ordered section, so its consumers need no guard
$actions = @(Get-ConfigSetting -Path 'WorkspaceActions' -Default @())
Get-OrderedEntry $actions $workspaceName

# A configuration value that names another value, against a different source
$root = Get-ConfigSetting -Path 'Projects.MyProject.Root' -Configuration $global:MachineSpecificPaths
```

**See also:** [Get-OrderedEntry](#get-orderedentry), [Test-ConfigValue](#test-configvalue), [Confirm-ConfigValue](#confirm-configvalue), [Load-PathConfiguration](bootstrap.md#load-pathconfiguration)

## [Get-DatabaseTypeFromProject](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-DatabaseTypeFromProject.ps1)

- **Description:** Detects the database type of a .NET project by analyzing its project name, project file path, and/or EF Core ModelSnapshot content. Returns `PostgreSQL`, `Oracle`, `SqlServer`, or `Unknown` based on pattern matching. Used by the EF Core migration workflow.
- **Parameters:** -projectName, -projectPath, -snapshotContent
- **Usage:** `Get-DatabaseTypeFromProject -projectName "MyProject.PostgreMigrations"`, `Get-DatabaseTypeFromProject -projectName "MyProject" -snapshotContent $snapshot`

Detection runs in priority order: name and path hints are checked first (`Postgre`/`Npgsql`, `Oracle`, `SqlServer`/`MsSql`). When no hint matches and snapshot content is supplied, the ModelSnapshot text is scanned (`Npgsql`/`PostgreSQL`, `Oracle`, `SqlServer`) for a definitive type. If nothing matches, the function returns `Unknown`.

| Parameter          | Description                                                                         |
| ------------------ | ----------------------------------------------------------------------------------- |
| `-projectName`     | Name of the project to analyze; contains database hints like `Postgre` or `Oracle`. |
| `-projectPath`     | Path to the project file, used as a fallback source of database hints.              |
| `-snapshotContent` | EF Core ModelSnapshot file content used for definitive type detection.              |

```powershell
# Detect from the project name hint
$dbType = Get-DatabaseTypeFromProject -projectName "MyProject.Data.Postgres"
Write-Host "Database: $dbType"   # Output: PostgreSQL

# Fall back to scanning the EF Core ModelSnapshot content
$snapshot = Get-Content "C:\Users\<User>\MyProject\Migrations\ApplicationContextModelSnapshot.cs" -Raw
Get-DatabaseTypeFromProject -projectName "MyProject" -snapshotContent $snapshot
```

## [Get-DbContextFromSnapshot](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-DbContextFromSnapshot.ps1)

- **Description:** Extracts the DbContext class name from an EF Core `*ModelSnapshot.cs` file by parsing its `[DbContext(typeof(...))]` attribute, so the value can be passed to `dotnet ef` via `--context`. Fully-qualified names are reduced to the simple class name (which `dotnet ef` resolves more reliably), and `$null` is returned if the file is missing or no attribute is found. Used by the EF Core migration workflow as the first context-detection source.
- **Parameters:** -SnapshotPath
- **Usage:** `Get-DbContextFromSnapshot -SnapshotPath "<DevRoot>\MyProject\Migrations\MyContextModelSnapshot.cs"`

Reads the snapshot file's raw content and matches the `[DbContext(typeof(...))]` attribute emitted by EF Core. When the captured type is namespace-qualified (contains a dot), only the trailing class name is kept. Together with `Get-DbContextsFromProject`, `Get-EfCoreDbContexts`, and `Resolve-EfMigrationDbContext`, this avoids stale or incorrect `--context` values; the single-snapshot fast path lets `Resolve-EfMigrationDbContext` skip the slow `dotnet ef dbcontext list` design-time build entirely.

| Parameter       | Description                                                    |
| --------------- | -------------------------------------------------------------- |
| `-SnapshotPath` | Full path to the `*ModelSnapshot.cs` file to parse. Mandatory. |

```powershell
# Detect the context name from a migrations project's snapshot
Get-DbContextFromSnapshot -SnapshotPath "<DevRoot>\MyProject\Migrations\MyContextModelSnapshot.cs"
# -> "MyContext"  (or $null if the file is missing or no attribute is found)
```

## [Get-DbContextsFromProject](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-DbContextsFromProject.ps1)

- **Description:** Finds DbContext class names in a C# project directory. Scans `.cs` files (excluding `bin`/`obj`) and returns unique class names that inherit from `DbContext`, including fully-qualified variants when a namespace is available.
- **Parameters:** -ProjectPath
- **Usage:** `Get-DbContextsFromProject -ProjectPath "<DevRoot>\MyProject"`

Recurses the given directory for `*.cs` files, skips anything under `bin` or `obj`, and uses regex to detect classes whose base type is `DbContext` (matching qualified base types like `Microsoft.EntityFrameworkCore.DbContext`). For each match it records the bare class name and, when a `namespace` declaration is present in the file, also the `Namespace.ClassName` form. Results are returned sorted and de-duplicated. A non-existent or non-directory path yields an empty array.

| Parameter      | Description                                       |
| -------------- | ------------------------------------------------- |
| `-ProjectPath` | Path to the project directory to scan. Mandatory. |

```powershell
# Scan a project's source tree for DbContext-derived classes
Get-DbContextsFromProject -ProjectPath "<DevRoot>\MyProject"
```

**See also:** [Helper module](../modules/helper.md)

## [Get-DocsReferenceMarker](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-DocsReferenceMarker.ps1)

- **Description:** Reads the reference marker a documentation page declares about its own entries - an HTML comment that renders as nothing in docsify and on GitHub: `<!-- reference: functions windows/Custom -->`, `<!-- reference: skills -->`, `<!-- reference: guide -->` or `<!-- reference: none -->`. Returns `@{ Kind; Namespace }` for the first well-formed marker anywhere in the page, and `$null` for a missing, unrecognized or malformed one (a `functions` marker without an `<engine>/<area>` namespace, or any other kind carrying one), so a typo cannot quietly opt a page out of checking. Used by `List-Functions` and the Infrastructure function-reference test, which is the point: both must agree exactly on which sovereign pages are a function reference.
- **Parameters:** -Path
- **Usage:** `Get-DocsReferenceMarker -Path "C:\Repo\docs\custom\application.md"`, `(Get-DocsReferenceMarker -Path "C:\Repo\docs\custom\ai.md").Kind`

The `docs/custom/` area is sovereign: a fork puts anything there that is not ready to go upstream, so it holds functions, hand-written Agent Skills and prose side by side. The man-style `## [Name](url)` heading is a documentation convention, not a declaration of type, and treating the shape itself as "this is an exported function" made a skills page silently claim a contract it could not keep. Declaring the contract in the page fixes that and puts ownership where it travels: a page carries its own terms when it moves between repositories, and an engine claims only the namespaces it owns, so a fork tracking more than one upstream never has two engines' rules fighting over the same directory. See the [Custom area docs](../../custom/README.md) for the page-author's view.

**See also:** [List-Functions](#list-functions)

## [Get-DotnetVersionFromTFM](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-DotnetVersionFromTFM.ps1)

- **Description:** Parses a .NET Target Framework Moniker (TFM) such as `net8.0`, `netcoreapp3.1`, `net48`, or `netstandard2.0` and extracts version information. Returns a `PSCustomObject` with `Major`, `Minor`, `Version`, `IsModern`, and `IsFramework` properties, distinguishing modern .NET / .NET Core from legacy .NET Framework and .NET Standard. Returns `$null` for unrecognized TFM strings.
- **Parameters:** -TFM (required)
- **Usage:** `Get-DotnetVersionFromTFM -TFM "net8.0"`, `Get-DotnetVersionFromTFM -TFM "netcoreapp3.1"`, `Get-DotnetVersionFromTFM -TFM "net48"`

The TFM string is matched against a set of patterns. `net<major>.<minor>` (e.g. `net8.0`) and `netcoreapp<major>.<minor>` (e.g. `netcoreapp3.1`) are treated as modern .NET: the parsed major/minor are returned with `IsModern = $true`. A legacy `net<digit><digits>` moniker (e.g. `net48`) yields `Version = "Framework"` with `IsFramework = $true`. A `netstandard*` moniker yields `Version = "Standard"`. Anything else returns `$null`.

| Parameter | Description                                                                                                          |
| --------- | -------------------------------------------------------------------------------------------------------------------- |
| `-TFM`    | The target framework moniker string to parse (e.g. `net8.0`, `netcoreapp3.1`, `net48`, `netstandard2.0`). Mandatory. |

```powershell
# Parse a modern .NET TFM and read back the version flags
$info = Get-DotnetVersionFromTFM -TFM "net8.0"
Write-Host "Version: $($info.Version), IsModern: $($info.IsModern)"

# Legacy .NET Framework moniker -> Version "Framework", IsFramework $true
Get-DotnetVersionFromTFM -TFM "net48"
```

## [Get-EfCoreDbContexts](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-EfCoreDbContexts.ps1)

- **Description:** Runs `dotnet ef dbcontext list` for the provided migration/startup project pair and parses the output into unique, design-time discoverable DbContext names. Returns an empty array when discovery fails.
- **Parameters:** -ProjectPath, -StartupProjectPath, -WorkingDirectory
- **Usage:** `Get-EfCoreDbContexts -ProjectPath "src\MyProject.Migrations" -StartupProjectPath "src\Api" -WorkingDirectory "<DevRoot>\MySolution"`

One of the EF Core context discovery helpers used by `EfCoreMigrationWizard`. It changes to `WorkingDirectory` (typically the solution root), invokes `dotnet ef dbcontext list` against the project/startup pair, and filters the raw `dotnet ef` output (build messages, timestamps, status lines) down to bare context names, returning them sorted and de-duplicated. If the working directory does not exist or the command fails, it returns an empty array rather than throwing.

| Parameter             | Description                                                     |
| --------------------- | --------------------------------------------------------------- |
| `-ProjectPath`        | Migration project path passed to `--project`.                   |
| `-StartupProjectPath` | Startup project path passed to `--startup-project`.             |
| `-WorkingDirectory`   | Directory where `dotnet ef` runs (typically the solution root). |

```powershell
# List design-time discoverable DbContexts for a migration/startup pair
Get-EfCoreDbContexts -ProjectPath "src\MyProject.Migrations" `
                     -StartupProjectPath "src\Api" `
                     -WorkingDirectory "<DevRoot>\MySolution"
```

**See also:** [Resolve-EfMigrationDbContext](#resolve-efmigrationdbcontext)

## [Get-EfCurrentDatabaseType](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-EfCurrentDatabaseType.ps1)

- **Description:** Detects the active database provider from a solution's appsettings. Locates the API/Web/Startup appsettings file (preferring `appsettings.Development.json`, then `appsettings.json`) and reads the `DatabaseConfiguration` section to determine which provider is enabled, returning `"PostgreSQL"`, `"Oracle"`, `"SqlServer"`, or `$null` when it cannot be determined. Used by EfCoreMigrationWizard.
- **Parameters:** -SolutionRoot
- **Usage:** `Get-EfCurrentDatabaseType -SolutionRoot "C:\src\MySolution"`

Recursively scans `SolutionRoot` for `appsettings*.json` files whose containing directory matches `Api`, `Web`, or `Startup`, then picks the highest-priority match. It parses that file's `DatabaseConfiguration` section and returns the provider whose flag is `$true` (`UseNpgSql` -> PostgreSQL, `UseOracle` -> Oracle, `UseSqlServer` -> SqlServer). If no settings file is found, the file cannot be parsed, or no flag is set, it returns `$null`.

| Parameter       | Description                                                                     |
| --------------- | ------------------------------------------------------------------------------- |
| `-SolutionRoot` | Absolute path to the solution root to search for appsettings files. (Mandatory) |

```powershell
# Detect the configured provider for a solution
$active = Get-EfCurrentDatabaseType -SolutionRoot "C:\src\MySolution"

# Branch on the result ($null when undetermined)
if ($active -eq "PostgreSQL") { "Using Npgsql" }
```

**See also:** [EfCoreMigrationWizard](workflow.md#efcoremigrationwizard)

## [Get-EfMigrations](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-EfMigrations.ps1)

- **Description:** Lists the EF Core migration `.cs` files in a migrations folder, sorted by name (which, because the files are timestamp-prefixed, is chronological order). Excludes the generated `*.Designer.cs` and `*Snapshot.cs` files, and returns an empty array when the folder is missing or contains no migrations. Used by the EF Core migration wizard.
- **Parameters:** -MigrationFolderPath
- **Usage:** `Get-EfMigrations -MigrationFolderPath "<DevRoot>\MyProject\Domain.PostgreMigrations\Migrations"`

Returns an array of `FileInfo` objects for the migration files so callers can index into it (for example, taking `[-1]` to get the most recent migration). Because the result is wrapped in `@()`, an empty folder yields a 0-length array rather than `$null`, making the output safe to enumerate or index-check directly.

| Parameter              | Description                                                                                                                      |
| ---------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `-MigrationFolderPath` | Full path to the folder that holds the migration files. Accepts an empty string; a missing or empty path returns an empty array. |

```powershell
# List migrations chronologically and grab the most recent one
$migrations = Get-EfMigrations -MigrationFolderPath "<DevRoot>\MyProject\Domain.PostgreMigrations\Migrations"
$last = $migrations[-1]
```

## [Get-FilteredParams](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-FilteredParams.ps1)

- **Description:** Filters a parameter hashtable to include only the parameters accepted by a target command. Extracts the valid parameter names from the target command and returns the matching subset, enabling safe parameter forwarding (e.g., splatting). Returns the original hashtable unchanged if the target command cannot be found.
- **Parameters:** -CommandName, -Params
- **Usage:** `Get-FilteredParams -CommandName "Get-Item" -Params @{ Path = "file.txt"; Size = 100; Invalid = "xyz" }`

| Parameter      | Description                                                   |
| -------------- | ------------------------------------------------------------- |
| `-CommandName` | Name of the target command whose parameters to match against. |
| `-Params`      | Hashtable of parameters to filter.                            |

```powershell
# Build a parameter set that may contain keys the target command doesn't accept
$all_params = @{ Path = "file.txt"; Size = 100; Invalid = "xyz" }

# Keep only the keys Get-Item actually accepts -> @{ Path = "file.txt" }
$filtered = Get-FilteredParams -CommandName "Get-Item" -Params $all_params

# Safely splat the filtered set into the target command
Get-Item @filtered
```

## [Get-FunctionFileBundle](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-FunctionFileBundle.ps1)

- **Description:** Returns the files a module loader (or the profile) should dot-source for a set of function files: one cached bundle of all of them when it can, the files themselves otherwise. Each dot-sourced file costs about 7-8 ms whatever its size, so a module of 80 files loads several times faster from one joined file. The bundle lives at `Bundles\<Name>.ps1` in the cache folder of `-Source` ([Get-WinuXCachePath](#get-winuxcachepath)) and starts with its key: a SHA-256 over the full name, length and last-write time of every file, in order, and of this function's own file, so adding, removing, renaming or editing a file (or a new version of this function) rebuilds it, and checking a fresh bundle reads one line. Each file keeps its text with one change: `$PSScriptRoot` becomes `$('<that file's folder>')`, so a function that locates the repository from its own folder finds the same place as when dot-sourced on its own; each file's section starts with a `# ---- <file name>` line. A bundle is written to a temporary file and moved over the old one in one step, so shells starting together never read a half-written bundle. The files themselves are returned when `WINUX_NO_MODULE_CACHE` is `1` (error positions, breakpoints and coverage then point at the real files), when there is at most one file, when the bundle cannot be read or written, and when the joined text does not parse (a file holding that variable's name inside a single-quoted string would be changed by the rewrite), in which case nothing is written. Dot-sourcing stays with the caller, since a file dot-sourced inside this function would define its functions in this function's scope. The accepted cost: an error raised inside a bundled function reports the bundle file and its line.
- **Parameters:** -File, -Name, -Source, -CacheRoot
- **Usage:** `foreach ($file in (Get-FunctionFileBundle -File $Functions -Name MyModule -Source $modules)) { . $file }`

Every module loader and every group of function files the profile dot-sources goes through it, one bundle per module and one per profile stage, so a skipped stage loads nothing. None of them calls it directly: they dot-source the shared loader script `Modules\Helper\Import-FunctionFiles.ps1` in one line each. A module\'s whole `.psm1` loader is `. (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Helper\Import-FunctionFiles.ps1") -Module $PSScriptRoot` (every file of its `Functions` folder, each exported), and a profile stage loads the few functions it needs with `. $ImportFunctionFiles -Bundle "ProfilePowerPlan" -From "System" -Function "Get-ChassisType", "Test-PowerPlan"`. It is a dot-sourced script, not a function, because what a function dot-sources is gone when it returns; its parameters carry names nothing else uses and are removed at the end, so it leaves no variable behind in the module or the session.

**See also:** [Get-WinuXCachePath](#get-winuxcachepath)

## [Get-MenuRow](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-MenuRow.ps1)

- **Description:** Returns the 0-based positions of the menu options that are not inside a closed group. An option followed by deeper ones is a group, and what is below it shows only while the group and every group around it are open. Used by [Step-MenuState](#step-menustate), [Format-MenuView](#format-menuview) and [Read-MenuSelection](#read-menuselection). Reads no configuration.
- **Parameters:** -Depth (the indent of every option), -Open (positions of the open groups; `$null` shows every option)
- **Usage:** `Get-MenuRow -Depth 0, 1, 1, 0 -Open @()`

## [Get-NpmBuildScripts](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-NpmBuildScripts.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Reads the `scripts` object of a `package.json` (the file, or the folder holding it) and returns the script names matching the wildcard `-Pattern` (default `build*`), sorted. Returns nothing when the file is missing, unreadable or has no scripts.
- **Parameters:** -Path, -Pattern
- **Usage:** `Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI"`, `Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI" -Pattern "build:*"`

## [Get-NpmScriptPattern](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-NpmScriptPattern.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project)'s npm discovery. Reads the script name out of an `npm run <script>` (or `npm run-script <script>`) template and turns its `{Token}` placeholders into `*`, so `npm run build:{Profile}` gives `build:*` and `npm run build -- --mode {Profile}` gives `build`. Returns `$null` when the template is not an npm run command, since a custom command cannot name a script to look for.
- **Parameters:** -Command
- **Usage:** `Get-NpmScriptPattern -Command "npm run build:{Profile}"`

## [Get-OrderedEntry](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-OrderedEntry.ps1)

- **Description:** Looks one entry up by name in an ordered configuration section - the lookup counterpart of `Get-OrderedNames`, which returns the menu. Accepts both shapes: the ordered array of single-key hashtables and, for a fork that has not migrated, a plain hashtable, so a consumer reads its entry the same way whichever shape the configuration has. Name matching is case-insensitive and the first match wins, so a section that lists a name twice behaves like the file reads, top to bottom. Returns `$null` when the section is empty or the name is not configured; the caller decides what an unconfigured entry means.
- **Parameters:** -Section (accepts `$null`), -Name
- **Usage:** `Get-OrderedEntry $Configuration.WorkspaceActions "WinuX"`, `Get-OrderedEntry $Configuration.WakeOnLanConfig "Backup Server"`

## [Get-OrderedNames](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-OrderedNames.ps1)

- **Description:** Returns the entry names of an ordered configuration section, in configuration order - the read side of the repository's one ordering rule, "order is where you write it". An ordered section is an array of single-key hashtables where each item's single key is the entry name and its value is the entry; the section cannot be a plain hashtable and keep its order, because `Import-PowerShellDataFile` returns a `System.Collections.Hashtable` and key order is lost at load time. A plain hashtable is still accepted so an unmigrated fork keeps working, and its keys come back sorted. A bare non-empty string item in the array names itself (an entry with no value); `$null` returns an empty array. Nothing is warned about here: `Test-ConfigurationSchema` is the one place that reports an ordered section written as a hashtable, once at load, instead of every menu repeating it.
- **Parameters:** -Section (accepts `$null`)
- **Usage:** `Get-OrderedNames $Configuration.WorkspaceActions`, `OptionList = @(Get-OrderedNames $Configuration.AcrobatPdfGroups)`

## [Get-PowerShellFunctionDependencies](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PowerShellFunctionDependencies.ps1)

- **Description:** Analyzes a PowerShell function to discover its dependencies using the AST (Abstract Syntax Tree). Parses the function's script block to identify every command it calls and categorizes them into BuiltIn (PowerShell cmdlets), Module (external modules), Custom (functions from the WinuX modules), and Unknown (unresolved commands), and also collects any `global:` variable references. With `-Recursive` it walks the custom dependencies of those custom functions as well.
- **Parameters:** -FunctionName, -Recursive
- **Usage:** `Get-PowerShellFunctionDependencies -FunctionName "MyFunction"`, `Get-PowerShellFunctionDependencies -FunctionName "MyFunction" -Recursive`

Resolves each discovered command with `Get-Command` and buckets it by source: empty source means a built-in cmdlet, a source matching one of the repository's custom modules (Application, Bootstrap, Git, Helper, System, Workflow) is treated as a Custom dependency, anything else is an external Module dependency, and commands that fail to resolve land in Unknown. Returns a hashtable with `BuiltIn`, `Module`, `Custom`, `Unknown`, and `GlobalVariables` keys; each `Custom` item carries `Command`, `Module`, `Definition` and `ScriptPath`. Returns `$null` (with a warning) when the function cannot be found. Already-processed functions are tracked in a module-scoped list to prevent infinite recursion loops; the list is not reset between calls (only `Create-Executable` resets it), so a repeat call for an already-analysed function returns `$null`.

| Parameter       | Description                                                                   |
| --------------- | ----------------------------------------------------------------------------- |
| `-FunctionName` | The name of the function to analyze (mandatory).                              |
| `-Recursive`    | Recursively analyzes the dependencies of any custom functions that are found. |

```powershell
# Analyze a single function's direct dependencies
Get-PowerShellFunctionDependencies -FunctionName "MyFunction"

# Analyze a function and all of its custom dependencies recursively
Get-PowerShellFunctionDependencies -FunctionName "MyFunction" -Recursive
```

## [Get-PublishPartVersion](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PublishPartVersion.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project), the source of the `{Version}` token. Reads the version of one part: for a .NET project file (`.csproj` and the like) the first non-empty `<Version>` of a `PropertyGroup`, for a `package.json` its `version` property. Only the file itself counts - a version set elsewhere (`Directory.Build.props`) is not followed, and `VersionPrefix` / `VersionSuffix` are not read. Returns the trimmed version string, or `$null` when the path is empty, the file does not exist or cannot be parsed, or it names no version; it never throws. [Publish-Project](#publish-project) passes the two results to [Resolve-PublishPackageLayout](#resolve-publishpackagelayout) as `-ApiVersion` and `-UiVersion`.
- **Parameters:** -Path
- **Usage:** `Get-PublishPartVersion -Path "C:\Repos\MyProject\api\src\Api\Api.csproj"`, `Get-PublishPartVersion -Path "C:\Repos\MyProject\ui\package.json"`

## [Get-PublishPathTokens](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PublishPathTokens.ps1)

- **Description:** Returns the hashtable of path tokens that [Expand-PublishName](#expand-publishname) accepts next to `{Profile}`, `{Project}`, `{Part}` and `{Date}`: `{Desktop}` (`Universal.Desktop`, else the Desktop shell folder), `{Dev}` and `{User}` (the `BasePaths` of the current machine type, environment variables expanded), `{MachineType}`, `{RepoRoot}` (the WinuX repository root) and `{AppData}`. A token whose value is unknown on this machine is left out, so a name that uses it fails with the unknown-token error instead of writing a literal `{Dev}` folder.
- **Parameters:** -Configuration
- **Usage:** `Get-PublishPathTokens`

**See also:** [Expand-PublishName](#expand-publishname), [Placeholder System](../configuration/placeholder-system.md)

## [Get-PublishProjectSettings](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PublishProjectSettings.ps1)

- **Description:** Returns the merged [Publish-Project](#publish-project) settings for one project as a hashtable. Three layers, later wins, key by key: the built-in defaults (the values `Configuration.psd1` ships), `PublishProject.Defaults`, and the project's entry in the ordered `PublishProject.Projects` list (looked up with [Get-OrderedEntry](#get-orderedentry), so a plain hashtable works too). Besides every `Defaults` key the result holds `UiBuildExplicit` (`$true` when the project's own entry sets `UiBuild`, which then runs as-is), `DefaultUiBuild` (the `UiBuild` of the defaults layers, the fallback when the project's own `UiBuild` has no template for a profile), `BasePath` (the optional dot path of the project's node in the machine-specific paths) and `Configured` (`$true` when the project has an entry). List keys (`UiProfiles`, `UiExclude`, `ApiKeep`, `ApiPrune`, `UiRequire`) given as one string become arrays. An invalid `ZipLayout` or `NameTransform` and a non-boolean `Archive` throw.
- **Parameters:** -Project, -Configuration
- **Usage:** `Get-PublishProjectSettings -Project "MyProject"`, `Get-PublishProjectSettings`

**See also:** [Publish-Project](#publish-project), [PublishProject configuration](../configuration/configuration-reference.md#publish-project)

## [Get-PublishUiProfiles](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PublishUiProfiles.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Matches each `UiProfiles` glob (default `env\.env.*` and `.env.*`) inside the UI folder and turns every file name `.env.<Profile>` into `<Profile>`. The local and development files are never profiles: `.env`, `.env.development`, `.env.local` and any `.env.*.local` are left out. Returns the unique profile names, sorted; nothing when the UI has no env files (a script-per-environment UI) or the folder does not exist.
- **Parameters:** -UiPath, -Patterns
- **Usage:** `Get-PublishUiProfiles -UiPath "C:\Repos\MyProject-UI" -Patterns "env\.env.*", ".env.*"`

## [Get-PubxmlBuildConfiguration](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PubxmlBuildConfiguration.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Reads `<ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml` and returns the text of its first `<LastUsedBuildConfiguration>` element, trimmed (`Release`, `Debug` or a configuration of the project's own). Visual Studio builds a profile in that configuration; the dotnet CLI does not read the element and picks its own default, which is `Debug` for a project that targets a framework older than `net8.0`, so [Invoke-PublishApiPart](#invoke-publishapipart) passes it to `dotnet publish` itself. Returns `$null` when the file is missing, cannot be parsed or names no configuration ([Publish-Project](#publish-project) then builds `Release`).
- **Parameters:** -ProjectFile, -Profile
- **Usage:** `Get-PubxmlBuildConfiguration -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "my-client-test"`

## [Get-PubxmlEnvironmentName](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PubxmlEnvironmentName.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Reads `<ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml` and returns the text of its first `<EnvironmentName>` element, trimmed. A publish profile's name and the environment it publishes for can differ (a profile `My Client Test` publishing for `my-client-test`), and the environment is what names the `appsettings.<Environment>.json` file the published app reads, so [Publish-Project](#publish-project) uses it as the `{Environment}` token of `ApiKeep`, `ApiMarker`, `UiBuild` and `UiRequire` ([Invoke-PublishApiPart](#invoke-publishapipart) reads it itself when called without `-Environment`). Returns `$null` when the file is missing, cannot be parsed or sets no `EnvironmentName`.
- **Parameters:** -ProjectFile, -Profile
- **Usage:** `Get-PubxmlEnvironmentName -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "My Client Test"`

## [Get-PubxmlPublishMethod](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PubxmlPublishMethod.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Reads `<ProjectDir>\Properties\PublishProfiles\<Profile>.pubxml` and returns the text of its first `<WebPublishMethod>` element, trimmed: `FileSystem` for a profile that publishes into a folder, `MSDeploy`, `FTP`, `ZipDeploy` and the like for one that sends the output to a server. [Publish-Project](#publish-project) packages `FileSystem` profiles only, so that building a package never deploys anything: `dotnet publish` runs a profile's own method, and an output folder does not stop a Web Deploy. Returns `$null` when the file is missing, cannot be parsed or sets no `WebPublishMethod` (`dotnet publish` then writes to a folder).
- **Parameters:** -ProjectFile, -Profile
- **Usage:** `Get-PubxmlPublishMethod -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "my-client-test"`

## [Get-PwshPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-PwshPath.ps1)

- **Description:** Returns a `pwsh.exe` path that keeps working after PowerShell updates, for the PowerShell that runs the current shell. Installed from the MSI (or a zip, or anywhere outside `WindowsApps`) that is its own `pwsh.exe` under `$PSHOME`. Installed as the MSIX package, it is the package's version-free app execution alias `%LOCALAPPDATA%\Microsoft\WindowsApps\<PackageFamilyName>\pwsh.exe`, then the shared alias `%LOCALAPPDATA%\Microsoft\WindowsApps\pwsh.exe`. Falls back to the first `pwsh` on PATH, and last to `pwsh.exe` under `-PowerShellHome`.
- **Parameters:** -PowerShellHome
- **Usage:** `Get-PwshPath`, `Get-PwshPath -PowerShellHome 'C:\Program Files\PowerShell\7'`

From PowerShell 7.7.0 winget ships PowerShell only as an MSIX package. Its `$PSHOME` is a versioned folder such as `C:\Program Files\WindowsApps\Microsoft.PowerShell_7.7.0.0_x64__8wekyb3d8bbwe`, which the next update removes, so a path built from `$PSHOME` and stored somewhere (a scheduled task) stops working after the update. The family alias names the package but no version: it survives updates, and it never starts the PowerShell LTS package or the MSI by mistake when several are installed side by side. A process started right away (a new tab, a hidden shell) can keep using `$PSHOME`; anything registered to run later should use this function. [Set-StartupTasks](bootstrap.md#set-startuptasks) builds its scheduled tasks with it.

| Parameter         | Description                                                                     |
| ----------------- | ------------------------------------------------------------------------------- |
| `-PowerShellHome` | The installation folder to resolve from. Defaults to `$PSHOME`.                  |

```powershell
# C:\Program Files\PowerShell\7\pwsh.exe in an MSI shell,
# ...\AppData\Local\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe in an MSIX shell
Get-PwshPath
```

**See also:** [Set-StartupTasks](bootstrap.md#set-startuptasks), [Get-ShellProcessName](#get-shellprocessname)

## [Get-RepositoryName](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-RepositoryName.ps1)

- **Description:** Extracts the repository name from a Git URL. Parses `http(s)://`, `git://`, `git@host:` SSH and other `user@host:` SCP-style Git URLs, stripping any `.git` suffix to return just the repo name (`ssh://` URLs are not recognized). A helper used by `Initialize-Repository` and `Update-Repositories` (the standalone `Install-Bootstrap.ps1` carries its own copy); returns an empty string (with a `Write-LogError` message) on empty input or an unsupported URL format.
- **Parameters:** -RepositoryUrl
- **Usage:** `Get-RepositoryName -RepositoryUrl "https://github.com/user/MyRepo.git"`, `Get-RepositoryName -RepositoryUrl "git@github.com:user/MyRepo.git"`

| Parameter        | Description                                                                                                      |
| ---------------- | ---------------------------------------------------------------------------------------------------------------- |
| `-RepositoryUrl` | The Git repository URL to parse (e.g. `https://github.com/user/MyRepo.git` or `git@github.com:user/MyRepo.git`). |

```powershell
# HTTPS URL -> MyRepo
$name = Get-RepositoryName -RepositoryUrl "https://github.com/user/MyRepo.git"
Write-Host "Repo: $name"  # Output: MyRepo

# SCP-style / SSH URL -> MyRepo
Get-RepositoryName -RepositoryUrl "git@github.com:user/MyRepo.git"
```

## [Get-RepositoryPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-RepositoryPath.ps1)

- **Description:** Resolves the repository's key directories without hardcoding folder depth. Walks upward from a starting directory until it finds the folder that holds `Configuration.psd1` (always `...\Windows\PowerShell`), then returns the `PowerShell` root, the `Modules` root, and the `Repo` root derived from that landmark. Because the search is anchored on a real file rather than a count of parent folders, call sites keep working even when moved to a different depth. Replaces the fragile `Split-Path`/`..\..\..` chains formerly duplicated across the profile, `Initialize-Configuration`, and every test file.
- **Parameters:** -StartPath
- **Usage:** `(Get-RepositoryPath).Modules`, `Get-RepositoryPath -StartPath $PSScriptRoot`

| Parameter    | Description                                                                                                                                                                                                                         |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-StartPath` | Directory to begin the upward search from. Defaults to this function's own location, which resolves the repository the Helper module was loaded from. Pass the caller's `$PSScriptRoot` to anchor the search on the caller instead. |

Returns a `[pscustomobject]` with three properties: `PowerShell` (the folder containing `Configuration.psd1`), `Modules` (`<PowerShell>\Modules`), and `Repo` (two levels above `PowerShell`). Throws if no `Configuration.psd1` is found in any parent of `-StartPath`.

```powershell
# From anywhere inside the repo - resolve the custom module root
$modules = (Get-RepositoryPath).Modules

# Anchor the search on the CALLER (e.g. a function that may run from a sandbox)
$paths = Get-RepositoryPath -StartPath $PSScriptRoot
$config = Join-Path -Path $paths.PowerShell -ChildPath "Configuration.psd1"
```

## [Get-RpcRetryPolicy](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-RpcRetryPolicy.ps1)

- **Description:** Centralizes the RPC safety pattern used by VirtualDesktop-heavy workflows. Returns a hashtable of shared retry defaults (`MaxAttempts`, `InitialDelayMs`) and runs an RPC preflight via `Test-RpcServerHealth` (service-status by default, or a live in-process probe of the session's VirtualDesktop COM state with `-Probe`), triggering `Repair-RpcServer` when unhealthy before callers continue. Called directly by `Invoke-VirtualDesktopOperation` (its `-Probe` path, which is how `Remove-VirtualDesktops`, `Ensure-VirtualDesktops` and `Set-WorkspaceWindowLayout` reach it) and by `Initialize-WorkspaceWindowLayoutRerun`, to avoid duplicated preflight/recovery boilerplate.
- **Parameters:** -OperationLabel (default: "operation"), -MaxAttempts (default: 3), -InitialDelayMs (default: 200), -Probe
- **Usage:** `$rpcPolicy = Get-RpcRetryPolicy -OperationLabel "desktop cleanup"`, `Get-RpcRetryPolicy -Probe`

Always returns a hashtable with `MaxAttempts` and `InitialDelayMs` (each floored to a minimum of 1), so callers can feed consistent retry settings into `Invoke-WithRetry`. The preflight and recovery steps are best-effort: they run only when `Test-RpcServerHealth` and `Repair-RpcServer` are available, so the policy is still returned even if those helpers are missing.

| Parameter         | Description                                                                                                                      |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `-OperationLabel` | Human-readable operation label shown in preflight output. Default `"operation"`.                                                 |
| `-MaxAttempts`    | Maximum retry attempts callers should use for `Invoke-WithRetry`. Default `3`.                                                   |
| `-InitialDelayMs` | Initial retry delay in milliseconds for `Invoke-WithRetry`. Default `200`.                                                       |
| `-Probe`          | Preflight uses `Test-RpcServerHealth -Probe` to verify live RPC endpoint responsiveness instead of only checking service status. |

```powershell
# Get shared retry defaults and run a status-based RPC preflight
$rpcPolicy = Get-RpcRetryPolicy -OperationLabel "desktop cleanup"
$rpcMaxAttempts = $rpcPolicy.MaxAttempts
$rpcInitialDelayMs = $rpcPolicy.InitialDelayMs

# Use a live endpoint probe instead of only checking service status
$rpcPolicy = Get-RpcRetryPolicy -Probe
```

## [Get-ShellProcessName](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-ShellProcessName.ps1)

- **Description:** Names the processes that are the Windows shell itself or that host other applications' windows - `explorer`, `ApplicationFrameHost`, `TextInputHost`, `ShellExperienceHost`, `StartMenuExperienceHost`, `SearchHost`, `SearchApp`, `LockApp`, `sihost`, `dwm`. The one list no cleanup, teardown or ownership claim may reach for: `Get-VisibleWindowProcess` never reports them and a plain `Open-Workspace` never adopts their windows. Both read it from here rather than carrying a copy.
- **Usage:** `Get-ShellProcessName`

**See also:** [Get-VisibleWindowProcess](system.md#get-visiblewindowprocess), [Get-WorkspaceOpenDelta](workflow.md#get-workspaceopendelta)

## [Get-TargetTerminalWindow](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TargetTerminalWindow.ps1)

- **Description:** Locates a specific Windows Terminal window from an optional `IntPtr` handle, or returns the first available Windows Terminal window when no handle is given (or no window matches the supplied handle). Returns nothing when no Windows Terminal window is open.
- **Parameters:** -TerminalWindowHandle
- **Usage:** `Get-TargetTerminalWindow`, `Get-TargetTerminalWindow -TerminalWindowHandle $handle`

Enumerates the Windows Terminal windows via [Get-WindowsTerminalWindow](#get-windowsterminalwindow), so Windows Terminal's own helper windows are never returned. If `-TerminalWindowHandle` is provided and a window with that handle exists, that window object is returned; otherwise the function falls back to the first Windows Terminal window found. No other WinuX function currently calls it; it is exported for interactive and script use.

| Parameter               | Description                                                                                                                                 |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `-TerminalWindowHandle` | Optional `System.IntPtr` handle of the target window. Defaults to `IntPtr.Zero`, which returns the first available Windows Terminal window. |

```powershell
# Get the first available Windows Terminal window
$termWin = Get-TargetTerminalWindow
Write-Host "Terminal handle: $($termWin.Handle)"

# Resolve a specific window by its handle
$termWin = Get-TargetTerminalWindow -TerminalWindowHandle $handle
```

## [Get-TerminalTabSnapshot](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TerminalTabSnapshot.ps1)

- **Description:** Captures the tab titles of every open Windows Terminal window as a hashtable keyed by window handle, so two calls can be differenced to learn which tabs a flow actually created. Terminal tabs are not top-level windows, so a before/after diff of window handles cannot see them at all - opening three project tabs in an existing window changes no handle.
- **Parameters:** -EnsureVisible
- **Usage:** `Get-TerminalTabSnapshot`, `Get-TerminalTabSnapshot -EnsureVisible`

Keys are **`Int64`** (`IntPtr.ToInt64`), and that matters when reading one back: a hashtable lookup is type-exact, so indexing with a bare `407` literal is an `Int32` lookup that matches nothing and quietly answers `$null` rather than failing. Index with `[int64]` (or with a key taken from the snapshot itself). [Get-WorkspaceOpenDelta](workflow.md#get-workspaceopendelta) normalises whatever key type its `-ExistingTerminalTabs` map arrives with for exactly this reason - unnormalised, a mismatch would make every tab on screen look newly created.

Walks every `WindowsTerminal` window and reads its tab strip through [Get-WindowsTerminalTabTitles](#get-windowsterminaltabtitles) (UI Automation - no focus change, no synthesized keystrokes). Windows whose tabs cannot be read are **omitted entirely** rather than recorded with no tabs: `Get-WindowsTerminalTabTitles` returns `$null` (never an empty array) for exactly that case, and an empty entry would make every one of that window's tabs look newly created the next time the snapshot is differenced.

A terminal is unreadable whenever its virtual desktop is not the visible one, because Windows Terminal composes its tab strip only while the desktop is on screen. That is the normal state at the end of a workspace open - the layout pass has just moved the terminal onto one of the workspace's own desktops - so a snapshot taken then sees nothing and the workspace's tabs become untrackable. `-EnsureVisible` closes that hole via [Ensure-DesktopVisible](window.md#ensure-desktopvisible), briefly bringing an unreadable terminal's desktop up and restoring the view afterwards (even if a read throws). It costs a desktop switch, so callers that only need whatever is readable right now should leave it off; a terminal already on screen never triggers one. Used by `Open-Workspace` twice - plain, before its actions, and again with `-EnsureVisible` right before its layout action parks the terminal elsewhere, which is what spares the end of the open a desktop switch - and by [Get-WorkspaceOpenDelta](workflow.md#get-workspaceopendelta) as the fallback when no such pre-capture was handed to it.

| Parameter         | Description                                                                                                                                       |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-EnsureVisible`  | Bring an unreadable terminal's virtual desktop on screen long enough to read its tabs, then restore whichever desktop was showing to begin with.   |

```powershell
# Which tabs did this flow create?
$before = Get-TerminalTabSnapshot
Open-Project MyProject
$after = Get-TerminalTabSnapshot

# Read terminals the workspace layout has already parked on other virtual desktops
$after = Get-TerminalTabSnapshot -EnsureVisible
```

**See also:** [Get-WindowsTerminalTabTitles](#get-windowsterminaltabtitles), [Ensure-DesktopVisible](window.md#ensure-desktopvisible), [Get-WorkspaceOpenDelta](workflow.md#get-workspaceopendelta)

## [Get-TranscriptFileName](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TranscriptFileName.ps1)

- **Description:** Helper of [Get-VideoTranscript](#get-videotranscript): names the transcript file of a video. Returns the file name (no folder) `<name>_<yyyyMMdd>_<HHmmss>.md`, stamped with the local time of the call. `<name>` is `-Title` made safe for a file name: the characters `\ / : * ? " < > |` and control characters are dropped, whitespace is collapsed to single spaces, dots and spaces are trimmed from both ends and the result is cut to 120 characters. A title with nothing left is replaced by `-Id`, and by `transcript` when that is empty too. A name `-Folder` already holds is never returned: `_2`, `_3` and so on is appended to the stamp until the name is free. A folder that does not exist holds no file, and nothing is created. Reads no configuration.
- **Parameters:** -Title (the title of the video), -Id (the id of the video, the name when the title has no usable character), -Folder (mandatory: the folder the file is going to be written to)
- **Usage:** `Get-TranscriptFileName -Title "My Video: Part 1/2?" -Id "VIDEO_ID" -Folder $outputFolder`

**See also:** [Get-VideoTranscript](#get-videotranscript)

## [Get-TranscriptHeader](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TranscriptHeader.ps1)

- **Description:** Pure helper of [Get-VideoTranscript](#get-videotranscript): builds the header lines of a transcript from the video metadata. Returns the title as a `# ` heading, an empty line, a list that says where the text came from, and a closing empty line. The list holds, in this order and each only when the metadata has it: `- Channel:` (`channel`), `- URL:` (`webpage_url`, else `-Url`; always present), `- Video ID:` (`id`) and `- Uploaded:` (`upload_date`, `yyyyMMdd` in the metadata, written as `yyyy-MM-dd`; a date in any other shape is left out). Reads no configuration.
- **Parameters:** -Info (mandatory: the parsed video metadata), -Url (the link the command was called with, used when the metadata names none)
- **Usage:** `Get-TranscriptHeader -Info $info -Url $Url`

**See also:** [Get-VideoTranscript](#get-videotranscript)

## [Get-TranscriptSettings](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TranscriptSettings.ps1)

- **Description:** Returns the merged [Get-VideoTranscript](#get-videotranscript) settings for one site as a hashtable with exactly five keys: `OutputRoot`, `Language`, `IncludeHeader`, `ParagraphGapSeconds` and `ParagraphMaxWords`. Three layers, later wins, key by key: the built-in defaults (the values `Configuration.psd1` ships: `""`, `"en"`, `$true`, `2`, `120`), the top-level keys of the `Transcript` section, and the site block of that section whose name matches `-Site`. A site block is any hashtable-valued key of the section; its name is compared case-insensitively with the site name the caption tool reports (a `YouTube` block matches the site name `Youtube`), and it may set any of the five settings. A site with no block, and a `$null` or empty `-Site`, get the top-level values. Keys other than the five, and keys set to `$null`, are ignored, and so is an empty value in a site block: a site block overrides a value, it cannot blank one. A non-boolean `IncludeHeader`, an empty `Language`, a `ParagraphGapSeconds` that is not a number from 0 to 3600 and a `ParagraphMaxWords` that is not a whole number from 1 to 100000 throw. In the result `Language` is trimmed, `ParagraphGapSeconds` is a `[double]` and `ParagraphMaxWords` an `[int]`.
- **Parameters:** -Site (the site name the caption tool reports; `$null` or empty for the top-level values only), -Configuration (defaults to `$global:Configuration`)
- **Usage:** `Get-TranscriptSettings -Site "Youtube"`, `Get-TranscriptSettings`

**See also:** [Get-VideoTranscript](#get-videotranscript), [Transcript configuration](../configuration/configuration-reference.md#video-transcript)

## [Get-TranscriptStats](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TranscriptStats.ps1)

- **Description:** Pure helper of [Get-VideoTranscript](#get-videotranscript), for the line that reports the saved file: sums a transcript up as its word count and the length of the video. Returns `<n> words` (`1 word` for one), followed by `, <length>` when `-DurationSeconds` is more than zero: `m:ss` below an hour, `h:mm:ss` from an hour on, fractions of a second dropped. The words are those of the text alone: empty lines and chapter headings (lines that start with `## `) are not counted, so the transcript body is what to pass, not the header. `$null` and empty `-Lines` count as no words. Reads no configuration.
- **Parameters:** -Lines (the body lines of the transcript), -DurationSeconds (the length of the video in seconds, default 0: left out)
- **Usage:** `Get-TranscriptStats -Lines $body -DurationSeconds 785`

**See also:** [Get-VideoTranscript](#get-videotranscript), [ConvertTo-TranscriptText](#convertto-transcripttext)

## [Get-TranscriptToolError](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-TranscriptToolError.ps1)

- **Description:** Pure helper of [Get-VideoTranscript](#get-videotranscript): picks the caption tool's own error out of its output. `yt-dlp` reports a failure as a line that starts with `ERROR:` among its progress and warning lines. Returns the last such line of `-Output`, or `-Default` when there is none (the tool failed without saying why, or wrote nothing at all). `-Output` is the captured output of one call, standard error included (`2>&1`): strings and error records are both read as text, and `$null` or empty output gives `-Default`. Reads no configuration.
- **Parameters:** -Output (the captured output of the caption tool), -Default (mandatory: what to return when the output holds no `ERROR:` line)
- **Usage:** `Get-TranscriptToolError -Output $toolOutput -Default "yt-dlp exited $LASTEXITCODE"`

**See also:** [Get-VideoTranscript](#get-videotranscript)

## [Get-UniqueLabel](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-UniqueLabel.ps1)

- **Description:** Numbers repeated menu labels, so that each one can be picked on its own. [Resolve-Selection](#resolve-selection) returns the text of what was picked, so two rows with the same text are one row to it. This keeps the first and adds ` #2`, ` #3` and so on to the ones after it. Case is ignored when labels are compared. Used by `Lock-Windows`, `Unlock-Windows` and `Close-Workspace`.
- **Parameters:** -Label
- **Usage:** `Get-UniqueLabel -Label "Inbox (chrome)", "Notes (Code)", "Inbox (chrome)"`

## [Get-VideoTranscript](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-VideoTranscript.ps1)

- **Description:** Writes the transcript of a video to a Markdown file, or prints it. Fetches the captions of the video at `-Url` with the external tool `yt-dlp` and turns them into readable Markdown: a header (the title as a `#` heading, then the channel, the link, the video id and the upload date, from [Get-TranscriptHeader](#get-transcriptheader)), a `## <chapter>` heading where the video has chapters, and the text joined into paragraphs by [ConvertTo-TranscriptText](#convertto-transcripttext). By default the transcript is written as UTF-8 to `<title>_<yyyyMMdd>_<HHmmss>.md` in the folder `Transcript.OutputRoot` names (absolute, or relative to the Desktop; the Desktop itself when empty; created when missing) and the run is reported on the console like every other command: the title `[Video Transcript]`, the video with the caption track being fetched, and the path of the saved file with its word count and the length of the video ([Get-TranscriptStats](#get-transcriptstats)). Nothing is output unless `-PassThru` asks for the path of the file. `-Copy` also puts the transcript on the clipboard (with `-Print` too), and `-Open` opens the saved file in its default app, started without this console ([Start-ProcessDetached](application.md#start-processdetached)) so the app logs nothing into the terminal. The name comes from [Get-TranscriptFileName](#get-transcriptfilename), so an existing file is never overwritten: a taken name gets `_2`, `_3` and so on. With `-Print` the transcript lines are the output instead, no file is written and nothing else is reported, so it can be piped. Captions are picked by [Resolve-TranscriptTrack](#resolve-transcripttrack): a manual track in the language is preferred, and the automatic track is used only in the video's own language, never one of the site's machine translations. When the language has no track, nothing is written and the error names the video's own language and the languages that have manual captions. Settings come from the `Transcript` section of the configuration through [Get-TranscriptSettings](#get-transcriptsettings), where a block named after the site overrides the top-level values for that site; `-Language` and `-NoHeader` win over the configuration for one call. Only the json3 caption format (YouTube's) is read, so any other site `yt-dlp` supports works only when it offers captions in that format. One video per call: a link into a playlist gives that one video. Called without `-Url`, the command asks for the link with [Custom-ReadHost](#custom-readhost): when the clipboard holds a link, that link is offered as the default and Enter takes it; otherwise an empty answer is an error. Needs `yt-dlp` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; on No, or where no question can be asked, it stops with the install command (`winget install yt-dlp.yt-dlp`). A failure writes an error and returns nothing; when `yt-dlp` itself failed, the error carries its own `ERROR:` line ([Get-TranscriptToolError](#get-transcripttoolerror)).
- **Parameters:** -Url, -Language, -Print, -NoHeader, -PassThru, -Copy, -Open
- **Usage:** `Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID`, `Get-VideoTranscript` (asks for the link), `Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Print -NoHeader | Set-Clipboard`, `Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Language de`, `$file = Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -PassThru`, `Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Copy -Open`
- **Alias:** `transcript`

`yt-dlp` is called twice per video, both times without downloading the video: once for the metadata, which names the site and so decides the settings, and once for the captions of the track that was picked. Both calls work in a temporary folder that is removed afterwards. The file name is the video title without the characters Windows does not allow in a name, cut to 120 characters; a video without a usable title is named after its id. `yt-dlp` is not part of the base app lists: the first call offers to install it (see [External Tools](../configuration/configuration-reference.md#external-tools)), or add it to your own app list to have Bootstrap install it.

| Parameter   | Description                                                                                                                                         |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Url`      | Positional. The link of the video. Asked for when it is left out.                                                                                   |
| `-Language` | The caption language code (for example `en`). Defaults to `Transcript.Language`, or the site block's `Language` when one is set.                    |
| `-Print`    | Output the transcript lines to the pipeline instead of writing a file.                                                                              |
| `-NoHeader` | Leave the header (title, channel, link, video id, upload date) out, whatever `Transcript.IncludeHeader` says.                                       |
| `-PassThru` | Output the path of the saved file as well, for a script. Ignored with `-Print`, which writes no file.                                               |
| `-Copy`     | Put the transcript on the clipboard as well, with `-Print` too.                                                                                     |
| `-Open`     | Open the saved file in its default app. Ignored with `-Print`, which writes no file.                                                                |

```powershell
# Write "<title>_<stamp>.md" to Transcript.OutputRoot (the Desktop by default) and report where it was saved
Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID

# Put the text alone on the clipboard, no file, with the transcript alias
transcript https://www.youtube.com/watch?v=VIDEO_ID -Print -NoHeader | Set-Clipboard

# The German captions
Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -Language de

# The path of the saved file, for a script
$file = Get-VideoTranscript https://www.youtube.com/watch?v=VIDEO_ID -PassThru

# Ask for the link (Enter takes a link on the clipboard), copy the text and open the file
transcript -Copy -Open
```

**See also:** [Get-TranscriptSettings](#get-transcriptsettings), [Resolve-TranscriptTrack](#resolve-transcripttrack), [ConvertTo-TranscriptText](#convertto-transcripttext), [Get-TranscriptFileName](#get-transcriptfilename), [Get-TranscriptHeader](#get-transcriptheader), [Get-TranscriptStats](#get-transcriptstats), [Get-TranscriptToolError](#get-transcripttoolerror), [Transcript configuration](../configuration/configuration-reference.md#video-transcript)

## [Get-WindowsTerminalTabTitles](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-WindowsTerminalTabTitles.ps1)

- **Description:** Reads a Windows Terminal window's tab titles through UI Automation - no focus changes, no keystrokes. Enumerates the window's `TabItem` elements and returns their names as a `[string[]]` in tab-strip order, or `$null` - never an empty array - when the tabs cannot be read, so callers can fall back to the legacy Ctrl+Tab cycling it replaces.
- **Parameters:** -WindowHandle
- **Usage:** `Get-WindowsTerminalTabTitles -WindowHandle $wtWindow.Handle`

Scans the window's UI Automation descendants for `TabItem` elements; Windows Terminal's UIA tree is small, so the scan takes tens of milliseconds per window, versus the SendKeys Ctrl+Tab cycling probes it replaces, which had to foreground each window and type into it (stealing focus, racing user input, and costing ~50-100ms per tab). A `$null` result (zero handle, UIA unavailable, element gone, or no `TabItem` exposed) is distinguishable from a real answer because a live Windows Terminal window always has at least one tab, so `$null` always means "UIA could not see the tabs - use the fallback". Used by `Test-TerminalTabsAlreadyOpen`, `Open-ProjectTerminals`, and `Terminate-WindowsTerminalTabs`.

| Parameter       | Description                                                                     |
| --------------- | ------------------------------------------------------------------------------- |
| `-WindowHandle` | `IntPtr` handle of the Windows Terminal top-level window to inspect. Mandatory. |

```powershell
# Read a terminal window's tab titles without touching focus
$titles = Get-WindowsTerminalTabTitles -WindowHandle $wtWindow.Handle
if ($null -eq $titles) { Write-Verbose "fall back to Ctrl+Tab cycling" }
```

**See also:** [Close-WindowsTerminalTab](helper.md#close-windowsterminaltab), [Select-WindowsTerminalTab](helper.md#select-windowsterminaltab), [Test-TerminalTabsAlreadyOpen](workflow.md#test-terminaltabsalreadyopen), [Terminate-WindowsTerminalTabs](system.md#terminate-windowsterminaltabs)

## [Get-WindowsTerminalWindow](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-WindowsTerminalWindow.ps1)

- **Description:** Lists the Windows Terminal windows that hold tabs, leaving out the helper windows Windows Terminal opens for itself. Returns the window records of `Get-WindowHandle -ProcessName WindowsTerminal`, in the same order, without any window titled exactly `PopupHost`; returns nothing when no terminal window is open.
- **Usage:** `Get-WindowsTerminalWindow`, `Get-WindowsTerminalWindow | Select-Object -First 1`

The one lookup every WinuX function uses to find Windows Terminal windows. A Windows Terminal helper window is visible and has a title, so the window enumeration lists it beside the real terminal windows, sometimes first. It has no tab strip: a caller that took it for "the" terminal window could not read its tabs, and `Terminate-WindowsTerminalTabs`, walking the tabs by keystrokes from the wrong starting title, once closed its own tab that way. The title match is exact and case-sensitive, so a terminal tab that merely mentions the word is kept.

```powershell
# The first real Windows Terminal window
$terminalWindow = Get-WindowsTerminalWindow | Select-Object -First 1

# Every terminal window except the current one
@(Get-WindowsTerminalWindow | Where-Object { $_.Handle -ne $currentHandle })
```

**See also:** [Get-WindowHandle](window.md#get-windowhandle), [Get-WindowsTerminalTabTitles](#get-windowsterminaltabtitles), [Get-TargetTerminalWindow](#get-targetterminalwindow)

## [Get-WindowTitleCandidates](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-WindowTitleCandidates.ps1)

- **Description:** Generates window title matching candidates from file names and paths. For each input it produces a de-duplicated set of variations (the original value, the file name, and the file name without extension) for robust window matching.
- **Parameters:** -Names
- **Usage:** `Get-WindowTitleCandidates -Names "<DevRoot>\MyProject\MySolution.sln", "MyRepo"`

For each entry in `-Names` the function emits up to three title fragments: the trimmed original value, the file name (via `Path.GetFileName`), and the file name without extension (via `Path.GetFileNameWithoutExtension`). Blank entries are skipped and duplicates are collapsed, so the result is an ordered, de-duplicated list suitable for matching against open window titles. It is a building block used by `Close-Project` (alongside `Test-WindowTitleCandidates`) to expand a project's names and resolved paths into matchable folder and solution title aliases.

| Parameter | Description                                               |
| --------- | --------------------------------------------------------- |
| `-Names`  | Array of file paths or names to generate candidates from. |

```powershell
# Expand a solution path and a repo name into matchable title fragments
$candidates = Get-WindowTitleCandidates -Names "<DevRoot>\MyProject\MySolution.sln", "MyRepo"
# Returns: "<DevRoot>\MyProject\MySolution.sln", "MySolution.sln", "MySolution", "MyRepo"
```

**See also:** [Close-Project](workflow.md#close-project)

## [Get-WinuXCachePath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Get-WinuXCachePath.ps1)

- **Description:** Returns the path of a cache file for one checkout of the repository (or one folder in it), under `%LOCALAPPDATA%\WinuX\Cache`. The caches that speed up a shell start - the expanded workspace templates, the configuration schema warnings, the function bundles - are derived from the files of one checkout, and a machine can hold several (the main clone, its worktrees, an upstream clone), so each gets a folder of its own named after its full path with drive colons, separators and spaces replaced by underscores: `<Root>\<checkout>\<Name>`. Only the path is computed; nothing is created, and a writer creates the folder when it writes. `-Source` defaults to this repository ([Get-RepositoryPath](#get-repositorypath)); the function bundles pass the Modules folder instead. Nothing in the cache folder is ever committed, and deleting it is always safe: every cache is rebuilt on the next shell start.
- **Parameters:** -Name, -Source, -Root
- **Usage:** `Get-WinuXCachePath -Name WorkspaceTemplates.psd1 -Source C:\MyRepo` (returns `C:\Users\You\AppData\Local\WinuX\Cache\C_MyRepo\WorkspaceTemplates.psd1`)

**See also:** [Get-FunctionFileBundle](#get-functionfilebundle)

## [Initialize-Directory](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Initialize-Directory.ps1)

- **Description:** Creates a directory if it doesn't already exist. Checks whether the path exists and, if missing, creates it along with all parent directories, logging a success message through `Write-LogSuccess`; an existing path is left untouched and nothing is printed. Used as a helper by `Initialize-Repository`, `New-WindowsSymbolicLink`, `Export-VSCodeProfile` and `Get-VSCodeProfileLocation`.
- **Parameters:** -Path
- **Usage:** `Initialize-Directory -Path "C:\Temp\MyApp\Data"`

| Parameter | Description                                                                                                  |
| --------- | ------------------------------------------------------------------------------------------------------------ |
| `-Path`   | Directory path to create or verify. Created with all parent directories (`-Force`) if it does not yet exist. |

```powershell
# Create a directory (and any missing parents) only if it is not already present
Initialize-Directory -Path "C:\Temp\MyApp\Data"
```

## [Install-PublishUiDependencies](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Install-PublishUiDependencies.ps1)

- **Description:** Helper of [Publish-Project](#publish-project): installs the UI dependencies once per run and returns the exit code. Resolves `UiInstall` with [Resolve-NpmInstallCommand](#resolve-npminstallcommand); a bare npm install (`npm ci` or `npm install` with options only, no package names) is skipped, returning 0, when [Test-NpmDependenciesCurrent](#test-npmdependenciescurrent) finds `node_modules` installed after the last change to `package.json` and the lockfile. A skip does not prove an exact match: packages added to `node_modules` by hand since that install stay. Otherwise the command runs through [Invoke-NpmInstallCommand](#invoke-npminstallcommand). An `npm ci` that fails with a system error (npm exits with the error's errno, -4048 for `EPERM`) while `node_modules` exists is run once more as `npm install --no-save`, which keeps the installed packages instead of deleting `node_modules` first (`npm ci` fails with `EPERM` when a file under it is held open, for example a native module loaded by an editor or a dev server) and leaves `package.json` and the lockfile untouched. npm's own refusals exit with 1 and are not retried, so a lockfile out of sync with `package.json` still stops the run.
- **Parameters:** -Command, -UiPath
- **Usage:** `$exitCode = Install-PublishUiDependencies -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"`

## [Invoke-DotnetPublishCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-DotnetPublishCommand.ps1)

- **Description:** The one place [Publish-Project](#publish-project) starts dotnet (tests mock it instead of running a real build). Runs `dotnet publish <ProjectFile> -p:PublishProfile=<Profile> -o <OutputPath> -c <Configuration>` with the build output shown on the console and returns dotnet's exit code as soon as dotnet itself exits: the MSBuild nodes and compiler server a build leaves running for reuse are not waited for. The output folder overrides the profile's `PublishUrl`. The configuration (default `Release`) is always passed: the dotnet CLI does not read it from the profile, and its own default is `Debug` for a project that targets a framework older than `net8.0`.
- **Parameters:** -ProjectFile, -Profile, -OutputPath, -Configuration
- **Usage:** `Invoke-DotnetPublishCommand -ProjectFile $csproj -Profile "my-client-test" -OutputPath $staging`

## [Invoke-GoogleTranslate](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-GoogleTranslate.ps1)

- **Description:** Translates text between languages using the Google Translate API. The source language is auto-detected unless `-InputLanguage` is provided, and the target language defaults to `Configuration.psd1` → `DefaultTranslateLanguages.OutputLanguage`. Supports both positional (quick) and named parameter usage.
- **Parameters:** -InputLanguage, -OutputLanguage, -Text, -RemainingWords (hidden; collects the positional and remaining words)
- **Usage:** `Invoke-GoogleTranslate wie geht es dir`, `Invoke-GoogleTranslate -InputLanguage English -OutputLanguage German -Text hello world`, `Invoke-GoogleTranslate -InputLanguage German -OutputLanguage English -Text guten morgen`
- **Alias:** `translate`

Multi-word input does not need to be quoted: the trailing words are collected and joined automatically. Language names are mapped to Google Translate codes from a built-in table (Afrikaans through Welsh); an unsupported input or output language name produces an error listing the supported languages. The translated result is printed in green as `[OutputLanguage] => <translation>`.

| Parameter         | Description                                                                                                                                                                     |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-InputLanguage`  | Optional source language override (full language name, e.g. `English`). When omitted (or set to `Auto`/`Detect`/`Automatic`), Google Translate auto-detects the input language. |
| `-OutputLanguage` | Target language for translation. Defaults to `DefaultTranslateLanguages.OutputLanguage` in `Configuration.psd1` (`English` when that section is absent).                         |
| `-Text`           | The text to translate, as one named token. Further unquoted words land in `-RemainingWords` and are appended, so multi-word input does not need to be quoted.                   |
| `-RemainingWords` | Hidden (`DontShow`) catch-all for every positional and remaining argument (`ValueFromRemainingArguments`), joined after `-Text`. Not meant to be passed by name.                 |

```powershell
# Quick translation: auto-detect the input language, translate to the configured default output language
Invoke-GoogleTranslate wie geht es dir

# Explicit language pair with the translate alias
translate -InputLanguage English -OutputLanguage German -Text hello world

# Translate German to English
Invoke-GoogleTranslate -InputLanguage German -OutputLanguage English -Text guten morgen
```

**See also:** [Configuration Reference](../configuration/configuration-reference.md)

## [Invoke-NpmBuildCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-NpmBuildCommand.ps1)

- **Description:** The one place [Publish-Project](#publish-project) builds a UI (tests mock it instead of running npm). Runs the expanded `UiBuild` command through `cmd.exe /d /s /c` in `-WorkingDirectory` (npm is `npm.cmd` on Windows, and the command is never evaluated as PowerShell), with the output shown on the console, and returns the exit code as soon as the command itself exits: a process it leaves running is not waited for. Because the line goes through `cmd.exe`, characters cmd treats specially (`&`, `|`, `<`, `>`, `^`, `%`) in a profile name reach cmd unescaped.
- **Parameters:** -Command, -WorkingDirectory
- **Usage:** `Invoke-NpmBuildCommand -Command "npm run build -- --mode my-client-test" -WorkingDirectory "C:\Repos\MyProject-UI"`

## [Invoke-NpmInstallCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-NpmInstallCommand.ps1)

- **Description:** The one place [Publish-Project](#publish-project) installs npm dependencies (tests mock it instead of running npm). Runs the install command (`npm ci` or `npm install`, from [Resolve-NpmInstallCommand](#resolve-npminstallcommand)) through `cmd.exe` in `-WorkingDirectory`, with the output shown on the console, and returns the exit code as soon as the command itself exits: a process it leaves running is not waited for.
- **Parameters:** -Command, -WorkingDirectory
- **Usage:** `Invoke-NpmInstallCommand -Command "npm ci" -WorkingDirectory "C:\Repos\MyProject-UI"`

## [Invoke-ProcessWithTimeout](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-ProcessWithTimeout.ps1)

- **Description:** Runs a program with no window, captures its output, and stops it after a time limit. Returns an object with `Output` (the non-blank lines of stdout, then stderr), `ExitCode` (`$null` after a timeout) and `TimedOut`. A program still running after `-TimeoutSeconds` (default 60) is killed together with its process tree. Never throws for a slow or failing program - the caller decides what a timeout or a non-zero exit code means. Only a program that cannot be started at all throws.
- **Parameters:** -FilePath, -ArgumentList, -TimeoutSeconds
- **Usage:** `Invoke-ProcessWithTimeout -FilePath "choco" -ArgumentList "pin", "list", "-r"`, `(Invoke-ProcessWithTimeout -FilePath "git" -ArgumentList "fetch" -TimeoutSeconds 10).TimedOut`

The process is started directly through `System.Diagnostics.Process` rather than `Start-Process`: no console window is created and no temporary file is written, so a call costs no more than running the command inline - which matters to a caller that runs it once per app. Both output streams are drained while the program runs, since a program that fills a pipe nobody reads blocks forever. The whole process tree is killed because a shim such as `choco.exe` starts the real program as a child, and killing only the shim would leave that child running.

| Parameter         | Description                                                                                      |
| ----------------- | ------------------------------------------------------------------------------------------------ |
| `-FilePath`       | The program to run, by name on PATH (e.g. `winget`) or by full path. Mandatory, positional.       |
| `-ArgumentList`   | The arguments, one element per argument, each passed as given and quoted where needed.            |
| `-TimeoutSeconds` | Longest wait for the program to exit, 1 to 3600. Default 60.                                     |

```powershell
# List the Chocolatey pins, giving up after 60 seconds
Invoke-ProcessWithTimeout -FilePath "choco" -ArgumentList "pin", "list", "-r"

# True when the fetch was stopped after 10 seconds
(Invoke-ProcessWithTimeout -FilePath "git" -ArgumentList "fetch" -TimeoutSeconds 10).TimedOut
```

**See also:** [Invoke-PackageManagerCommand](system.md#invoke-packagemanagercommand)

## [Invoke-PublishApiPart](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-PublishApiPart.ps1)

- **Description:** Helper of [Publish-Project](#publish-project): publishes, prunes and checks the API part of one profile in a staging folder under `%TEMP%`. A profile whose `.pubxml` sets a `WebPublishMethod` other than `FileSystem` ([Get-PubxmlPublishMethod](#get-pubxmlpublishmethod)) is refused before anything runs, so that building a package never sends anything to a server. Otherwise it runs [Invoke-DotnetPublishCommand](#invoke-dotnetpublishcommand) into `-StagingPath` (the profile's `PublishUrl` is ignored) in the configuration the profile names ([Get-PubxmlBuildConfiguration](#get-pubxmlbuildconfiguration), else `Release`), then, by step, `PruneAppSettings` runs [Remove-PrunedAppSettings](#remove-prunedappsettings) with `ApiKeep` / `ApiPrune` and `VerifyMarkers` runs [Test-PublishOutput](#test-publishoutput) with `ApiMarker`. Pruning is the only filter of settings files: with `PruneAppSettings` off everything published is packaged. `ApiKeep` and `ApiMarker` expand `{Profile}` with the real profile name (never `NameTransform`) and `{Environment}` with `-Environment` when the caller already resolved it, else with the `EnvironmentName` the profile's `.pubxml` sets ([Get-PubxmlEnvironmentName](#get-pubxmlenvironmentname); the profile name when it sets none), so `appsettings.{Environment}.json` names the file the published app reads even when the profile is called `My Client Test` and publishes for `my-client-test`. Nothing is written to the package folder here. Returns a record with `Success`, `Path` (the checked staging folder) and `Message` (why it failed: a bad token, a non-zero dotnet exit code, a failed check).
- **Parameters:** -ApiProject, -Profile, -Settings, -Steps, -StagingPath, -Project, -Date, -Environment
- **Usage:** `Invoke-PublishApiPart -ApiProject $apiProject -Profile "my-client-test" -Settings $settings -Steps $steps -StagingPath $staging`

## [Invoke-PublishUiPart](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-PublishUiPart.ps1)

- **Description:** Helper of [Publish-Project](#publish-project): builds and checks the UI part of one profile. Expands the `UiBuild` template - `{Profile}` is the real profile name and `{Environment}` is `-Environment` (the `EnvironmentName` of the profile's `.pubxml` when the run has an API project; the profile name when the parameter is empty), each wrapped in double quotes when it holds whitespace, never `NameTransform` - runs it with [Invoke-NpmBuildCommand](#invoke-npmbuildcommand) in the UI folder, and checks the `UiOutput` folder (relative to the UI folder unless rooted): it must exist and hold at least one file written by this build - an old output left in place by a build that wrote elsewhere is refused as stale - and, with `VerifyMarkers`, pass [Test-PublishOutput](#test-publishoutput) with `UiMarker`. Nothing is written to the package folder here. Returns a record with `Success`, `Path` (the checked output folder) and `Message`.
- **Parameters:** -UiPath, -Profile, -Command, -Settings, -Steps, -Project, -Date, -Environment
- **Usage:** `Invoke-PublishUiPart -UiPath $uiFolder -Profile "my-client-test" -Command "npm run build -- --mode {Profile}" -Settings $settings -Steps $steps`

## [Invoke-RerunLastCommandExit](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-RerunLastCommandExit.ps1)

- **Description:** Executes the scriptable exit seam used by `Rerun-LastCommand` once the fresh shell has been opened and the original window has been closed. Invokes the configured script-scoped exit action when a test seam is present, otherwise exits the current process cleanly with code `0`.
- **Usage:** `Invoke-RerunLastCommandExit`

This helper centralizes the process-exit step of the rerun path so it can be overridden in tests. When `$script:RerunLastCommandExitAction` is set it runs that action; otherwise it calls `[Environment]::Exit(0)`. `Exit` skips every `finally` block in the process, so `Rerun-LastCommand` releases stuck keyboard modifiers via `Reset-KeyboardModifiers` immediately before calling this - stuck-modifier state is OS-global and would otherwise survive the process. Keeping the exit behind this seam is what lets the close-and-respawn tail of the rerun be exercised without terminating the calling test session. `Invoke-TerminateWindowsTerminalTabsExit` is the same arrangement for `Terminate-WindowsTerminalTabs`.

**See also:** [Rerun-LastCommand](helper.md#rerun-lastcommand), [Invoke-TerminateWindowsTerminalTabsExit](system.md#invoke-terminatewindowsterminaltabsexit), [Reset-KeyboardModifiers](window.md#reset-keyboardmodifiers)

## [Invoke-WithOptionalRetry](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-WithOptionalRetry.ps1)

- **Description:** Executes a script block with optional retry/backoff behavior. When `-EnableRetry` is set and `Invoke-WithRetry` is available it runs the operation with exponential backoff; otherwise it executes the script block directly. Centralizes the repeated "retry if available, otherwise run directly" branch used by RPC/COM-sensitive VirtualDesktop operations, and can pass an `-OnRetry` recovery hook through to `Invoke-WithRetry`.
- **Parameters:** -ScriptBlock, -MaxAttempts (default: 3), -InitialDelayMs (default: 200), -EnableRetry, -OnRetry
- **Usage:** `Invoke-WithOptionalRetry -ScriptBlock { Get-DesktopList }`, `Invoke-WithOptionalRetry -EnableRetry -ScriptBlock { Get-DesktopList } -MaxAttempts 3 -InitialDelayMs 200`, `Invoke-WithOptionalRetry -EnableRetry -ScriptBlock { Get-DesktopList } -OnRetry { param($ErrorRecord, $Attempt) Reset-VirtualDesktopState }`

Avoids duplicating if/else branches in callers that need to run the same operation either with retries (RPC/COM transient failure handling) or without. When retry mode is enabled and the helper is present, the call is delegated to `Invoke-WithRetry`; when `-OnRetry` is supplied, that hook is forwarded so callers can attach targeted recovery, such as resetting stale VirtualDesktop COM state between attempts.

| Parameter         | Type          | Default | Description                                                                                                                                            |
| ----------------- | ------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `-ScriptBlock`    | `scriptblock` | -       | The operation to execute (mandatory).                                                                                                                  |
| `-MaxAttempts`    | `int`         | `3`     | Maximum retry attempts when retry mode is enabled.                                                                                                     |
| `-InitialDelayMs` | `int`         | `200`   | Initial retry delay in milliseconds.                                                                                                                   |
| `-EnableRetry`    | `switch`      | -       | When specified, attempts to use `Invoke-WithRetry` if available.                                                                                       |
| `-OnRetry`        | `scriptblock` | -       | Optional hook passed through to `Invoke-WithRetry`; receives the ErrorRecord and failed attempt number after each failed attempt that will be retried. |

```powershell
# Run directly, no retries
Invoke-WithOptionalRetry -ScriptBlock { Get-DesktopList }

# Run with exponential backoff (3 attempts, 200 ms initial delay)
Invoke-WithOptionalRetry -EnableRetry -ScriptBlock { Get-DesktopList } -MaxAttempts 3 -InitialDelayMs 200

# Retry with a recovery hook between failed attempts
Invoke-WithOptionalRetry -EnableRetry -ScriptBlock { Get-DesktopList } -OnRetry {
    param($ErrorRecord, [int]$Attempt)
    Reset-VirtualDesktopState
}
```

**See also:** [Invoke-WithRetry](helper.md#invoke-withretry)

## [Invoke-WithRetry](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Invoke-WithRetry.ps1)

- **Description:** Executes a script block with exponential backoff retry logic, attempting it up to `-MaxAttempts` times. Useful for transient failures such as network errors, COM initialization failures, RPC timeouts, or temporary resource contention. When `-OnRetry` is supplied, the hook runs after a failed attempt and before the next retry delay, receiving the ErrorRecord and the failed attempt number; hook failures are treated as best-effort so the original retry flow is preserved.
- **Parameters:** -ScriptBlock, -MaxAttempts, -InitialDelayMs, -OnRetry
- **Usage:** `Invoke-WithRetry -ScriptBlock { Invoke-RestMethod -Uri $url } -MaxAttempts 5`, `Invoke-WithRetry -ScriptBlock { Get-DesktopList } -OnRetry { param($ErrorRecord, $Attempt) Reset-VirtualDesktopState }`

Attempts the script block up to `-MaxAttempts` times. The delay starts at `-InitialDelayMs` milliseconds and doubles after each failed attempt (exponential backoff). If the final attempt still fails, the original error is rethrown.

| Parameter         | Type          | Default | Description                                                                                                                                            |
| ----------------- | ------------- | ------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `-ScriptBlock`    | `scriptblock` | -       | The code to execute (required).                                                                                                                        |
| `-MaxAttempts`    | `int`         | `3`     | Maximum number of attempts before rethrowing the final failure.                                                                                        |
| `-InitialDelayMs` | `int`         | `100`   | Starting delay in milliseconds; doubles after each failed attempt.                                                                                     |
| `-OnRetry`        | `scriptblock` | -       | Optional recovery hook invoked after a failed attempt and before the next delay; receives the `ErrorRecord` and the failed attempt index. Best-effort. |

```powershell
# Retry a flaky network call with up to 5 attempts
Invoke-WithRetry -ScriptBlock { Invoke-WebRequest "https://api.example.com" } -MaxAttempts 5 -InitialDelayMs 200

# Retry with a recovery hook that resets stale COM state between attempts
Invoke-WithRetry -ScriptBlock { Get-DesktopList } -OnRetry {
    param($ErrorRecord, [int]$Attempt)
    Reset-VirtualDesktopState
}
```

## [List-AvailableColors](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/List-AvailableColors.ps1)

- **Description:** Displays all available PowerShell console colors, showing a palette of every foreground and background color combination. Useful for development and UI design.
- **Usage:** `List-AvailableColors`

## [List-Functions](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/List-Functions.ps1)

- **Description:** Parses the per-module documentation pages under `docs/modules/*.md` (and the fork-owned `docs/custom/*.md` pages, when present) to extract every documented function's name, signature, and description, then lists them grouped by module category with a total count. With `-Category` or `-Function` it filters interactively (resolving by number or name) to a category or specific functions; with `-ListDiscrepancies` it reports mismatches between the documentation and the functions actually loaded in the session.
- **Parameters:** -Category, -Function, -ListDiscrepancies, -Quiet
- **Usage:** `List-Functions`, `List-Functions -Category "System"`, `List-Functions -Function "Open-Browser", "Set-Wallpaper"`, `List-Functions -ListDiscrepancies`, `List-Functions -ListDiscrepancies -Quiet`

Reads the man-style `## [FunctionName](url)` entries from the docs pages (located via `MachineSpecificPaths.Projects.Self.Docs`) and parses each entry's contiguous `- **Key:** value` bullet block into module categories; `docs/custom/` pages merge into their mirror module's category, so fork-only functions are listed and checked alongside engine ones (the Custom area's `README.md` landing page is skipped). Only the sovereign pages that declare themselves a function reference are read: the area also holds Agent Skills and prose guides, whose entries use the same heading shape, so each page states its contract in a marker this function reads with [Get-DocsReferenceMarker](#get-docsreferencemarker) and only `<!-- reference: functions windows/Custom -->` pages are parsed. Without that a skill entry was harvested as a function and reported as an undocumented one. The default run prints every category with its functions and a total count, followed by the discrepancy report when there is one. The discrepancy check compares the documented functions against functions actually loaded from the modules under `MachineSpecificPaths.Projects.Self.Modules`, honoring `Configuration.FunctionDiscrepancyExclusions` in both directions, and flags any that are documented but not loaded (or loaded but not documented). A name on the exclusion list is skipped either way, which is what lets a documented standalone script and a profile-defined function both stay legal. A documented function counts as loaded when it resolves at all, not only when its own module reports it - the profile redefines a few functions in global scope, which drops the module attribution the per-module enumeration relies on. Output colors come from `Configuration.ListFunctionsColors`. The parameter sets are mutually exclusive, so only one filter may be used at a time.

| Parameter            | Description                                                                                                                                                                |
| -------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Category`          | One or more module categories to list (e.g. `Application`, `System`); resolved interactively by number or name.                                                            |
| `-Function`          | One or more specific function names to display; resolved interactively by number or name.                                                                                  |
| `-ListDiscrepancies` | Switch. Reports only the discrepancies: functions documented in the docs pages but not loaded, and functions loaded but not documented.                                    |
| `-Quiet`             | Switch (with `-ListDiscrepancies`). Suppresses the "no discrepancies" success banner so output appears only when a discrepancy exists - used by the profile startup check. |

```powershell
# List all documented functions, grouped by module
List-Functions

# List only the functions in a given category
List-Functions -Category "System"

# Show detailed entries for specific functions
List-Functions -Function "Open-Browser", "Set-Wallpaper"

# Audit the documentation against the actually-loaded functions
List-Functions -ListDiscrepancies
```

**See also:** [Show-FunctionDetails](helper.md#show-functiondetails)

## [Loading-Spinner](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Loading-Spinner.ps1)

- **Description:** Displays an animated loading spinner, or runs code while showing spinner feedback. Four modes: run a scriptblock with a spinner (`-Function`), start a continuous spinner (`-Start`), stop it (`-Stop`), and pause/resume an active spinner (`-Pause`/`-Resume`). Supports configurable spinner styles with optional labels.
- **Parameters:** -Function, -Label, -Style, -Start, -Stop, -Spinner, -Completed, -Discard, -CheckmarkOnly, -Pause, -Resume
- **Styles:** BrailleBlocks, Dots, Line, Arrows, Box, Circle, Moon, Clock, Star, Dot, GrowingDots, BlockFill, Pulse, Binary, Triangle, BarBlocks, SquareCorners, Hamburger, Arc
- **Usage:** `Loading-Spinner -Function { Start-Sleep 3 } -Label "Processing" -Style Dots`, `$spinner = Loading-Spinner -Start -Label "Working"`, `Loading-Spinner -Stop -Spinner $spinner`, `Loading-Spinner -Pause`, `Loading-Spinner -Resume`

Spinner styles are read from `LoadingSpinners` in `Configuration.psd1`; each style defines its symbols and animation delay. `-Style` defaults to `Dots`, so `DefaultSpinner` is only consulted when `-Style` is passed as an empty string. An unknown style prints the available style names and returns without spinning, and a nested `-Start` keeps the outermost spinner's style (only its label changes). The `-Function` (job-based) mode runs the scriptblock in a background job while the main thread animates, then returns the job's output and leaves a green checkmark.

The continuous `-Start` spinner is globally coordinated: there is only ever a SINGLE animation timer and a SINGLE spinner line on screen, no matter how many nested `-Start` calls are made. A nested `-Start` does NOT spawn a second timer; it just relabels the existing spinner, and only the outermost `-Stop` tears the timer down. Rendering uses only carriage returns (no absolute cursor positioning), so the spinner is immune to terminal scrolling and survives redirected output. The frames are written to the console directly, so a transcript such as the Bootstrap log holds only the final checkmark line. When surrounding code must print its own output while the spinner is live, wrap it in `-Pause`/`-Resume` so the spinner line is erased first and re-drawn afterwards.

| Parameter    | Description                                                                                                                             |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------- |
| `-Function`  | Scriptblock to execute while showing the spinner (Function parameter set). Returns the scriptblock's output.                            |
| `-Label`     | Optional text label shown next to the spinner.                                                                                          |
| `-Style`     | Spinner animation style (default `Dots`). Must exist in `Configuration.LoadingSpinners`.                                                |
| `-Start`     | Starts a continuous spinner; returns a handle hashtable to pass to a later `-Stop`.                                                     |
| `-Stop`      | Stops an active spinner.                                                                                                                |
| `-Spinner`   | The handle hashtable returned by `-Start`, passed to `-Stop`.                                                                           |
| `-Completed` | With `-Stop`: forces a green checkmark even when the spinner had no label. Ignored when the spinner has a label or with `-Discard`.     |
| `-Discard`   | With `-Stop`: erases the line with no checkmark (use on error/abort paths). Takes precedence over `-Completed`, `-CheckmarkOnly`, and the label checkmark. |
| `-CheckmarkOnly` | With `-Stop`: finalizes a labeled spinner with a bare green `✓` instead of `✓ label` - for callers whose label already told the story while the spinner ran. No effect on a nested stop; superseded by `-Discard`. |
| `-Pause`     | Temporarily erases the active spinner line so other output can be written cleanly.                                                      |
| `-Resume`    | Re-draws the spinner after a `-Pause`.                                                                                                  |

```powershell
# Job mode: run code in the background while a spinner animates
Loading-Spinner -Function { Start-Sleep 3 } -Label "Processing" -Style Dots

# Manual mode: start, do work, then stop (leaves a green checkmark for labeled spinners)
$spinner = Loading-Spinner -Start -Label "Downloading" -Style BarBlocks
Start-Sleep 5
Loading-Spinner -Stop -Spinner $spinner

# Pause/Resume to print caller output without overlapping the spinner line
$spinner = Loading-Spinner -Start -Label "Working"
Loading-Spinner -Pause
Write-Host "`nSome status the caller wants to print"
Loading-Spinner -Resume
Loading-Spinner -Stop -Spinner $spinner

# Abort path: stop without showing a success checkmark
Loading-Spinner -Stop -Spinner $spinner -Discard

# Minimal completion mark: leave a bare "✓" instead of "✓ label"
Loading-Spinner -Stop -Spinner $spinner -CheckmarkOnly
```

**See also:** [Preview-LoadingSpinners](#preview-loadingspinners)

## [New-PublishArchive](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/New-PublishArchive.ps1)

- **Description:** Helper of [Publish-Project](#publish-project). Zips a built part into its package zip: the archive is written under a temporary name next to `-DestinationPath` and moved into place only once it is complete, so a failed run never leaves a truncated zip under the real name (the temporary file is removed and the error rethrown). `-Layout Flat` puts the files at the zip's top level; `-Layout Wrapped` puts them under one top-level folder named `-RootName` (required with `Wrapped`). Entry names use forward slashes. Creates the destination folder when missing and returns the zip path.
- **Parameters:** -SourcePath, -DestinationPath, -Layout, -RootName
- **Usage:** `New-PublishArchive -SourcePath $staging -DestinationPath "C:\Users\You\Desktop\my-client-test-package\my-client-test-api.zip"`, `New-PublishArchive -SourcePath $dist -DestinationPath $zip -Layout Wrapped -RootName "my-client-test-ui"`

## [New-WaitClock](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/New-WaitClock.ps1)

- **Description:** Creates the wait clock every poll loop reads time from and sleeps through - the seam that makes waiting testable. The real clock is a `Stopwatch` started at creation plus `Start-Sleep`, exposed as three script methods that are the whole contract: `Now()` (UTC now), `ElapsedMs()` (milliseconds since the clock was created) and `Sleep([int])` (blocks for that many milliseconds). A fake implements the same three with a `Sleep` that advances a virtual time instead of blocking, so a 750 ms timeout ladder runs in microseconds and a test asserts the exact number of polls. `Wait-Until` takes one as `-Clock`, and every waiter built on it (`Wait-WindowRect`, `Wait-WindowsClosed`, `Switch-VirtualDesktop`, `Move-WindowToVirtualDesktop`, `Test-AppliedFancyZonesLayouts`, `Wait-ForWorkspaceWindows`, `Wait-BrowserWindowsClosed`, `Wait-ConsoleReflow`, `Wait-BrowserWindowReady`) accepts a `-Clock` too and defaults to this.
- **Usage:** `$clock = New-WaitClock`, `while ($clock.ElapsedMs() -lt 500) { $clock.Sleep(10) }`

Returns a `PSCustomObject` with `Kind = 'Real'` and the `Now`, `ElapsedMs` and `Sleep` script methods. The test suite's fake lives in `Tests/Modules/Support/FakeWaitClock.ps1`.

**See also:** [Wait-Until](#wait-until)

## [NpmInstallAndStart](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/NpmInstallAndStart.ps1)

- **Description:** Installs npm dependencies and starts a Node.js project by running `npm install` followed by `npm start` in sequence. Useful for quickly spinning up Node.js web app development workflows. Needs `npm` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command.
- **Usage:** `NpmInstallAndStart`
- **Alias:** nir

## [NpmRunBuild](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/NpmRunBuild.ps1)

- **Description:** Builds an npm UI into its deployment package: a thin wrapper over [Publish-Project](#publish-project) with `-Part Ui`, passing every other parameter through. Finds the UI (the configured project's `Projects.<Name>.Ui` folder, or the npm project under the current git root whose `package.json` holds the build script), offers the UI's profiles (its env files, or its `build:*` scripts), checks the `UiRequire` files of every selected profile before anything builds (a profile with a missing file fails, naming the files, and its UI is not built), installs the dependencies once, runs the `UiBuild` command (default `npm run build -- --mode {Profile}`), checks the output and writes `{Profile}-ui.zip` into each profile's package folder (default `{Desktop}\{Profile}-package`), keeping the API zip already there and printing when that one was built.
- **Parameters:** -Project, -Profile, -Skip, -Include, -PassThru
- **Usage:** `NpmRunBuild`, `NpmRunBuild MyProject -Profile my-client-test`, `nrb MyProject -Profile my-client-test -Skip InstallDependencies`
- **Alias:** nrb

**See also:** [Publish-Project](#publish-project), [DotnetPublish](#dotnetpublish)

## [Preview-LoadingSpinners](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Preview-LoadingSpinners.ps1)

- **Description:** Displays every loading spinner style defined in `Configuration.LoadingSpinners`, animating them all simultaneously for 10 seconds so you can pick a preferred loading animation.
- **Usage:** `Preview-LoadingSpinners`

Iterates through all spinner styles in `Configuration.LoadingSpinners` (sorted by name), animating each one with its configured `Symbols` on its own line, on a fixed 100 ms tick (the per-style `Delay` is not used here). The preview runs for roughly 10 seconds, hides the cursor while animating, and prints `=> Preview complete!` when finished. If no spinner configuration is found in the global configuration, it reports the issue and returns without animating.

Available spinner styles (configured under `LoadingSpinners`):

- `Dots` (default) - ⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏
- `BrailleBlocks` - ⣾⣿⣽⣿⣻⣿...
- `Line` - |/-\
- `Arrows` - ←↖↑↗→↘↓↙
- `Circle` - ◐◓◑◒
- `Moon` - 🌑🌒🌓🌔🌕...
- And more...

```powershell
# Animate all configured spinner styles for ~10 seconds
Preview-LoadingSpinners
```

## [ProcessGroupRecursive](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/ProcessGroupRecursive.ps1)

- **Description:** Internal helper used by `Resolve-Selection` to recursively flatten and navigate hierarchical group configurations with unlimited nesting depth. Detects the structure type of each group (Name/Url arrays, nested hashtable arrays, string arrays, or mixed arrays with Name/Url entries alongside nested sub-groups at the same level), generates indexed display items, and builds a lookup map for rapid name to selection resolution. Call it via `Resolve-Selection -GroupsConfig`, not directly.
- **Parameters:** -GroupValue, -IndexPath, -DisplayItems, -LookupMap, -PathNames, -Depth
- **Usage:** `ProcessGroupRecursive -GroupValue $value -IndexPath "1" -DisplayItems $items -LookupMap $map -PathNames $names`

This is an internal recursion primitive for menu rendering. For each group it inspects the contained elements to classify the structure (`StringArray`, `NameUrlArray`, `NestedHashtables`, `MixedArray`, or `Unknown`), appends a display line carrying its `IndexPath` and nesting `Depth`, and records a lookup entry keyed by both the dot-notation index path (e.g. `1.2.3`) and the friendly name. It then recurses into nested hashtables to expand child groups, while Name/Url leaf entries are registered directly. `DisplayItems`, `LookupMap`, and `PathNames` are accumulated by reference across the recursion.

| Parameter       | Description                                                                                      |
| --------------- | ------------------------------------------------------------------------------------------------ |
| `-GroupValue`   | The current group to process (hashtable, array, or string).                                      |
| `-IndexPath`    | The dot-notation path (e.g. `1.2.3`) representing the item's position in the hierarchy.          |
| `-DisplayItems` | Array list accumulating menu display lines. Passed by reference and modified.                    |
| `-LookupMap`    | Hashtable mapping friendly names to selection objects. Passed by reference and modified.         |
| `-PathNames`    | Array list of names representing the current path in the hierarchy.                              |
| `-Depth`        | Current nesting depth (0 at root). Controls indentation in the display. Optional, defaults to 0. |

**See also:** [Add Browser Group](../configuration/guides/application/add-browser-group.md)

## [Publish-Project](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Publish-Project.ps1)

- **Description:** Builds deployment packages of a .NET API and its npm UI, one package folder per profile (default `{Desktop}\{Profile}-package` holding `{Profile}-api.zip` and `{Profile}-ui.zip`). With a project name the API and UI folders come from `Projects.<Name>.Api` / `.Ui` of the machine-specific paths ([Resolve-PublishProjectPaths](#resolve-publishprojectpaths)) and the project's `PublishProject.Projects` entry overrides `PublishProject.Defaults` ([Get-PublishProjectSettings](#get-publishprojectsettings)); without one the API is the project with publish profiles in the solution around the current folder and the UI is the npm project that holds the build script under the git root of the API project it picked, so a run from outside the repository (the Desktop) still finds it (the current git root for a `Ui` run; menus when there are several). `All` and `Api` runs offer the `.pubxml` profile names, a `Ui` run the UI's env files or its `build:*` scripts; several profiles can be picked at once. Before anything builds, every selected profile is checked against `UiRequire`, the files the UI build needs ([Test-PublishUiRequire](#test-publishuirequire)): the UI of a profile with a missing file is never built - a `Ui` run fails that profile naming the files, an `All` run warns, packages the API only and reports the profile as `Partial`. Per profile the API is published into a staging folder under `%TEMP%`, its appsettings are pruned (keeping `appsettings.json` and `appsettings.<Environment>.json`, the environment read from the `.pubxml`) and it is checked for `web.config`; the UI is built and checked for a fresh `index.html`; only when every check of a part passed is it written into the package folder, so a package is never half valid. An `All` run empties the package folder first; an `Api` or `Ui` run replaces only its own output and prints when the kept one was built. A failing profile does not stop the others; a summary table follows and `$LASTEXITCODE` is 1 when any profile failed. `DotnetPublish` and `NpmRunBuild` are its `-Part Api` and `-Part Ui` wrappers. The API part needs `dotnet` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it before anything is built; the UI build command is configurable, so its tool is not checked.
- **Parameters:** -Project, -Profile, -Part (All, Api, Ui), -Skip, -Include (InstallDependencies, PruneAppSettings, UiRequire, VerifyMarkers, OpenFolder), -PassThru
- **Usage:** `Publish-Project MyProject`, `Publish-Project MyProject -Profile my-client-test, my-client-prod -Skip OpenFolder`, `pp -Part Ui`
- **Alias:** pp

Profiles per part: an `All` run builds each `.pubxml` profile's UI under the same name; a profile the UI has no env file for warns in yellow and packages the API only (status `Partial`). A `Ui` run takes its profiles from the `UiProfiles` env files (`.env`, `.env.development`, `.env.local` and `.env.*.local` excluded), or from the `build:*` script suffixes of a UI without env files. `-Profile` skips the menu; a single available profile is taken without one; a name that is not available is reported and dropped.

The UI build command per profile ([Select-PublishUiBuildCommand](#select-publishuibuildcommand)): the project's own `UiBuild` when its entry sets one (a string, or a per-profile table with a `Default`); otherwise the defaults' `UiBuild` (`npm run build -- --mode {Profile}`) for a UI with env files; otherwise `npm run build:<Profile>` when that script exists, the only `build*` script, or a menu of them. The dependency install (`UiInstall`, `npm ci` - `npm install` when the UI has no lockfile) runs once per run, before the first build, through [Install-PublishUiDependencies](#install-publishuidependencies): it is skipped when `node_modules` was installed after the last change to `package.json` and the lockfile, an `npm ci` that fails with a system error while `node_modules` exists (a held file, not a lockfile out of sync, which still stops the run) is retried once as `npm install --no-save`, and an install that still fails publishes nothing.

Files the UI build needs (`UiRequire`, empty by default): path templates relative to the UI folder, with the tokens `{Profile}`, `{Environment}`, `{Project}`, `{Date}` and the path tokens (an unknown token stops the run before anything builds) - typically `UiRequire = @("env\.env.{Profile}.local")` for a UI whose build bakes values from an untracked env file. With the `UiRequire` step on (the default), every selected profile is checked before the dependency install and before any build. A `Ui` run fails a profile with a missing file (`the UI build needs missing file(s) [...]`); an `All` run warns, packages the API only and reports `Ui = Skipped`, `Status = Partial`. When every selected profile lacks its files the dependency install is skipped too. An `Api` run never checks. Settings files are filtered by pruning alone: with `-Skip PruneAppSettings` everything `dotnet publish` wrote is packaged.

Tokens beyond `{Profile}`, `{Project}`, `{Part}`, `{Date}` and the path tokens: `{Environment}` (in `ApiKeep`, `ApiMarker`, `UiBuild` and `UiRequire`) is the `EnvironmentName` of the profile's `.pubxml` when the run has an API project (an `All` or `Api` run), else the profile name - so a `Ui` run always uses the profile name. `{Version}` (in the names only: `OutputRoot`, `PackageFolder`, `ApiName`, `UiName`, `ZipRoot`) is read by [Get-PublishPartVersion](#get-publishpartversion): the `<Version>` of the API project file for the API part, the `version` of the UI's `package.json` for the UI part, and in `OutputRoot` / `PackageFolder` the API version, else the UI version. Only a `<Version>` in the project file itself counts, not `Directory.Build.props` and not `VersionPrefix`. A part about to be built whose name uses `{Version}` while no version is known fails the profile before anything builds. A part-only run of a configured project still reads the other part's version (the API's from the only `.csproj` at the top of its `Api` folder), so the name of the part it keeps stays right. After a version bump an `Api` or `Ui` re-run leaves the older-named file of that part beside the new one: only an `All` run empties the package folder.

| Parameter    | Description |
| ------------ | ----------- |
| `-Project`   | The configured project name. Omit for the filesystem fallback (solution around the current folder, npm project under the git root). |
| `-Profile`   | One or more profile names. Omit for a menu (or the only profile). |
| `-Part`      | `All` (default), `Api` or `Ui`. |
| `-Skip`      | Steps to skip this run: `InstallDependencies`, `PruneAppSettings`, `UiRequire`, `VerifyMarkers`, `OpenFolder`. Wins over `-Include`. |
| `-Include`   | Steps to run this run even when config disables them. Same names. |
| `-PassThru`  | Return the per-profile result records (`Profile`, `Api`, `Ui`, `Status`, `Package`, `Message`). |

```powershell
# Pick the profile(s) from a menu; writes {Desktop}\<Profile>-package with both zips
Publish-Project MyProject

# Two package folders, no menus, no open-folder prompt
Publish-Project MyProject -Profile my-client-test, my-client-prod -Skip OpenFolder

# Only the UI zip of the project around the current folder, keeping the API zip
pp -Part Ui
```

**See also:** [DotnetPublish](#dotnetpublish), [NpmRunBuild](#npmrunbuild), [Get-PublishProjectSettings](#get-publishprojectsettings), [Resolve-PublishProjectSteps](#resolve-publishprojectsteps), [PublishProject configuration](../configuration/configuration-reference.md#publish-project)

## [Read-MenuSelection](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Read-MenuSelection.ps1)

- **Description:** Internal helper of [Resolve-Selection](#resolve-selection): prompts below the printed menu and lets the answer be typed or picked with the arrow keys. Repaints the list, a hint line and the prompt in place until Enter, then leaves the list as it was printed with the answer behind the prompt. Repaints bypass the session transcript, so the log holds the menu and its answer once. Returns `Rows` (0-based positions picked with the keys) and `Text` (what was typed). With `-EnterOpensGroup` Enter on a highlighted group opens or closes it instead of taking it, and the hint line says so; Space still ticks it where several may be picked. Call it only when [Test-MenuKeyInput](#test-menukeyinput) returns `$true`. Reads no configuration.
- **Parameters:** -Option, -Prompt, -ForegroundColor, -DefaultRow, -Open, -Multiple, -EnterOpensGroup, -PageSize, -Detached
- **Usage:** `Read-MenuSelection -Option $displayItems -Prompt "Select one: " -Multiple`

The wait for a key is polled, so Ctrl+C stops it at once. When the window is moved or resized the menu is repainted in place as soon as the size settles. After an error message the printed list can no longer be repainted; `-Detached` makes the next arrow key draw a copy above the prompt, which is removed again. If the window becomes shorter than the menu, the rows that scrolled out at the top stay in the scrollback.

**See also:** [Step-MenuState](#step-menustate), [Format-MenuView](#format-menuview)

## [Refresh-BrowserTabs](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Refresh-BrowserTabs.ps1)

- **Description:** Hard-refreshes (Ctrl+Shift+R) every tab of every open Firefox, Chrome, Edge, and Brave window exactly once. Reads the real browser tab strip through UI Automation ([Get-BrowserTab](window.md#get-browsertab)) and activates each tab directly ([Select-BrowserTab](window.md#select-browsertab)) before sending the refresh, so page-content `role="tab"` widgets no longer inflate the count and no tab is refreshed twice; every keystroke goes through [Send-KeyStroke](window.md#send-keystroke); falls back to a Ctrl+Tab cycle bounded by the accurate tab count, then to refreshing only the active tab, when selection is unavailable. Verifies foreground focus per window first and skips any window it cannot focus, then sends every key with the window's handle, so the window is confirmed in front - and brought back when another app took the foreground - before each key (selecting a tab neither needs nor keeps focus); when the window cannot be brought back, it stops on that window, sends it no further key and names it in a warning at the end. Restores each window's originally-active tab afterwards (falling back to the first tab when it cannot be determined or re-selected). Called by `Set-SystemTheme` to apply theme changes instantly without a manual refresh, as its opt-in `RefreshBrowserTabs` step (off by default - enable it via `SystemTheme.Steps.RefreshBrowserTabs` or `-Include RefreshBrowserTabs`).
- **Usage:** `Refresh-BrowserTabs`

Acquires verified foreground focus for each browser window via `Confirm-WindowForeground` (skipping any window it cannot focus), then enumerates the window's real chrome tabs through UI Automation with [Get-BrowserTab](window.md#get-browsertab) - excluding `role="tab"` widgets that web pages expose inside their document so the count is not inflated. Each tab is activated with [Select-BrowserTab](window.md#select-browsertab) (its `SelectionItemPattern`, confirmed selected) and hard-refreshed with `SendKeys` (`Ctrl+Shift+R`), guaranteeing each tab is hit exactly once without relying on `Ctrl+Tab` keystrokes landing. If no tab is selectable it falls back to a deterministic `Ctrl+Tab` cycle bounded by the accurate tab count, and if UI Automation exposes no tabs at all it refreshes only the active tab. Because refreshing moves the selection, the originally-active tab is recorded beforehand (each tab's `IsSelected` state from [Get-BrowserTab](window.md#get-browsertab)) and re-selected afterwards - in the cycle fallback it is restored with `Ctrl+1`..`Ctrl+8`; when the original tab is unknown or beyond the eighth, the window is left on its first tab. Supported process names (`firefox`, `chrome`, `msedge`, `brave`) match the browsers configured under `Universal.Browsers` in `Configuration.psd1`.

```powershell
# Refresh tabs in every open browser
Refresh-BrowserTabs

# Verbose diagnostic output
Set-LogLevel Verbose { Refresh-BrowserTabs }
```

**See also:** [Set-SystemTheme](system.md#set-systemtheme), [Get-BrowserTab](window.md#get-browsertab), [Select-BrowserTab](window.md#select-browsertab)

## [Register-DeferredAction](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Register-DeferredAction.ps1)

- **Description:** Queues work an opener hands back to the flow that called it, to run when the flow drains the queue with [Complete-DeferredActions](#complete-deferredactions). A launch action often has a slow tail that is pure waiting on its own application, and every action queued behind it used to pay that wait; an action that declares `-Deferred` (which `Open-Workspace` injects the way it injects `-CurrentWorkspace`) launches, registers the remainder here with the arguments it needs, and returns at once. Nothing here is specific to any application: the registry holds a label, a scriptblock and the hashtable to splat into it. The scriptblock keeps the session state it was created in, so a function defined in the registering module resolves when the flow runs it from another. The parameters are copied at registration.
- **Parameters:** -Label, -Action, -Parameters
- **Usage:** `Register-DeferredAction -Label "Obsidian workspace [$Name]" -Parameters @{ CliPath = $cli; Vault = $vault; Name = $Name; ColdStart = $true } -Action { param([string]$CliPath, [string]$Vault, [string]$Name, [bool]$ColdStart) Complete-ObsidianWorkspaceLoad -CliPath $CliPath -Vault $Vault -Name $Name -ColdStart:$ColdStart }`

The queue is module state of the Helper module and lives for the process, so a flow that lets openers register must also drain, or a tail queued by one open would run inside the next. [Open-Obsidian](application.md#open-obsidian) is the opener that ships with a deferred tail.

| Parameter     | Type        | Default | Description                                                                                          |
| ------------- | ----------- | ------- | ---------------------------------------------------------------------------------------------------- |
| `-Label`      | string      | -       | Mandatory. What the tail does, for the warning the drain writes when it throws.                     |
| `-Action`     | scriptblock | -       | Mandatory. The tail. Declares a `param` block matching the keys of `-Parameters`, or takes none.     |
| `-Parameters` | hashtable   | `@{}`   | Splatted into `-Action` when it runs. Copied now, so the caller's locals may go out of scope.       |

**See also:** [Complete-DeferredActions](#complete-deferredactions)


## [Remove-PrunedAppSettings](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Remove-PrunedAppSettings.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project), run on its staging folder only. Deletes every file at the top level of `-Path` that matches one of the `-Prune` globs (default `appsettings*.json`) and none of the `-Keep` names or globs (the expanded `ApiKeep`, by default `appsettings.json` and `appsettings.<Environment>.json`). Matching is case-insensitive and subfolders are not touched. Returns the names of the deleted files. Supports `-WhatIf`.
- **Parameters:** -Path, -Keep, -Prune
- **Usage:** `Remove-PrunedAppSettings -Path $staging -Keep "appsettings.json", "appsettings.my-client-test.json" -Prune "appsettings*.json"`

## [Rerun-LastCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Rerun-LastCommand.ps1)

- **Description:** Reruns a recent command in a fresh, non-admin PowerShell shell. When an operation fails in a way that requires a clean shell environment (e.g., RPC errors, layout verification failures), it reads the PSReadLine history, offers the recent non-rerun commands for selection (or auto-selects the most recent with `-AutoAccept`; an exact caller-supplied `-Command` bypasses the history entirely), opens Windows Terminal in the current directory running the selected command, and closes the original window by posting `WM_CLOSE` to its handle - a deterministic close that needs no focus and synthesizes no input. Caller-specific recovery such as workspace layout, FancyZones, desktop, cache, or RPC preparation is handled before invoking this generic rerun helper. It releases stuck keyboard modifiers and a stranded mouse button via `Reset-KeyboardModifiers` (Window module, when available) before the tab-close passes, and again as its last act before exiting through `Invoke-RerunLastCommandExit`, healing the stuck-modifier input lockup.
- **Parameters:** -NumberOfLastTriggeringCommands, -ErrorMessage, -AutoAccept, -Command
- **Usage:** `Rerun-LastCommand`, `Rerun-LastCommand -AutoAccept`, `Rerun-LastCommand -NumberOfLastTriggeringCommands 10`, `Rerun-LastCommand -ErrorMessage "An error that needs a fresh shell occurred"`, `Rerun-LastCommand -AutoAccept -Command "Open-Workspace -Workspace 'MyWorkspace'"`

Recovers from failures that require a pristine shell by reading the PSReadLine history file (`HistorySavePath`) and presenting the last N typed commands, filtered to skip blanks, duplicates, and prior `Rerun-LastCommand` invocations. When `-Command` is supplied, that exact command is rerun and PSReadLine history is not consulted at all - the shared history file is written incrementally by every open pwsh session, so its most recent line can be a command typed in another window; `Open-Workspace` records its resolved invocation through `Set-WorkspaceRerunCommand` (Window module state, never the environment) and `Set-WorkspaceWindowLayout` passes it through on escalation. The chosen command is run via `Open-Terminal` in a new Windows Terminal tab, prefixed with a `Set-Location` back to the original working directory. The `AppActivate` call that focuses Windows Terminal before the respawn loads the `Microsoft.VisualBasic` assembly first inside a try/catch, so a missing assembly can no longer abort the respawn after the retry markers were persisted. After launching, the original window is closed by posting `WM_CLOSE` straight to its handle and the process exits through `Invoke-RerunLastCommandExit`.

The close used to be a synthesized `Ctrl+Shift+W` sent to the refocused window - a shortcut that closes the very window hosting this process, so Windows Terminal tore the process down mid-injection, before the Ctrl and Shift key-ups were sent. Both modifiers then stayed logically held for the rest of the desktop session (the fresh shell typed uppercase and PSReadLine read Enter as `Shift+Enter`, so commands stopped submitting), and no self-heal could catch it because nothing runs after a process closes its own host window. `WM_CLOSE` needs no focus and synthesizes no input, so it closes the window whether or not it is foreground. One behavioral note: if `Terminate-WindowsTerminalTabs` failed to close a tab, closing the window may raise Windows Terminal's own close-all-tabs confirmation, which its `confirmCloseAllTabs` setting governs.

| Parameter                         | Description                                                         |
| --------------------------------- | ------------------------------------------------------------------- |
| `-NumberOfLastTriggeringCommands` | Number of recent commands to display for selection. Default is `5`. |
| `-ErrorMessage`                   | Optional custom message shown before the command selection menu.    |
| `-AutoAccept`                     | Skips the menu and automatically selects the most recent command.   |
| `-Command`                        | Exact command to rerun; PSReadLine history is not consulted at all. |

```powershell
# Interactive selection from the last 5 commands (default error message)
Rerun-LastCommand

# Automatically rerun the most recent command, no prompt
Rerun-LastCommand -AutoAccept

# Show more history and a custom message before selecting
Rerun-LastCommand -NumberOfLastTriggeringCommands 10 -ErrorMessage "Layout verification failed; rerunning in a fresh shell"

# Rerun exactly this command; history is never read
Rerun-LastCommand -AutoAccept -Command "Open-Workspace -Workspace 'MyWorkspace'"
```

**See also:** [Resolve-Selection](helper.md#resolve-selection), [Open-Terminal](application.md#open-terminal), [Invoke-RerunLastCommandExit](helper.md#invoke-rerunlastcommandexit), [Initialize-WorkspaceWindowLayoutRerun](window.md#initialize-workspacewindowlayoutrerun)

## [Resolve-EfMigrationDbContext](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-EfMigrationDbContext.ps1)

- **Description:** Resolves which DbContext (if any) to pass to `dotnet ef` migration commands and whether an explicit `--context` flag is required. Fast-paths single-context migration projects (exactly one `*ModelSnapshot.cs`) by skipping both the project-wide source scan and the slow `dotnet ef dbcontext list` design-time build; ambiguous or empty projects fall back to full discovery, prompting the user when more than one context is present. Used by `EfCoreMigrationWizard`.
- **Parameters:** -MigrationProject, -StartupProjectDirectory, -MigrationsProjectPath, -StartupProjectPath, -SolutionRoot
- **Usage:** `Resolve-EfMigrationDbContext -MigrationProject $proj -MigrationsProjectPath "src\MyProject.Migrations" -StartupProjectPath "src\MyProject.Api" -SolutionRoot "<DevRoot>\MySolution"`

Determines the DbContext name and the `--context` decision for migration commands. The fast path relies on the fact that a migrations assembly has exactly one `*ModelSnapshot.cs` per DbContext: a single snapshot means a single context, which `dotnet ef` can resolve without `--context`, so the function returns immediately and avoids a multi-second design-time build. When zero or multiple snapshots make the context ambiguous, it scans the migration and startup project sources for `DbContext` classes and uses `dotnet ef dbcontext list` as the authority, prompting for selection if several contexts exist. Returns a hashtable with keys `ContextName` (string or `$null`) and `UseExplicitContext` (bool).

| Parameter                  | Description                                                                                                               |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| `-MigrationProject`        | Selected migration-project descriptor (from `Find-EfMigrationProjects`); uses its `.Path` and `.SnapshotFile`. Mandatory. |
| `-StartupProjectDirectory` | Full path to the startup project directory, used for source-scan disambiguation. Optional.                                |
| `-MigrationsProjectPath`   | Relative migrations project path passed to `dotnet ef` (`--project`). Mandatory.                                          |
| `-StartupProjectPath`      | Relative startup project path passed to `dotnet ef` (`--startup-project`). Optional.                                      |
| `-SolutionRoot`            | Working directory for the `dotnet ef` invocation (solution root). Mandatory.                                              |

```powershell
# Resolve the DbContext for a migration project, with startup project for disambiguation
$ctx = Resolve-EfMigrationDbContext -MigrationProject $proj -StartupProjectDirectory $dir `
    -MigrationsProjectPath "src\MyProject.Migrations" -StartupProjectPath "src\MyProject.Api" `
    -SolutionRoot "<DevRoot>\MySolution"

# $ctx.ContextName        -> e.g. "MyContext" (or $null if none resolved)
# $ctx.UseExplicitContext -> $true when --context must be passed explicitly
```

## [Resolve-HostingTerminalTab](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-HostingTerminalTab.ps1)

- **Description:** Identifies the Windows Terminal window and tab the current shell is running in, by walking up the parent-process chain until a `WindowsTerminal` parent appears and, when that process hosts several windows, telling this shell's window apart by its project tab title or a short title probe. A flow that closes terminal tabs has to know which one it is standing on, because closing that tab mid-run kills the flow, and a flow that opens tabs "in this window" has to know which window that is.
- **Usage:** `$own = Resolve-HostingTerminalTab`

Answering the question by taking the *first* `WindowsTerminal` process picks the wrong window whenever more than one is running - the normal state after an `-Alongside` workspace open - which is why the parent chain is walked instead (capped at 16 hops, so a cycle cannot spin forever).

The parent chain narrows the answer to a process, not a window: current Windows Terminal versions host every window in one `WindowsTerminal` process, so all windows share its process ID. When the hosting process has more than one window, the shell's own window is found in two steps. First, when `WT_PROJECT_TAB` is set and exactly one window's title (its active tab) is that title, that window is the one - a tab opened with `--suppressApplicationTitle` cannot retitle itself, so this is the only way for it. Otherwise a unique marker is written to the shell's console title, the window whose title shows it within 500 ms is the one (the window title mirrors the *active* tab, which is this tab whenever the command was typed), and the original title is restored. Windows Terminal shows a title change up to about 200 ms late, so the function returns only once the marker is gone from the tab strip and the window title, waiting at most 1000 ms: a caller that reads the tab strip next then finds its own tab under `TabTitle`. When neither identifies a window, the first one is returned as before.

The tab within that window is named by `WT_PROJECT_TAB` when it is set: `Open-Terminal` writes it into every tab it creates and it survives `--suppressApplicationTitle`, which stops the window title from reflecting anything the shell sets. Otherwise the shell's own title is used.

Returns a `PSCustomObject` with `Handle`, `ProcessId`, `TabTitle` and `Exact`, or `$null` when the shell is not hosted by Windows Terminal at all (a bare console, an IDE terminal, a scheduled task) - which callers should read as "no tab of mine is at risk". Used by [Close-Workspace](workflow.md#close-workspace) to defer its own tab to the process-exit seam, by [Close-ProjectTerminals](workflow.md#close-projectterminals) to never close the tab it runs in, by [Close-Project](workflow.md#close-project) and [Open-ProjectTerminals](workflow.md#open-projectterminals) to find the hosting window to return focus to, and by [Open-Terminal](application.md#open-terminal) to activate the caller's window before it opens tabs in window `0`. `Exact` is `$true` when the window was identified (the only window of the hosting process, the one window showing `WT_PROJECT_TAB`, or the window that reflected the probe) and `$false` when it is the first of several taken as a guess; `Open-Terminal` activates only an identified window.

```powershell
# Close every tab except the one this command is running in
$own = Resolve-HostingTerminalTab
foreach ($tab in $tabs) {
	if ($own -and $own.Handle -eq $windowHandle -and $own.TabTitle -eq $tab) { continue }
	Close-WindowsTerminalTab -WindowHandle $windowHandle -TabTitle $tab
}
```

**See also:** [Get-TargetTerminalWindow](#get-targetterminalwindow), [Close-WindowsTerminalTab](#close-windowsterminaltab), [Close-Workspace](workflow.md#close-workspace)

## [Resolve-MenuAnswer](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-MenuAnswer.ps1)

- **Description:** Finds the menu options a typed answer names, for [Resolve-Selection](#resolve-selection). An answer is a number or a name, or several separated by spaces or commas; one that holds a separator is first tried whole, so an option with a space in its name can be typed. Names match in any case and each option is returned once, in the order it was named. Returns `Picked` and `Invalid`. Reads no configuration.
- **Parameters:** -Text, -OptionList, -LookupMap
- **Usage:** `(Resolve-MenuAnswer -Text "1, gamma" -OptionList @("Alpha", "Beta", "Gamma")).Picked`

`-LookupMap` is the lookup [ProcessGroupRecursive](#processgrouprecursive) builds for a hierarchical menu; the matching entries are returned instead of strings.

## [Resolve-NpmInstallCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-NpmInstallCommand.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Returns the `UiInstall` command unchanged, except that `npm ci` becomes `npm install` when the UI folder has neither a `package-lock.json` nor an `npm-shrinkwrap.json`, since `npm ci` refuses to run without a lockfile.
- **Parameters:** -Command, -UiPath
- **Usage:** `Resolve-NpmInstallCommand -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"`

## [Resolve-ProjectPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-ProjectPath.ps1)

- **Description:** Resolves a project's file paths from the configuration mappings. Looks the project up in `Configuration.ProjectTerminals` (or `Configuration.RepositoryGroups` with `-ForRepository`) and walks the dot-notation reference through `MachineSpecificPaths` to produce the actual path(s). Can return a single named path or the full collection of paths for a project.
- **Parameters:** -ProjectName, -PathKey, -ForRepository, -RepositoryEntry
- **Usage:** `Resolve-ProjectPath -ProjectName MyProject`, `Resolve-ProjectPath -ProjectName MyProject -PathKey "Api"`, `Resolve-ProjectPath -ProjectName MyRepo -ForRepository`

In project mode (the default), the function finds the matching entry in `Configuration.ProjectTerminals`, resolves its `BasePath` against `MachineSpecificPaths`, then returns either the value of the requested `-PathKey` or every path listed under the project's `Paths`. In repository mode (`-ForRepository`), it instead reads `Configuration.RepositoryGroups`, resolves the `LocalPath` against `MachineSpecificPaths`, builds the remote URL from `Configuration.Universal.GitHub.Base` plus the value `UrlPath` resolves to inside `Configuration.Universal.GitHub` (a leading `Universal.GitHub.` in `UrlPath` is stripped first), and returns a `PSCustomObject` with `RepositoryUrl` and `LocalPath`. Unknown projects, missing path keys, or unresolvable (null) path segments log an error through `Write-LogError` and abort with `break`.

| Parameter        | Description                                                                                                                                          |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-ProjectName`   | Project (or repository) key from configuration. Required.                                                                                            |
| `-PathKey`       | Optional single path key to return - one of the project's `ProjectTerminals` `Paths` entries (e.g. `Api`, `Root`). Omit to return all paths defined for the project. Ignored in repository mode. |
| `-ForRepository` | Switch. Resolve against `RepositoryGroups` and return a `PSCustomObject` with `RepositoryUrl` and `LocalPath` instead of plain project paths. `LocalPath` is empty when this machine has no path for the repository; an unknown name logs an error and returns nothing, without ending the caller's loop. |
| `-RepositoryEntry` | With `-ForRepository`, the `RepositoryGroups` entry to resolve instead of the first one named `-ProjectName`, so two entries that share a name each keep their own URL and path. |

```powershell
# Resolve a single named path for a project
$path = Resolve-ProjectPath -ProjectName MyProject -PathKey "Api"
Write-Host "Project at: $path"

# Return every path configured for the project
Resolve-ProjectPath -ProjectName MyProject

# Resolve a repository: returns { RepositoryUrl, LocalPath }
$repo = Resolve-ProjectPath -ProjectName MyRepo -ForRepository
```

## [Resolve-ProjectTerminalTab](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-ProjectTerminalTab.ps1)

- **Description:** Reads one `ProjectTerminals` path entry into the tab it describes. A tab is written in any of six shapes - a path key, the `DEFAULT` and `WSL` keywords, and three hashtable forms - and this is the single reader of all six, shared by [Open-ProjectTerminals](workflow.md#open-projectterminals) and [Run-Project](#run-project) so `op` and `rp` can never disagree about what a project's tabs are. Returns `Key`, `Title` (`<Project>.<Key>`), `Kind` (`Path`, `Default` or `WSL`), `Path` and `Distribution`.
- **Parameters:** -ProjectName, -PathEntry
- **Usage:** `Resolve-ProjectTerminalTab -ProjectName "MyProject" -PathEntry "Api"`, `Resolve-ProjectTerminalTab -ProjectName "MyProject" -PathEntry @{ Key = "WSL"; Path = "/mnt/c/Dev/MyProject" }`

| Entry                                 | Kind      | Path                                        |
| ------------------------------------- | --------- | ------------------------------------------- |
| `"PathKey"`                           | `Path`    | Resolved through [Resolve-ProjectPath](#resolve-projectpath) |
| `"DEFAULT"`                           | `Default` | None - the shell's own starting directory   |
| `"WSL"`                               | `WSL`     | None - the distribution's home directory    |
| `@{ Key = "WSL"; Path = "/mnt/c/x" }` | `WSL`     | That path, as WSL sees it                   |
| `@{ Key = "Name"; Path = "C:\path" }` | `Path`    | That path, verbatim                         |
| `@{ Key = "Name" }`                   | `Default` | None - a plain tab with a custom title      |

`Kind` is deliberately not "does it have a path": a WSL path and a Windows path are both paths, but they reach a tab through entirely different machinery - `wsl.exe --cd` against the tab's commandline versus `Set-Location` inside pwsh - so the two must never fall into the same branch. That is exactly the bug the function was extracted for: `Run-Project` read `@{ Key = "WSL"; Path = "/mnt/c/..." }` as an ordinary explicit path and ran `Set-Location -Path '/mnt/c/...'`, which PowerShell resolves against the current drive, sending the tab to `C:\mnt\c\...`.

A `WSL` tab carries the configured `DefaultWSLDistribution`, and `$null` when it is unset - which callers read as "skip this tab", the same no-op every other WSL feature performs without it.

**See also:** [Open-ProjectTerminals](workflow.md#open-projectterminals), [Run-Project](#run-project), [Open-WSLTab](application.md#open-wsltab), [Resolve-ProjectPath](#resolve-projectpath)

## [Resolve-PublishPackageLayout](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-PublishPackageLayout.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). Expands `OutputRoot`, `PackageFolder`, `ApiName`, `UiName` and `ZipRoot` for one profile with [Expand-PublishName](#expand-publishname) (`NameTransform` applies to `{Profile}`, `{Part}` is `api` / `ui`, `{Environment}` is `-Environment`, else the profile name) and returns `OutputRoot`, `PackageFolder` and one target per part. A target's `Kind` is `Zip` (`Archive = $true` and a name: `<PackageFolder>\<Name>.zip`), `Folder` (`Archive = $false` and a name: `<PackageFolder>\<Name>`), `Root` (an empty name: the files go straight into the package folder) or `Unknown`; it also carries `Path`, `Leaf` and `ZipRoot`. `{Version}` is the version of the part being named: `-ApiVersion` in `ApiName`, `-UiVersion` in `UiName`, and the matching one in `ZipRoot` - a part is never named with the other part's version. In `OutputRoot` and `PackageFolder` it is `-ApiVersion`, or `-UiVersion` when there is no API version, and using it there with no version known throws. A part whose name (or, with `ZipLayout = Wrapped`, `ZipRoot`) uses `{Version}` while its own version is not known gets the `Kind` `Unknown` (`Path`, `Leaf` and `ZipRoot` are `$null`): it cannot be written, and a part-only run cannot tell which file in the package folder is that part's. Throws when `OutputRoot` is empty, when `PackageFolder` is empty, rooted or resolves outside `OutputRoot` (an `All` run empties the package folder, so it must never be `OutputRoot` itself), and on an `All` run whose two names are both empty or resolve to the same output (a check skipped when either target is `Unknown`).
- **Parameters:** -Settings, -Profile, -Project, -Date, -Part, -PathTokens, -ApiVersion, -UiVersion, -Environment
- **Usage:** `Resolve-PublishPackageLayout -Settings $settings -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens)`, `Resolve-PublishPackageLayout -Settings $settings -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens) -ApiVersion "1.4.0" -UiVersion "2.0.1"`

## [Resolve-PublishProjectPaths](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-PublishProjectPaths.ps1)

- **Description:** Resolves a configured project's API and UI folders for [Publish-Project](#publish-project) from the expanded `PathTemplates.Projects` (`$global:MachineSpecificPaths`). The node is found, in order, at `-BasePath` (a project's `PublishProject` entry may set `BasePath = "Projects.MyOrg.MyProject"`), at `Projects.<Project>`, as the first node named `<Project>` anywhere under `Projects` (a breadth-first walk, so a grouped layout `Projects.<Group>.<Project>` needs no `BasePath`), or through the `BasePath` of the `ProjectTerminals` entry with that `Name`. The API folder is the node's `Api` key, else its `Backend` key; the UI folder its `Ui` key. Returns a record with `Found`, `Api`, `Ui` and `BasePath`; `Api` / `Ui` are `$null` when the node has no such key.
- **Parameters:** -Project, -BasePath, -Paths, -Configuration
- **Usage:** `Resolve-PublishProjectPaths -Project "MyProject"`, `Resolve-PublishProjectPaths -Project "MyProject" -BasePath "Projects.MyOrg.MyProject"`

## [Resolve-PublishProjectSteps](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-PublishProjectSteps.ps1)

- **Description:** Resolves which optional [Publish-Project](#publish-project) steps run and returns an ordered step map. `InstallDependencies`, `PruneAppSettings`, `UiRequire` (check the `UiRequire` files of every selected profile before anything builds) and `VerifyMarkers` (require `ApiMarker` / `UiMarker`), all on by default, resolve through [Resolve-Steps](#resolve-steps) exactly like `RunProject.Steps`: per step, `-Skip` beats `-Include` beats `PublishProject.Steps.<Name>` (a boolean, or a per-machine-type hashtable with a `Default`) beats the default. `OpenFolder` is tri-state and resolved here: `-Skip` makes it `$false` (with a warning when it is also in `-Include`), `-Include` makes it `$true`, otherwise the config value (`"Ask"`, `$true` or `$false`, or a per-machine-type hashtable of those with a `Default`), and finally `"Ask"`.
- **Parameters:** -Skip, -Include, -Configuration
- **Usage:** `Resolve-PublishProjectSteps`, `Resolve-PublishProjectSteps -Skip InstallDependencies`

**See also:** [Resolve-Steps](#resolve-steps), [Resolve-RunProjectSteps](#resolve-runprojectsteps)

## [Resolve-PublishUiBuild](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-PublishUiBuild.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project): picks the `UiBuild` command template for one profile. `UiBuild` is one template for every profile, or a per-profile table whose `Default` covers the profiles it does not name (`@{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" }`). Returns the template for the profile (keys match case-insensitively), or `$null` when the setting is empty or the table neither names the profile nor has a `Default`.
- **Parameters:** -UiBuild, -Profile
- **Usage:** `Resolve-PublishUiBuild -UiBuild @{ Default = "npm run build"; "my-client-prod" = "npm run build:prod" } -Profile "my-client-prod"`

## [Resolve-RunProjectSteps](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-RunProjectSteps.ps1)

- **Description:** Resolves which optional `Run-Project` steps should run - a thin wrapper over [Resolve-Steps](#resolve-steps), the same shape as `Resolve-KillAllSteps`. Per step, `-Skip` beats `-Include` beats config (`RunProject.Steps.<Name>` - a plain boolean or a per-machine-type hashtable with a `Default` fallback) beats the built-in defaults. `Docker` is the one step so far, on by default.
- **Parameters:** -Skip, -Include
- **Usage:** `Resolve-RunProjectSteps`, `Resolve-RunProjectSteps -Skip Docker`

Docker on by default reproduces the classic behavior - it is inert unless a project's mapping actually declares `DatabaseProviders` or `UsesDocker`. Its purpose is the opposite direction: a setup that runs its databases locally (no Docker at all) sets `RunProject = @{ Steps = @{ Docker = $false } }` once in `Configuration.local.psd1` instead of stripping provider metadata from every project mapping, and `Run-Project` then never touches Docker - not even the database provider prompt.

```powershell
# The step map a parameterless Run-Project would use with the current config
Resolve-RunProjectSteps

# Docker forced off for one resolution
Resolve-RunProjectSteps -Skip Docker
```

**See also:** [Resolve-Steps](#resolve-steps), [Run-Project](#run-project), [Resolve-KillAllSteps](system.md#resolve-killallsteps)

## [Resolve-Selection](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-Selection.ps1)

- **Description:** The canonical interactive menu selector used throughout the system. Presents a numbered menu and returns the selected option(s), picked with the arrow keys or typed by number or name. Supports a flat mode (simple Yes/No or custom option list, shown inside groups when `-OptionGroups` is given; a group stands for every option in it when several may be picked) and a hierarchical mode (when `-GroupsConfig` is provided) that navigates nested groups - each item is selectable by its dot-notation index path (`1.2`) or by its own group/item name - with automatic expansion of parent groups, and returns the matching lookup entries (`GroupName`, `SubgroupName`, `PathNames`, `Path`, `StructureType`, ...) rather than strings. Invalid items in `-InputObject` are reported and the valid ones returned, in both modes. Honors a default option via `-DefaultOptionIndex` so pressing Enter with no input selects it, and doubles as a destructive-action safeguard via `-ConfirmationMessage`.
- **Parameters:** -OptionList, -InputObject, -MenuTitle, -HideMenuTitle, -HideSelection, -PromptMessage, -HidePromptMessage, -AllowEmptyPromptResponse, -AllowMultipleSelections, -DefaultOptionIndex, -ConfirmationMessage, -GroupsConfig, -OptionGroups
- **Usage:** `Resolve-Selection`, `Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma")`, `Resolve-Selection -OptionList @("English", "Espanol", "Francais") -PromptMessage "Select a language"`, `Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma") -DefaultOptionIndex 1`, `Resolve-Selection -GroupsConfig $Configuration.BrowserGroups -AllowMultipleSelections`, `Resolve-Selection -ConfirmationMessage "Are you sure?"`

| Key                               | Effect                                                                                                      |
| --------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Up, Down                          | Move the highlight, wrapping around. Home, End, PageUp and PageDown jump.                                     |
| Space                             | With `-AllowMultipleSelections`: tick or untick the highlighted option.                                       |
| Right, Left                       | Nested menus: open the highlighted group; close it, or go to the group around the highlighted option.         |
| Tab                               | Nested menus: open every group, or close them all when none is closed.                                       |
| Enter                             | Take the ticked options, otherwise the highlighted one, otherwise what is typed. With `-OptionGroups`, on a highlighted group with nothing ticked or typed: open or close it. |
| Any other character               | Type a number or name. This clears the highlight and the ticks; an arrow key clears the typed text.          |
| Escape                            | Start over, with the groups open or closed as at the start. It does not cancel; Ctrl+C does.                 |

The highlight starts on the default option when there is one. Otherwise there is none until the first arrow key, so Enter on an untouched menu keeps the meaning its prompt gives it. `MenuPageSize` in `Configuration.psd1` is the number of options shown at a time (`15`; `0` shows all), with the number of hidden ones below; the list scrolls with the highlight, and a hidden option can also be typed. A nested menu starts with its top groups only; `MenuOpenLevels` is the number of levels open at the start (`1`; `0` shows all). A closed group shows how many options it holds, and how many of them are ticked: `+ [4] Server (28, 2 ticked)`. The keys need a console ([Test-MenuKeyInput](#test-menukeyinput)); elsewhere the whole list is shown and the answer is typed, as it is with `-HideSelection`.

A typed answer that names several options is asked again unless `-AllowMultipleSelections` is set. When picks from a hierarchical menu overlap (a group and one of its items), each entry is returned once.

Used by `Open-Browser`, `Open-Project`, `Set-Locale`, `Set-DisplayLanguage`, `Configure-NerdFont`, and others as the shared selection primitive. In flat mode it accepts a number (1-based) or the literal option text. In hierarchical mode (`-GroupsConfig`), parent groups expand to their direct children automatically, and `-AllowMultipleSelections` permits space/comma-separated picks. Pre-selected values can be passed via `-InputObject` (or the pipeline) to skip the interactive prompt entirely. An invalid hierarchical pre-selection reports the offending value(s) (naming the caller) and returns `$null` rather than executing a bare `break`, which would propagate out of the function into the nearest loop in the caller (e.g. `Open-Workspace`'s action loop) and silently abort every remaining action - callers already handle `$null`.

**A flat list inside groups (`-OptionGroups`).** `-OptionList` stays the list of options and `-OptionGroups` is the same list as a tree, the one [Expand-MenuGroups](#expand-menugroups) keeps for a section. The menu shows the options inside their groups and numbers them accordingly (`2.1`), and the answer is what it is without groups: the names picked. Enter and Right open a group. With `-AllowMultipleSelections` a group can be picked as well, and stands for every option in it: ticked with Space, or by its name or number, typed or passed as `-InputObject`. Each option is returned once, however often it was picked, and an option goes before a group of the same name. In a menu that takes one answer a group is an invalid selection. An option that is not in the tree, such as an `All` the caller adds, is shown below it. An option can be picked by name whether or not its group is open. A default option is not highlighted, because its group may be closed; Enter on an untouched menu still returns it. An empty or `$null` tree shows the flat list. Every menu built from a section that may have [groups](../configuration/configuration-reference.md#menu-groups) uses it.

`-ConfirmationMessage` turns the menu into a safeguard for destructive actions (used by [Docker-Cleanup](workflow.md#docker-cleanup)): the message is rendered as the prompt in red, and when the OptionList contains "No" - it does by default - pressing Enter selects it, so the destructive path always takes an explicit "Yes". An explicitly passed `-PromptMessage` or `-DefaultOptionIndex` still wins, and `-InputObject` bypasses the prompt entirely, so never pass it on a confirmation call.

| Parameter                   | Type       | Description                                                                                            |
| --------------------------- | ---------- | ------------------------------------------------------------------------------------------------------ |
| `-OptionList`               | `string[]` | Flat list of options to display (default: `@("Yes", "No")`). Ignored when `-GroupsConfig` is provided. |
| `-InputObject`              | `string[]` | Pre-selected option(s), also accepted from the pipeline. Skips the interactive menu when supplied.     |
| `-MenuTitle`                | `string`   | Title shown at the top of the menu (default: `"[Available Options]"`).                                 |
| `-HideMenuTitle`            | `switch`   | Suppresses the menu title.                                                                             |
| `-HideSelection`            | `switch`   | Hides the numbered option list, so only the title and prompt are shown.                                |
| `-PromptMessage`            | `string`   | Custom prompt text shown before the menu; a generic prompt is used when omitted.                       |
| `-HidePromptMessage`        | `switch`   | Suppresses the prompt message.                                                                         |
| `-AllowEmptyPromptResponse` | `switch`   | Returns `$null` on empty input instead of re-prompting (when no default is set).                       |
| `-AllowMultipleSelections`  | `switch`   | Several items can be ticked with Space, or typed as space/comma-separated numbers or names.            |
| `-DefaultOptionIndex`       | `int`      | 1-based index of the option returned when the user presses Enter (`0` = no default).                   |
| `-ConfirmationMessage`      | `string`   | Destructive-action safeguard: shows the message as a red prompt and defaults Enter to "No".            |
| `-GroupsConfig`             | `object`   | Hierarchical group definitions (hashtable). Enables nested menu navigation and expansion.              |
| `-OptionGroups`             | `object[]` | The options of `-OptionList` inside their groups. With `-AllowMultipleSelections` a group stands for every option in it, otherwise it cannot be picked. Ignored with `-GroupsConfig`. |

```powershell
# Basic flat menu - the user has to choose
Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma")

# With a default - pressing Enter selects "Alpha"
# Prompt shows: Enter selection by number or name (default: Alpha):
Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma") -DefaultOptionIndex 1

# Custom prompt text
Resolve-Selection -OptionList @("English", "Espanol", "Francais") -PromptMessage "Select a language"

# Hierarchical browser-group menu with multi-select support
Resolve-Selection -GroupsConfig $Configuration.BrowserGroups -AllowMultipleSelections

# The workspaces inside their groups; returns the picked name
Resolve-Selection -OptionList @(Get-OrderedNames $Configuration.WorkspaceActions) -OptionGroups @(Get-ConfigSetting -Path 'MenuGroups.WorkspaceActions' -Default @())

# Destructive-action safeguard: red prompt, Enter defaults to "No"
if ((Resolve-Selection -ConfirmationMessage "Are you sure you want to delete all volumes?") -eq "Yes") { ... }
```

## [Resolve-Steps](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-Steps.ps1)

- **Description:** The generic step-map resolver shared by every configurable step set (`Resolve-KillAllSteps` and `Resolve-SystemThemeSteps` in the System module, `Resolve-BootstrapSteps` in the Bootstrap module, and `Resolve-RunProjectSteps` in this module are thin wrappers over it). Per step, single-pass tri-state resolution: `-Skip` beats `-Include` beats config (a plain boolean, or a per-machine-type hashtable with a `Default` fallback - the `BootstrapConfig.Steps.WSL` shape) beats the built-in `-Defaults`. `$false` is a real config value, so booleans resolve with explicit `$null` checks rather than truthiness. Returns an ordered hashtable of step name → boolean in the order `-Defaults` defines; the only side effect is a warning for each step that appears in both `-Skip` and `-Include` (the step is skipped).
- **Parameters:** -Defaults (ordered step → default map, defines the step set and order), -ConfigSteps (the configuration `Steps` hashtable, or `$null`), -Skip, -Include
- **Usage:** `Resolve-Steps -Defaults ([ordered]@{ Docker = $true }) -ConfigSteps $global:Configuration.KillAll.Steps`, `Resolve-Steps -Defaults $defaults -ConfigSteps $configSteps -Skip Docker, Browsers`

**See also:** [Resolve-KillAllSteps](system.md#resolve-killallsteps), [Resolve-SystemThemeSteps](system.md#resolve-systemthemesteps), [Resolve-BootstrapSteps](bootstrap.md#resolve-bootstrapsteps), [Resolve-RunProjectSteps](#resolve-runprojectsteps)

## [Resolve-TranscriptTrack](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-TranscriptTrack.ps1)

- **Description:** Pure helper of [Get-VideoTranscript](#get-videotranscript): picks the caption track of a video for one language. Reads the video metadata the caption tool wrote (parsed with `ConvertFrom-Json -AsHashtable`; it uses `subtitles`, `automatic_captions` and `language`) and decides which track answers `-Language`. First a manual track: the exact language code, then the first code that starts with `<language>-` (a regional track such as `en-US`); the `live_chat` entry is never a track. Otherwise the automatic track, and only when the language is the video's own: an `<language>-orig` track exists (preferred: beside it the plain code can be the site's translation of a regional original, which is often refused), or the metadata's `language` has the same base code. The site's machine translations into other languages are never picked, and a video whose own language is unknown and that has no `-orig` track gets no automatic track. Returns `$null` when no track qualifies (also for `$null` metadata), otherwise a hashtable: `Key` (the track's code as the metadata spells it, which is what the caption tool is asked for), `Automatic` (`$true` for an automatic track, `$false` for a manual one) and `HasJson3` (`$true` when the track is offered in the json3 format, the one format [ConvertTo-TranscriptText](#convertto-transcripttext) reads). Reads no configuration.
- **Parameters:** -Info (the parsed video metadata), -Language (the wanted language code, for example `en`)
- **Usage:** `Resolve-TranscriptTrack -Info $info -Language "en"`

**See also:** [Get-VideoTranscript](#get-videotranscript), [ConvertTo-TranscriptText](#convertto-transcripttext)

## [Resolve-WorkspaceTemplate](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Resolve-WorkspaceTemplate.ps1)

- **Description:** Expands one `WorkspaceActions` entry into the plain action list `Open-Workspace` runs. A plain entry (`@{ Name = @( <actions> ) }`) only gets its `{Workspace}` token substituted and comes back as the very same list when it does not use it. A templated entry (`@{ Name = @{ Template = "<template>"; Variables = @{...}; Overrides = @{...}; Add = @(...) } }`) stamps out the actions of its `WorkspaceTemplates` entry under its own name, in this order: (1) the template's actions are copied (a template action may carry an optional `Id`, a stable name for overrides and anchors, dropped from the result); (2) `Overrides`, keyed by `Id` first and then by action name, merge over their target - the value is entry-shaped (`Parameters`, `Machine`, `LayoutMachine`, `MachineParameters`, `LayoutMachineParameters`, `Project`, `ProjectParameters`), nested hashtables merge key by key, lists replace, a parameter or key set to `$null` is removed and an override of `$null` drops the action; an action name that matches several template actions is an error (give them an `Id`); (3) `Add` inserts actions just before the template's first `Set-WorkspaceWindowLayout` (the end of the list when there is none), or at a `Before = "<Id or action>"` / `After = "<Id or action>"` anchor; (4) variables are substituted in every value - `"{Name}"` as the whole value receives the variable's value with its type (a list, a hashtable, `$true`), inside a longer string it is replaced by the text of a scalar value. `{Workspace}` is built in (the entry's name), defaults may reference it and other variables, and a cycle is an error. Variable values come from the template's `Variables`, overlaid by the entry's `Variables`, overlaid by `-Variables` (the command line); `-Variables` only sets declared names and ignores the rest (reported back in `AppliedVariables`). Reserved names cannot be variables (`Workspace`, `SelectedProjects`, `ProjectName`, `Dev`, `User`, `MachineType`, `RepoRoot`, `AppData`), any other unknown `{Name}` in a templated entry is an error, and so is a variable used without a value. Errors are returned, never thrown or logged - the caller (`Expand-WorkspaceTemplates`, `Open-Workspace`, `Test-ConfigurationSchema`) decides where they are reported - and an entry with errors resolves to no actions. Returns an object with `Name`, `IsTemplated`, `Template`, `Actions`, `Changed`, `VariableNames`, `AppliedVariables` and `Errors`.
- **Parameters:** -Name (the workspace name, the value of `{Workspace}`), -Definition (the entry's value), -Templates (defaults to `WorkspaceTemplates` of the loaded configuration), -Variables (values that win over the template's and the entry's)
- **Usage:** `Resolve-WorkspaceTemplate -Name MyProject -Definition @{ Template = "Project" }`, `Resolve-WorkspaceTemplate -Name MyRepo -Definition @{ Template = "Project" } -Templates $templates -Variables @{ Repository = "OtherGroup" }`

```powershell
$templates = @{ Project = @{
        Variables = @{ Repository = "{Workspace}Docs" }
        Actions   = @(
            @{ Action = "Open-Browser"; Parameters = @{ Groups = @("{Repository}", "AI") } }
            @{ Action = "Open-VSCode"; Parameters = @{ Folder = "{Workspace}" } }
        )
    } }

(Resolve-WorkspaceTemplate -Name MyProject -Definition @{ Template = "Project" } -Templates $templates).Actions
# Open-Browser -Groups MyProjectDocs, AI, then Open-VSCode -Folder MyProject
```

**See also:** [Expand-WorkspaceTemplates](#expand-workspacetemplates), [Open-Workspace](workflow.md#open-workspace), [Test-ConfigurationSchema](configuration.md#test-configurationschema), [Add a New Workspace](../configuration/guides/workflow/add-new-workspace.md)

## [Restore-ShellPrompt](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Restore-ShellPrompt.ps1)

- **Description:** Draws the prompt again after something printed below it while PSReadLine was already waiting for input. Work that runs at an idle prompt - the deferred startup queue the profile runs from its one `PowerShell.OnIdle` event, or anything else printing from an event action - pushes the prompt up the screen and PSReadLine keeps waiting on a blank line. The function reads the cursor row, writes a carriage return (output written during ReadLine leaves the cursor past column 0) and asks PSReadLine to draw the prompt at that row through `InvokePrompt`. Returns `$true` when it did; `$false`, without throwing, when there is no line editor (a plain host, a test runner), the console has no cursor, or the redraw failed, so a caller runs it unconditionally after printing. The profile dot-sources it before the first prompt, so a redraw never imports the Helper module from idle time. [Invoke-StartupTasks](workflow.md#invoke-startuptasks) `-RedrawPrompt` (the startup tasks of a newly opened terminal), [Import-TerminalIcons](system.md#import-terminalicons) `-RedrawPrompt` and the profile's deferred startup failure report use it.
- **Parameters:** -ReadLine (the line editor type whose static `InvokePrompt` draws; defaults to PSReadLine's `PSConsoleReadLine` when loaded, else `$null`; a parameter so tests can pass a stand-in)
- **Usage:** `$null = Restore-ShellPrompt`

**See also:** [Invoke-StartupTasks](workflow.md#invoke-startuptasks), [Import-TerminalIcons](system.md#import-terminalicons)


## [Run-Project](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Run-Project.ps1)

- **Description:** Opens Windows Terminal tabs for one or more configured runnable projects. Selects from `Configuration.RunnableProjectMappings`, in configuration order (with optional multi-select via `Resolve-Selection`) and runs each project's configured commands in its own tab. Existing terminal tabs for a project are detected and closed first to prevent duplicates, then fresh tabs are opened; behind the optional Docker step, the project's Docker Compose source is resolved via `Resolve-ProjectDockerCompose` (prompting for the database provider when several are configured) and Docker is started when required. Both the project selection and database provider menus default to the first option when Enter is pressed. Entries put inside [groups](../configuration/configuration-reference.md#menu-groups) are shown that way in the menu, and a group stands for everything in it.
- **Implementation Note:** Passes the originating Windows Terminal handle/title into `Close-ProjectTerminals` so Docker cold-start focus changes do not cause duplicate tabs in a different terminal window.
- **Parameters:** -Project, -InSameShell, -Skip, -Include
- **Usage:** `Run-Project`, `Run-Project -Project "MyProject", "OtherProject"`, `Run-Project -Project "MyProject" -InSameShell:$false`, `Run-Project -Skip Docker`
- **Alias:** rp

Reads `Configuration.RunnableProjectMappings` for both the menu and each project's run commands. `Commands` is keyed by the `ProjectTerminals` path key (e.g. `Api`, `Ui`), so each path runs its own command in its own tab titled `<Project>.<PathKey>`, and a path with no command listed just gets its tab. A mapping with `UsesDocker = $true` and no `DatabaseProviders` starts the project's own compose file (`compose.yaml`, `compose.yml`, `docker-compose.yaml` or `docker-compose.yml` at the project's `ProjectTerminals` root) - the shape for an app that owns its whole stack rather than borrowing a shared database container, so its `Commands` follow the containers (`docker compose logs -f web`) instead of starting a server on the host. The Docker resolution lives in [Resolve-ProjectDockerCompose](workflow.md#resolve-projectdockercompose), and `DockerWizard` is called with `-PassThru`: when the daemon never becomes ready the project is skipped instead of opening tabs against a database that is not there. When the starting tab already matches a project tab it is reused instead of opening a duplicate, and focus is returned to the starting tab after all projects have been opened.

A project's tabs are read out of `ProjectTerminals` by [Resolve-ProjectTerminalTab](#resolve-projectterminaltab), the same reader `Open-ProjectTerminals` uses, so `rp` opens the same set of tabs as `op` - including WSL tabs, which go to [Open-WSLTab](application.md#open-wsltab) on the distribution's own Windows Terminal profile instead of a PowerShell tab. A WSL tab does not take the project's commands: they are PowerShell commands and that tab is not PowerShell, so a command configured against a `WSL` key is reported and skipped while the tab itself still opens in the project directory. WSL tabs are spawned after the PowerShell tabs, so they appear last in the window whatever position they hold in `Paths`.

Docker is an optional step, resolved Kill-All-style through [Resolve-RunProjectSteps](#resolve-runprojectsteps): `RunProject.Steps.Docker` in configuration (plain boolean or per-machine-type hashtable with a `Default` fallback) decides persistently, and `-Skip Docker` / `-Include Docker` override per invocation. It defaults to on - inert unless a project mapping declares `DatabaseProviders` or `UsesDocker` - and a setup that runs its databases locally disables it once, after which `Run-Project` never touches Docker, not even the provider prompt.

| Parameter      | Description                                                                            |
| -------------- | ----------------------------------------------------------------------------------------- |
| `-Project`     | One or more project name(s) to run. Omit to show the interactive multi-select menu.    |
| `-InSameShell` | When `$true` (default) reuse the current shell tab; when `$false` open new tabs.       |
| `-Skip`        | Step names to skip for this invocation, overriding config. Valid: `Docker`. Wins over `-Include`. |
| `-Include`     | Step names to run even if config disables them. Valid: `Docker`.                       |

```powershell
# Interactive menu (press Enter to accept the first project)
Run-Project

# Run one or more specific projects
Run-Project -Project "MyProject", "OtherProject"

# Open in fresh tabs instead of reusing the current shell
Run-Project -Project "MyProject" -InSameShell:$false

# One-off run without touching Docker (e.g. the database is already up)
Run-Project -Project "MyProject" -Skip Docker
```

**See also:** [Start-Containers](workflow.md#start-containers), [Resolve-ProjectDockerCompose](workflow.md#resolve-projectdockercompose), [Resolve-RunProjectSteps](#resolve-runprojectsteps), [Configuration Reference](../configuration/configuration-reference.md)

## [Save-PublishPackage](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Save-PublishPackage.ps1)

- **Description:** Helper of [Publish-Project](#publish-project), called once per profile after every part it built passed its checks. Creates the package folder when missing and applies the re-run rules: on an `All` run the folder is emptied with [Clear-PublishPackageFolder](#clear-publishpackagefolder), then every built part is written; on an `Api` or `Ui` run only that part's own output is replaced and the other part's zip or folder stays, with its last write time printed so a stale pair shows. A part that writes straight into the package folder (an empty name) first clears the folder except the other part's output; when the other part's target is `Unknown` (its name uses `{Version}` and its version could not be read) its file cannot be told apart from stale ones, so nothing is removed and a warning says the folder was not emptied. Each part is written by [Write-PublishPartOutput](#write-publishpartoutput). Nothing is deleted outside the package folder.
- **Parameters:** -Layout, -Part, -ApiSource, -UiSource, -ZipLayout
- **Usage:** `Save-PublishPackage -Layout $layout -Part All -ApiSource $staging -UiSource $dist`

## [Select-PublishApiProject](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Select-PublishApiProject.ps1)

- **Description:** Finds the .NET project [Publish-Project](#publish-project) publishes. With `-SearchPath` (the configured `Projects.<Name>.Api` folder) it searches that folder; without it, it finds the solution file (`.sln` or `.slnx`) around the current folder with [Find-Item](#find-item) (up to 5 levels up and down, as `DotnetPublish` always did) and searches the solution folder. The search is [Find-PublishApiProjects](#find-publishapiprojects). One project with publish profiles is taken as-is; several give a menu. Returns the project record (`Name`, `ProjectFile`, `Path`, `Profiles`), or `$null` after logging why nothing was found or selected.
- **Parameters:** -SearchPath
- **Usage:** `Select-PublishApiProject`, `Select-PublishApiProject -SearchPath "C:\Repos\MyProject\src"`

## [Select-PublishProfiles](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Select-PublishProfiles.ps1)

- **Description:** Picks the profiles one [Publish-Project](#publish-project) run builds. Requested names (`-Profile a,b`) are checked against the available ones through [Resolve-Selection](#resolve-selection), which reports and drops unknown names. Without requested names a single available profile is taken as-is and several give a multi-select menu (`1,3` or names). When nothing is available (a UI with neither env files nor `build:*` scripts) the requested names are used as given. Returns the selected names; nothing when none.
- **Parameters:** -Available, -Requested, -MenuTitle
- **Usage:** `Select-PublishProfiles -Available "my-client-prod", "my-client-test" -Requested "my-client-test"`

## [Select-PublishUiBuildCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Select-PublishUiBuildCommand.ps1)

- **Description:** Decides the UI build command template for one profile of a [Publish-Project](#publish-project) run, in this order: (1) the project's own `UiBuild` when its entry sets one and it has a template for the profile ([Resolve-PublishUiBuild](#resolve-publishuibuild)); (2) for a UI with env files, the defaults' `UiBuild` when the profile has an env file and the npm script that command runs for this profile exists in the UI's `package.json` (a UI with env files and `build:<name>` scripts only falls through to rule 3), otherwise a yellow warning and `$null` (an `All` run then packages the API only); (3) for a script-per-environment UI, `npm run build:{Profile}` when that script exists, else the only `build*` script, else a menu of the `build*` scripts. Returns the template with its tokens unexpanded, or `$null` when the UI is not built for the profile.
- **Parameters:** -Settings, -Profile, -UiPath, -EnvProfiles
- **Usage:** `Select-PublishUiBuildCommand -Settings $settings -Profile "my-client-test" -UiPath $uiFolder -EnvProfiles $envProfiles`

## [Select-PublishUiFolder](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Select-PublishUiFolder.ps1)

- **Description:** Finds the UI folder [Publish-Project](#publish-project) builds. Searches `-Root` (`Projects.<Name>.Ui` in config mode, else the git root of the picked API project, or of the current folder for a `Ui` run) with [Find-NpmBuildCandidates](#find-npmbuildcandidates) for a `package.json` holding the script the project's own `UiBuild` runs ([Get-NpmScriptPattern](#get-npmscriptpattern); when its templates name one script), otherwise any `build*` script, skipping `node_modules` and the `UiExclude` folders. One candidate is taken; several give a menu with paths relative to `-Root`. Returns the folder, or `$null` when there is none or nothing was selected - the caller decides whether that is an error (a `Ui` run) or a warning (an `All` run packages the API only).
- **Parameters:** -Root, -Settings
- **Usage:** `Select-PublishUiFolder -Root (Find-GitRoot) -Settings $settings`

## [Select-WindowsTerminalTab](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Select-WindowsTerminalTab.ps1)

- **Description:** Makes one Windows Terminal tab the active tab through UI Automation - no focus change, no keystrokes. Finds the `TabItem` by position (`-TabIndex`, used when the tab there carries `-TabTitle` or no title was given, which tells apart tabs with the same title) or by exact title, and selects it through its `SelectionItemPattern`. Selecting a tab does not bring the window to the foreground, so it never pulls the view onto another virtual desktop. Replaces the Ctrl+Tab cycle that read the window title after each keystroke - the title lags the switch, so the cycle could stop a tab late. Returns `$false` when the tab cannot be found or selected, so callers can fall back to their legacy path.
- **Parameters:** -WindowHandle, -TabTitle, -TabIndex
- **Usage:** `Select-WindowsTerminalTab -WindowHandle $wtWindow.Handle -TabTitle "MyProject.Api"`, `Select-WindowsTerminalTab -WindowHandle $wtWindow.Handle -TabIndex 0`

Used by [Focus-TerminalTab](workflow.md#focus-terminaltab) to land on a tab by title and by [Open-ProjectTerminals](workflow.md#open-projectterminals) to apply `-FocusTab` once every created tab is in the strip. A zero handle, an unreadable UIA tree (the window's virtual desktop is not on screen), a missing tab, or a tab without `SelectionItemPattern` all return `$false` instead of throwing.

| Parameter       | Description                                                                            |
| --------------- | -------------------------------------------------------------------------------------- |
| `-WindowHandle` | `IntPtr` handle of the Windows Terminal top-level window that owns the tab. Mandatory. |
| `-TabTitle`     | Exact title of the tab to select (as reported by `Get-WindowsTerminalTabTitles`).      |
| `-TabIndex`     | 0-based position of the tab in the tab strip. `-1` (default) selects by title only.    |

```powershell
# Land on a project tab, falling back to the legacy path on failure
if (-not (Select-WindowsTerminalTab -WindowHandle $wtWindow.Handle -TabTitle "MyProject.Api")) {
    Write-Verbose "fall back to Ctrl+Tab cycling"
}
```

**See also:** [Get-WindowsTerminalTabTitles](#get-windowsterminaltabtitles), [Close-WindowsTerminalTab](#close-windowsterminaltab), [Focus-TerminalTab](workflow.md#focus-terminaltab)

## [Show-FunctionDetails](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Show-FunctionDetails.ps1)

- **Description:** Renders formatted, color-coded details for a single function: its name, description, and every parameter. Colors are pulled from `ShowFunctionDetailsColors` in `Configuration.psd1`, with a distinct palette color cycled per parameter.
- **Parameters:** -FunctionName, -FunctionInfo
- **Usage:** `Show-FunctionDetails -FunctionName "MyFunction" -FunctionInfo $info`

A presentation helper that is normally driven by `List-Functions` rather than called directly. Given a function name and a metadata hashtable, it writes the name, the `Description` entry (if present), and then each remaining key as a `key => value` line, indenting and coloring each parameter using successive colors from the `ShowFunctionDetailsColors.Parameters` palette. Multi-line values are re-indented to align under their key.

| Parameter       | Description                                                                                                           |
| --------------- | --------------------------------------------------------------------------------------------------------------------- |
| `-FunctionName` | Name of the function being detailed (required).                                                                       |
| `-FunctionInfo` | Hashtable (`IDictionary`) of function metadata, including a `Description` key and one entry per parameter (required). |

```powershell
# Build a metadata hashtable and render it
$info = @{ Description = "Opens browser"; Url = "https://example.com" }
Show-FunctionDetails -FunctionName "Open-Browser" -FunctionInfo $info
```

**See also:** [List-Functions](#list-functions)

## [Show-Image](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Show-Image.ps1)

- **Description:** Displays an image file in a Windows Forms dialog. Loads the image from the given path into a PictureBox form whose window size matches the image dimensions. Useful for viewing wallpapers or screenshots.
- **Parameters:** -ImagePath
- **Usage:** `Show-Image -ImagePath "C:\Wallpapers\Mountain.jpg"`, `Show-Image .\Image.png`

## [Split-ConsoleText](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Split-ConsoleText.ps1)

- **Description:** Splits text into the rows it takes up on a console of a given width, wrapping at the last cell as a terminal does. Double-width characters count as two cells, a tab runs to the next multiple of eight, a line break starts a new row and color sequences are dropped. The number of rows is the height of the text on screen. Reads no configuration.
- **Parameters:** -Text, -Width
- **Usage:** `@(Split-ConsoleText -Text $prompt -Width ([Console]::WindowWidth)).Count`

**See also:** [Format-MenuView](#format-menuview), [Read-MenuSelection](#read-menuselection)

## [Split-MenuSection](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Split-MenuSection.ps1)

- **Description:** Takes the groups out of one [ordered section](../configuration/configuration-reference.md#ordered-sections), to any depth. Returns `Entries` (the entries without their groups, in the order they are written, as the same objects), `Tree` (the names alone, still grouped, for [Resolve-Selection](#resolve-selection)'s `-OptionGroups`), `Groups` (the names of the groups) and `Mixed` (the names of entries that look like a group with a mistake in it). Nothing marks a group, its shape does: its value is a list with at least one item, and every item is itself an entry - a single-key hashtable whose value is a list or a hashtable. `@{ Action = ... }` is an action row and never an entry, so an action list is not taken for a group. A list that holds entries next to anything else stays the entry it is written as and is named under `Mixed`. Accepts `$null`; a plain hashtable comes back as its own only entry. Reads no configuration and changes nothing. [Expand-MenuGroups](#expand-menugroups) runs it over the configuration at load.
- **Parameters:** -Section
- **Usage:** `(Split-MenuSection $Configuration.WorkspaceActions).Entries`

```powershell
$section = @(
    @{ Work = @(
            @{ MyProject = @{ Template = "Project" } }
            @{ MyOrg = @( @{ Action = "Open-Outlook" } ) }
        )
    }
    @{ Default = @( @{ Action = "Open-Obsidian" } ) }
)

# Work
(Split-MenuSection $section).Groups

# MyProject, MyOrg, Default
Get-OrderedNames (Split-MenuSection $section).Entries
```

**See also:** [Expand-MenuGroups](#expand-menugroups), [Get-OrderedNames](#get-orderednames)

## [Step-MenuState](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Step-MenuState.ps1)

- **Description:** Applies one key press to the state of a menu and returns the new state, without any console access. Holds the rules of a menu driven by keys, listed under [Resolve-Selection](#resolve-selection). At most one of typed text and highlight is ever set, so what Enter returns is what is shown. Reads no configuration.
- **Parameters:** -State, -Key, -PageSize
- **Usage:** `$state = Step-MenuState -State $state -Key ([Console]::ReadKey($true)) -PageSize 10`

The state holds `Count`, `Multiple`, `Default` and `Highlight` (0-based, `-1` for none), `Ticked`, `Text` and `Done`; for a menu with groups also `Depth` (the indent of every option), `Open` and `StartOpen` (positions of the groups open now and at the start) and `EnterOpensGroup` (Enter on a group opens or closes it, unless something is ticked or typed).

**See also:** [Read-MenuSelection](#read-menuselection), [Format-MenuView](#format-menuview)

## [Test-AdminPrivileges](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-AdminPrivileges.ps1)

- **Description:** Verifies or requests Administrator privileges. With `-CheckOnly` it simply returns a boolean indicating whether the current session is elevated. Without `-CheckOnly`, when not running as admin it warns the user, prompts to open an Administrator PowerShell, and reruns the triggering command (from the current directory) in that elevated shell. With `-AutoElevate`, or `AutoElevate = $true` in `Configuration.local.psd1`, the prompt is skipped and the relaunch happens straight away; the Windows UAC consent dialog still appears. Inside a startup task nobody is there to answer, so it never asks: while [Invoke-StartupTask](workflow.md#invoke-startuptask) runs a task's command, a non-elevated call stops with an error that says the task needs Administrator privileges and names the task's `Elevation` option (`Relaunch`, `Prompt` or `Silent`) - unless the task has `Elevation = "Relaunch"`, in which case it relaunches without the confirmation question, and what it reruns in the Administrator shell is the task itself, not the line that called it.
- **Parameters:** -CheckOnly, -AutoElevate
- **Usage:** `Test-AdminPrivileges`, `Test-AdminPrivileges -AutoElevate`, `if (Test-AdminPrivileges -CheckOnly) { ... }`

When invoked without `-CheckOnly` and the session is not elevated, it captures the current directory and the originally typed command - the outermost call-stack frame, falling back to the immediate caller when the host records no line (inner frames would replay engine source lines like `& $stepName` that do not exist in a fresh shell) - then offers (via `Resolve-Selection`) to relaunch in an Administrator shell (via `Open-Terminal -Administrator`) that re-runs the original command in place, logs the relaunch, and throws a `PipelineStoppedException` to halt the non-elevated pipeline. Declining the prompt still throws, without relaunching. When `AutoElevate` is in effect the offer is skipped and the relaunch is unconditional. An explicitly passed `-AutoElevate` or `-AutoElevate:$false` wins over the `AutoElevate` configuration key; the key is read only in a non-elevated session. Use `-CheckOnly` as a lightweight, non-interactive guard that returns `$true`/`$false` without prompting, elevating, or reading configuration.

**Inside a startup task.** While `Invoke-StartupTask` runs a task's command it sets `$global:WinuXStartupTask` (`Name`, `Elevation`, `RelaunchCommand`), and a non-elevated call without `-CheckOnly` checks it before it would ask anything. Unless `Elevation` is `Relaunch`, it logs `Startup task [<Name>] needs Administrator privileges - set Elevation = "Relaunch", "Prompt" or "Silent" on the task` and throws the `PipelineStoppedException` at once: no question, no relaunch, and neither `-AutoElevate` nor the `AutoElevate` key changes that. With `Relaunch` it behaves as if `-AutoElevate` were given, and the command it hands to the Administrator shell is the task's own `RelaunchCommand` - a self-contained, forced `Invoke-StartupTask` call - because the line the call stack recorded names variables that exist only in the shell the task was started from. The pipeline is stopped either way, so the task ends as `Failed` or `HandedOff` and, for a task that runs inline, whatever called it stops with it. Outside a startup task nothing changes. See the `Elevation` option under [Invoke-StartupTasks](workflow.md#invoke-startuptasks).

| Parameter      | Description                                                                                                                                                  |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `-CheckOnly`   | Switch. Return a boolean for whether the session is elevated, without prompting or attempting elevation.                                                     |
| `-AutoElevate` | Switch. Relaunch elevated without the confirmation question. When not passed, the `AutoElevate` configuration key decides (`$false` by default). UAC still appears. |

```powershell
# Guard a function body: stop and offer to re-run elevated if not admin
Test-AdminPrivileges
# Admin-only operations follow...

# Same guard, but relaunch elevated without asking
Test-AdminPrivileges -AutoElevate

# Non-interactive check returning a boolean
if (Test-AdminPrivileges -CheckOnly) { Write-Host "Running as admin" }
```

**See also:** [Invoke-StartupTask](workflow.md#invoke-startuptask), [Test-AdminPrivileges configuration guide](../configuration/guides/helper/Test-AdminPrivileges.md), [Auto Elevate reference](../configuration/configuration-reference.md#auto-elevate)

## [Test-AppNotInstalled](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-AppNotInstalled.ps1)

- **Description:** Checks if a Windows Store (AppX) package is not installed. Queries installed AppX packages with `Get-AppxPackage -Name` and returns `$true` if the specified app is not found, or `$false` if it is installed. The name must be the full package name (`Microsoft.WindowsTerminal`) or a wildcard pattern (`*WindowsTerminal*`) - a bare partial name matches nothing and reads as not installed.
- **Parameters:** -appName
- **Usage:** `Test-AppNotInstalled -appName "Microsoft.WindowsTerminal"`, `Test-AppNotInstalled -appName "*WindowsTerminal*"`

## [Test-ConfigValue](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-ConfigValue.ps1)

- **Description:** The single "is this configured?" check for the empty-by-default configuration. Returns `$false` for every shape an intentionally empty base value takes: `$null`, an empty or whitespace-only string, an empty array/collection, and an empty hashtable/dictionary. Exists because bare truthiness gets this wrong in PowerShell - an empty hashtable is truthy (`-not @{}` is `$false`), so a guard like `if (-not $Configuration.WakeOnLanConfig)` silently passes an empty section through. Every unconfigured-section guard should use this instead of ad hoc `-not` / `.Count` checks.
- **Parameters:** -Value (accepts `$null`)
- **Usage:** `Test-ConfigValue $global:Configuration.Themes`, `if (-not (Test-ConfigValue $Configuration.WakeOnLanConfig)) { Write-LogWarning "..."; return }`

```powershell
Test-ConfigValue ""        # $false
Test-ConfigValue @{}       # $false
Test-ConfigValue @()       # $false
Test-ConfigValue @("x")    # $true
```

## [Test-HasEfCoreDesign](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-HasEfCoreDesign.ps1)

- **Description:** Reads a project file and checks whether it references the `Microsoft.EntityFrameworkCore.Design` package. Used to determine if a project supports EF Core migrations, e.g. by the EF Core migration wizard when picking a startup project.
- **Parameters:** -projectPath
- **Usage:** `Test-HasEfCoreDesign -projectPath "MyProject.csproj"`, `if (Test-HasEfCoreDesign -projectPath "MyProject.csproj") { ... }`

## [Test-InteractiveSession](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-InteractiveSession.ps1)

- **Description:** Tells whether a question can be put to the person at the keyboard. Returns `$true` when standard input is not redirected and the host is not the `Default Host` a script runs under without a console (a scheduled task, a background job, a pipeline that feeds the input). A function that would ask a Yes/No question calls it first and takes its non-interactive path on `$false` instead of waiting for an answer nobody can give. Reads no configuration.
- **Usage:** `if (-not (Test-InteractiveSession)) { return }`

Used by [Confirm-ExternalTool](application.md#confirm-externaltool), which installs nothing when nobody can answer.

**See also:** [Resolve-Selection](#resolve-selection)

## [Test-ManifestCompleteness](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-ManifestCompleteness.ps1)

- **Description:** Startup integrity check that warns about function files not exported by their module manifest. For every module under the WinuX Modules root that ships a matching `<Name>.psd1` manifest and a `Functions/` directory, it compares the `.ps1` files on disk against the manifest's `FunctionsToExport` and warns about any function present on disk but missing from its module manifest (i.e. a function that "isn't in its corresponding module" manifest). The fork-owned Custom area (`Modules/Custom`) is checked the same way - its mirror-payload functions must appear in `Custom.psd1`, and a whole fork module is checked against its own manifest. It is the runtime counterpart of the "Manifest Completeness" Pester test, resolving the Modules root from `MachineSpecificPaths.Projects.Self.Modules` (a missing root logs an error and returns). Prints a single `Write-LogSuccess` line naming the number of checked manifests when every function is exported, or a single warning listing each unexported function as `<Module>\<Function>` (`Custom\<Module>\<Function>` for the Custom area) otherwise.
- **Parameters:** (none)
- **Usage:** `Test-ManifestCompleteness`

## [Test-MenuKeyInput](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-MenuKeyInput.ps1)

- **Description:** Tells whether a menu can be driven with single key presses in this session. Returns `$true` when input and output are not redirected, the process was not started with `-NonInteractive`, the host understands virtual terminal sequences and the window is at least 20 columns by 8 rows. [Resolve-Selection](#resolve-selection) prompts for a typed answer on `$false`. Reads no configuration.
- **Usage:** `if (Test-MenuKeyInput) { "Up and Down work here" }`

**See also:** [Test-InteractiveSession](#test-interactivesession)

## [Test-NpmDependenciesCurrent](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-NpmDependenciesCurrent.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project). npm writes `node_modules\.package-lock.json` at the end of every install, so returns `$true` when that file exists and is no older than `package.json`, `package-lock.json` and `npm-shrinkwrap.json` (those that exist), and `$false` otherwise.
- **Parameters:** -UiPath
- **Usage:** `Test-NpmDependenciesCurrent -UiPath "C:\Repos\MyProject-UI"`

## [Test-PublishOutput](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-PublishOutput.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project): checks a built part for its marker file. It passes when `-Path` exists and `-Marker` (`web.config` for the API, `index.html` for the UI; empty skips the check) exists at the top of it. Returns a record with `Passed`, `MarkerFound` and `Reason` (a one-line explanation when it failed, also when the folder does not exist).
- **Parameters:** -Path, -Marker
- **Usage:** `Test-PublishOutput -Path $staging -Marker "web.config"`

## [Test-PublishUiRequire](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-PublishUiRequire.ps1)

- **Description:** Pure helper of [Publish-Project](#publish-project): returns the files a UI build needs that are missing from the UI folder. Expands every `UiRequire` template with [Expand-PublishName](#expand-publishname) (`{Profile}`, `{Environment}`, `{Project}`, `{Date}` from `-Values`; the real profile name, never `NameTransform`) and returns the expanded paths that do not exist as files. A relative path is taken from `-UiPath`, a rooted one is checked as-is; empty templates are skipped. [Publish-Project](#publish-project) runs it for every selected profile before anything builds (step `UiRequire`), so a UI whose build bakes values from an untracked file (for example `env\.env.{Profile}.local`) is never packaged without them. Returns a string array, empty when nothing is missing. An unknown token throws.
- **Parameters:** -UiPath, -Patterns, -Values
- **Usage:** `Test-PublishUiRequire -UiPath "C:\Repos\MyProject\ui" -Patterns "env\.env.{Profile}.local" -Values @{ Profile = "my-client-test" }`

## [Test-RegistryValue](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-RegistryValue.ps1)

- **Description:** Verifies that a registry value matches expected content. Reads the registry entry at the specified path and compares it against the expected value, returning `$true` on a match and `$false` if the value is not found or does not match.
- **Parameters:** -Path, -Name, -ExpectedValue
- **Usage:** `Test-RegistryValue -Path 'HKCU:\Control Panel\Desktop' -Name 'Wallpaper' -ExpectedValue 'C:\my.jpg'`

All three parameters are mandatory. The function wraps `Get-ItemProperty` in a try/catch, so a missing key or value never throws; it simply returns `$false`, making the function safe to call directly inside an `if` condition.

| Parameter        | Description                                           |
| ---------------- | ----------------------------------------------------- |
| `-Path`          | Registry path (e.g., `HKCU:\Software\...`).           |
| `-Name`          | Registry value name.                                  |
| `-ExpectedValue` | Expected value to compare the registry entry against. |

```powershell
# Confirm a registry value matches before acting on it
if (Test-RegistryValue -Path 'HKCU:\Control Panel\Desktop' -Name 'Wallpaper' -ExpectedValue 'C:\my.jpg') {
    Write-Host "Wallpaper set"
}
```

## [Test-RpcUnavailableError](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-RpcUnavailableError.ps1)

- **Description:** Classifies an ErrorRecord, exception, or message string as an RPC availability failure - the error family VirtualDesktop COM calls surface when the shell endpoint is gone or the session's cached COM proxies have disconnected from a restarted `explorer.exe`: `0x800706BA` "The RPC server is unavailable", `0x800706BE` "The remote procedure call failed", `0x80010108` "The object invoked has disconnected from its clients", and `0x800401FD` "Object is not connected to server". Walks the full `InnerException` chain (a stale COM proxy often surfaces wrapped in a `TypeInitializationException` or method-invocation wrapper whose top-level message says nothing about RPC) and compares each exception's HRESULT numerically, so localized Windows error text still classifies correctly.
- **Parameters:** -InputObject
- **Usage:** `Test-RpcUnavailableError $_`, `if (Test-RpcUnavailableError $errorRecord) { [void](Reset-VirtualDesktopState) }`

Returns `$true` when the error is an RPC availability failure, otherwise `$false` (including for `$null`). Used by [Invoke-VirtualDesktopOperation](window.md#invoke-virtualdesktopoperation) (the RPC retry wrapper `Ensure-VirtualDesktops` and other VirtualDesktop callers run through) and by `Remove-VirtualDesktops` to decide whether a failed attempt warrants reconnecting the VirtualDesktop session before the next retry, by [Move-WindowToVirtualDesktop](window.md#move-windowtovirtualdesktop) to let RPC failures propagate to its retry wrapper, and by `Test-RpcServerHealth` to separate real RPC outages from benign probe failures.

```powershell
# Only run RPC recovery for RPC failures - let other errors surface normally
try { New-Desktop } catch { if (Test-RpcUnavailableError $_) { [void](Reset-VirtualDesktopState) } }
```

**See also:** [Reset-VirtualDesktopState](window.md#reset-virtualdesktopstate), [Test-RpcServerHealth](system.md#test-rpcserverhealth)

## [Test-StartupStage](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-StartupStage.ps1)

- **Description:** The first half of the guard pair the profile wraps every startup stage in - `if (Test-StartupStage -Name "X") { ...; Complete-StartupStage }` - so each stage can be timed on its own and left out for one shell start without editing the profile. Returns `$false` and starts nothing when the stage's name, or `All`, is listed in the `WINUX_STARTUP_SKIP` environment variable (comma or semicolon separated, case-insensitive); otherwise starts a Stopwatch for the stage and returns `$true`. A guard pair rather than a scriptblock wrapper on purpose: `Import-Module`, the prompt function oh-my-posh defines and `New-Alias` bind into the scope that executes them, and a wrapper function would swallow them. `-Required` marks a stage that runs whatever the list says (the profile's `Core`), still timed. With the variable unset it costs one Stopwatch per stage. [Measure-ShellStartup](system.md#measure-shellstartup) drives it.
- **Parameters:** -Name (position 0), -Required, -Skip (the skip list; defaults to `$env:WINUX_STARTUP_SKIP`)
- **Usage:** `if (Test-StartupStage -Name "OhMyPosh") { . Initialize-OhMyPosh; Complete-StartupStage }`

**See also:** [Complete-StartupStage](#complete-startupstage), [Measure-ShellStartup](system.md#measure-shellstartup)


## [Test-TcpPortReachable](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-TcpPortReachable.ps1)

- **Description:** Reports whether a TCP port accepts a connection within a timeout. A deliberately plain socket connect, never an HTTP(S) request: no TLS negotiation happens, so a service behind a self-signed certificate (every `https://localhost` dev API) cannot fail the probe for certificate reasons. Every failure mode - refused connection, unreachable host, unresolvable name, timeout - returns `$false` instead of throwing, so callers can treat it as a plain yes/no. Used by `Resolve-SwaggerBrowserGroup` to decide whether a project's API is running before it judges whether the Swagger tab is already open.
- **Parameters:** -TargetHost, -Port, -TimeoutMs
- **Usage:** `Test-TcpPortReachable -TargetHost "localhost" -Port 5000`, `Test-TcpPortReachable localhost 44300 -TimeoutMs 250`

A host name is resolved first and **every address it maps to is probed concurrently**, the first successful connection winning. Handing the name straight to `TcpClient.ConnectAsync` does not work: `localhost` resolves to `::1` before `127.0.0.1`, the default `TcpClient` constructor creates an IPv6 socket, and a service listening only on IPv4 - the shape of most dev servers - is then reported unreachable. Racing the addresses also keeps the whole probe inside a single `-TimeoutMs` budget; trying them in sequence would spend that budget per address, because an unreachable port does not necessarily refuse quickly (a dropped SYN can take seconds to give up). `-TargetHost` accepts a host name or an IP literal; pass a URI's `DnsSafeHost` rather than its `Host` so an IPv6 literal arrives without its brackets.

| Parameter     | Default | Description                                                                                       |
| ------------- | ------- | ------------------------------------------------------------------------------------------------- |
| `-TargetHost` | -       | Host name or IP address to connect to. Mandatory (position 0).                                    |
| `-Port`       | -       | TCP port to connect to. Mandatory (position 1).                                                   |
| `-TimeoutMs`  | `500`   | Maximum wait in milliseconds, shared across every address the host resolves to.                   |

```powershell
# Is the local API up?
if (Test-TcpPortReachable -TargetHost "localhost" -Port 5000) { "API is listening" }

# Probe an https endpoint without TLS ever entering the picture
$uri = [System.Uri]"https://localhost:44300/swagger/index.html"
Test-TcpPortReachable -TargetHost $uri.DnsSafeHost -Port $uri.Port -TimeoutMs 250
```

**See also:** [Resolve-SwaggerBrowserGroup](workflow.md#resolve-swaggerbrowsergroup), [Open-ProjectSwagger](workflow.md#open-projectswagger)

## [Test-WindowTitleCandidates](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-WindowTitleCandidates.ps1)

- **Description:** Tests a window title against a list of candidate strings, returning `$true` when any candidate is a whole ` - ` separated title segment (case-insensitive, matched literally), so `MyApp` matches `Program.cs - MyApp - Visual Studio Code` but not `myapp-ui - Visual Studio Code`. Used for robust window detection in automation tasks: `Close-Project` uses it to find the windows to close, and `Test-ProjectAlreadyOpen` to find a project that is already open.
- **Parameters:** -WindowTitle, -Candidates, -ProcessName
- **Usage:** `Test-WindowTitleCandidates -WindowTitle "Program.cs - MyProject - Visual Studio Code" -Candidates @("MyProject", "MyRepo")`, `Test-WindowTitleCandidates -WindowTitle "MySolution (Debugging) - Microsoft Visual Studio" -Candidates @("MySolution") -ProcessName "devenv"`

Iterates the `-Candidates` array, skipping null/whitespace entries, and matches each against `-WindowTitle` with a case-insensitive (`(?i)`) regex built from `[regex]::Escape()`, so candidate values are treated literally. A candidate must be bounded by the start of the title or ` - ` on the left and by ` - ` or the end of the title on the right. A substring is not enough, and a candidate that only appears inside the application name (`Studio`) never matches. Returns `$true` as soon as any candidate matches, otherwise `$false`.

The rule follows the title formats of the applications its callers check:

- **VS Code** (`Code`): the default title is `[● ][ActiveEditor - ]FolderName[ - ProfileName] - Visual Studio Code`, so a folder (or `<name> (Workspace)`) candidate matches with and without an active editor, behind the dirty marker `●`, and before a profile segment. A folder `MyApp` does not match a `MyApp (Workspace)` window. A custom `window.title` that drops `${rootName}`, or a `window.titleSeparator` other than ` - `, defeats the match.
- **Visual Studio** (`devenv`): the title is `SolutionName - Microsoft Visual Studio`, and while a debug session runs the solution segment carries a state such as `MySolution (Debugging)`. With `-ProcessName devenv` only, one trailing parenthesized state is accepted after a candidate.

| Parameter      | Description                                                                                       |
| -------------- | ------------------------------------------------------------------------------------------------- |
| `-WindowTitle` | The actual window title string to test.                                                           |
| `-Candidates`  | Candidate strings; each must equal a whole title segment (regex-escaped, so matched literally).   |
| `-ProcessName` | The window's process. `devenv` accepts a debugger state after a candidate; other values do not.   |

```powershell
# Detect an editor window for a given project
if (Test-WindowTitleCandidates -WindowTitle "Program.cs - MyProject - Visual Studio Code" -Candidates @("MyProject", "MyRepo")) {
    Write-Host "Found window"
}
```

**See also:** [Close-Project](workflow.md#close-project), [Test-ProjectAlreadyOpen](application.md#test-projectalreadyopen)

## [Test-WSLDistributionInstalled](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-WSLDistributionInstalled.ps1)

- **Description:** Tests whether the configured WSL distribution (the `DefaultWSLDistribution` key in `Configuration.psd1`) is installed on the system. Returns `$true` if the distribution is present, `$false` otherwise.
- **Usage:** `Test-WSLDistributionInstalled`

Reads `DefaultWSLDistribution` from `Configuration.psd1` and scans the output of `wsl -l`, matching the distribution name with or without the `(Default)` marker. When the key is unset - the base configuration ships it empty - it returns `$false` quietly (a debug-level note only, since callers such as `SymbolicLinkMaker` probe it on every run); an error while querying WSL is logged with `Write-LogError` and also returns `$false`.

```powershell
# Returns $true if the configured WSL distribution is installed, $false otherwise
Test-WSLDistributionInstalled
```

## [Test-WSLEnabled](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Test-WSLEnabled.ps1)

- **Description:** Checks whether Windows Subsystem for Linux is installed and available. Runs `wsl --status` and returns `$false` if WSL is not installed, otherwise `$true`.
- **Usage:** `Test-WSLEnabled`, `if (Test-WSLEnabled) { Write-Host "WSL is ready" }`

## [Update-SessionPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Update-SessionPath.ps1)

- **Description:** Adds the PATH entries the registry holds and the running session lacks. A program installed while a shell is open is not found by that shell: the installer writes its folder to the Machine or User PATH in the registry, and the session keeps the PATH it started with. This reads both registry values and appends every entry the session does not have yet, Machine entries first, so the program is found without opening a new terminal. Nothing is removed or reordered: an entry the session added for itself (an activated environment, a folder the profile prepended) stays where it is. Entries compare case-insensitively and without a trailing backslash; empty entries are dropped. With `-RegistryOrder` the session gets the PATH a new terminal would have, the Machine entries and then the User entries, followed by the entries only this session has: an appended folder comes last, so an older copy of a program in a folder the session already had would still be the one that runs. The registry is never written. Returns the entries that were added as a `[string[]]`, empty when the session already had every one. Reads no configuration.
- **Parameters:** -RegistryOrder
- **Usage:** `Update-SessionPath`, `Update-SessionPath -RegistryOrder`

Used by [Confirm-ExternalTool](application.md#confirm-externaltool) after an install, and with `-RegistryOrder` by [Bootstrap](bootstrap.md#bootstrap) after its package and personal steps.

**See also:** [Confirm-ExternalTool](application.md#confirm-externaltool)

## [Wait-Until](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Wait-Until.ps1)

- **Description:** Polls a condition until it holds or a time budget runs out - the one poll loop in the repository. Every "wait for the window to reach its rect", "wait for the desktop to show", "wait for the browser windows to go" used to own a stopwatch, a sleep and a give-up branch of its own, each with its own off-by-one on the last check; this is that loop once. It checks, and if the condition does not hold and the budget is not spent, sleeps the poll interval and checks again. The budget is tested after a failed check and before the sleep, so the check after the last sleep always runs and a change that lands during it is still seen. Time comes from a wait clock (`New-WaitClock`), so a test hands in a fake whose `Sleep` advances virtual time and asserts the exact poll count without waiting. Returns `$true` when the condition held and `$false` when the budget ran out.
- **Parameters:** -Condition, -TimeoutMs, -PollIntervalMs (default: 10), -SleepFirst, -Clock
- **Usage:** `Wait-Until -Condition { (Get-CurrentVirtualDesktopIndex) -eq $Index } -TimeoutMs 750 -PollIntervalMs 10`, `Wait-Until -TimeoutMs 300 -PollIntervalMs 15 -Condition { $seen.Rect = Get-WindowRect $handle; Test-RectMatches $seen.Rect $expected }`

The condition scriptblock can read the caller's locals, but a plain assignment inside it lands in the scriptblock's own scope and is lost. A caller that needs "what was the state when we gave up" (the last rect seen, the windows still standing) creates a hashtable or list before the wait and has the condition mutate it in place.

| Parameter         | Type        | Default | Description                                                                                          |
| ----------------- | ----------- | ------- | ---------------------------------------------------------------------------------------------------- |
| `-Condition`      | scriptblock | -       | Mandatory. Returns a truthy value when the wait is over.                                             |
| `-TimeoutMs`      | int         | -       | Mandatory. The budget (0-3600000). `0` means a single check and no sleeping.                         |
| `-PollIntervalMs` | int         | `10`    | Sleep between checks (0-60000). `0` spins without sleeping - only sensible with a fake clock.         |
| `-SleepFirst`     | switch      | -       | Sleep one interval before the first check, for waits whose first check is known to be premature (a `WM_CLOSE` was just posted). |
| `-Clock`          | object      | -       | The wait clock to read and sleep through. Defaults to a real `New-WaitClock`.                        |

```powershell
# Record the last state seen through a hashtable the condition mutates
$seen = @{ Rect = $null }
$verified = Wait-Until -TimeoutMs 300 -PollIntervalMs 15 -Condition {
    $seen.Rect = Get-WindowRect $handle
    Test-RectMatches $seen.Rect $expected
}
# $seen.Rect holds the last rect read, verified or not
```

**See also:** [New-WaitClock](#new-waitclock)

## [Write-ManualInstructionsToDesktop](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Write-ManualInstructionsToDesktop.ps1)

- **Description:** Writes formatted manual setup instructions to a text file on the user's Desktop, with a title, an underline separator, the body content, and a generated timestamp. A generic helper for saving complex steps when automation isn't feasible or when automatic configuration fails.
- **Parameters:** -FileName, -Title, -Content
- **Usage:** `Write-ManualInstructionsToDesktop -FileName "setup-instructions.txt" -Title "MyProject Setup" -Content "1. Do this...`n2. Then that..."`

The file is created at the current user's Desktop (resolved via `[Environment]::GetFolderPath("Desktop")`, falling back to the `DoNotVerify` overload and then to `$env:USERPROFILE\Desktop` on profiles where the Desktop known folder fails verification) and written as UTF-8, overwriting any existing file of the same name. The layout is the title, a separator line of `=` characters matching the title length, a blank line, the supplied content, and a trailing `Generated: <yyyy-MM-dd HH:mm:ss>` timestamp. All three parameters are mandatory.

| Parameter   | Description                                                    |
| ----------- | -------------------------------------------------------------- |
| `-FileName` | Filename for the Desktop file (e.g. `setup-instructions.txt`). |
| `-Title`    | Document title, shown at the top above an `=` separator line.  |
| `-Content`  | Main body content with the instructions.                       |

```powershell
# Save manual setup steps to the Desktop
Write-ManualInstructionsToDesktop -FileName "Manual-Setup.txt" -Title "Manual Setup" -Content "1. Download the installer...`n2. Install and configure..."
```

## Configuration

### Loading Spinners

Spinner styles are configured in `Configuration.psd1`:

```powershell
LoadingSpinners = @{
    "Dots" = @{
        Symbols = @("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")
        Delay   = 50
    }
    "Moon" = @{
        Symbols = @("🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘")
        Delay   = 50
    }
    # ... more spinners
}

DefaultSpinner = "Dots"
```

### Function Colors

Output colors are configurable:

```powershell
ListFunctionsColors = @{
    Border             = "DarkCyan"
    DiscrepancyError   = "Red"
    DiscrepancySuccess = "Green"
}

ShowFunctionDetailsColors = @{
    FunctionName = "DarkCyan"
    Description  = "Gray"
    Parameters   = @("Cyan", "DarkCyan", "Blue", "DarkBlue")
}
```

## Common Patterns

### Path Resolution

```powershell
# Get project path
$projectRoot = $global:MachineSpecificPaths.Projects.MyProject.Root

# Navigate to project
Set-Location $projectRoot
```

### Admin Check Pattern

```powershell
function My-AdminFunction {
    Test-AdminPrivileges  # Throws if not admin

    # Admin-only operations...
}
```

### Long Operation Pattern

```powershell
Loading-Spinner -Function {
    # Long operation
    Install-Package ...
} -Label "Installing..."
```

## [Write-PublishPartOutput](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Helper/Functions/Write-PublishPartOutput.ps1)

- **Description:** Helper of [Publish-Project](#publish-project), called only after every check of the part passed: writes one built part into its place in the package folder and returns the written path. The target comes from [Resolve-PublishPackageLayout](#resolve-publishpackagelayout): `Zip` goes through [New-PublishArchive](#new-publisharchive) (temporary name, then moved into place, `-ZipLayout` `Flat` or `Wrapped`); `Folder` copies the files into a temporary folder next to the target, then replaces the old folder with it; `Root` copies the files straight into the package folder (the caller has already cleared the previous files of this part).
- **Parameters:** -SourcePath, -Target, -ZipLayout
- **Usage:** `Write-PublishPartOutput -SourcePath $staging -Target $layout.Api -ZipLayout Flat`
