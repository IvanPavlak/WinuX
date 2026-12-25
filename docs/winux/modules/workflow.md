# Workflow Module

The Workflow module **orchestrates complex operations** like opening workspaces and projects with all their associated tools, and runs the **startup tasks**: commands a machine runs on its own at sign-in, at unlock, after waking from sleep, or when a terminal opens.

## [Close-BrowserTabsByPattern](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Close-BrowserTabsByPattern.ps1)

- **Description:** Helper that closes all browser tabs whose titles match one or more regex patterns. Cycles through every tab in each matching browser window using keyboard navigation (Ctrl+Tab to move, Ctrl+W to close) and supports Chrome, Edge, and Firefox. Firefox windows (where each tab is process-isolated as its own window) are closed directly via a `WM_CLOSE` message. Returns the count of closed tabs. Used by `Close-Project` to close Swagger tabs regardless of which tab is currently focused.
- **Parameters:** -ProcessName, -TitlePatterns
- **Usage:** `Close-BrowserTabsByPattern -ProcessName "chrome" -TitlePatterns @("(?i)swagger")`, `Close-BrowserTabsByPattern -ProcessName "msedge" -TitlePatterns @("(?i)localhost:5000")`

For each browser window it first checks the window title against the patterns (handling Firefox's per-tab windows), closing it directly when it matches. Otherwise it cycles through the window's tabs with Ctrl+Tab, closing any whose title matches with Ctrl+W, until it loops back to an already-seen title or hits the per-window safety limit of 30 tabs.

Keystrokes land in whichever window has focus, so the browser window is brought to the foreground and verified ([Confirm-WindowForeground](window.md#confirm-windowforeground)) right before every Ctrl+Tab and Ctrl+W, and the window's tabs are left alone the moment that fails - otherwise a Ctrl+W meant for the browser closes the terminal tab the command was typed in. The active tab's title is read from that exact window (browser windows share one process) with the window cache cleared ([Clear-WindowCache](window.md#clear-windowcache)), and after each keystroke the loop waits up to 300 ms ([Wait-Until](helper.md#wait-until)) for the title to change, so it never acts on a tab that is already gone.

| Parameter        | Description                                                               |
| ---------------- | ------------------------------------------------------------------------- |
| `-ProcessName`   | The browser process name (e.g. `chrome`, `msedge`, `firefox`). Mandatory. |
| `-TitlePatterns` | Array of regex patterns matched against tab/window titles. Mandatory.     |

```powershell
# Close all Chrome tabs whose title contains "swagger" or a failed page load
Close-BrowserTabsByPattern -ProcessName "chrome" -TitlePatterns @("(?i)swagger", "(?i)problem.*loading.*page")

# Verbose diagnostic output
Set-LogLevel Verbose { Close-BrowserTabsByPattern -ProcessName "msedge" -TitlePatterns @("(?i)localhost:5000") }
```

**See also:** [Close-Project](#close-project)

## [Close-Project](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Close-Project.ps1)

- **Description:** Closes all project-specific resources opened by `Open-Project` (Visual Studio windows, VSCode windows, Windows Terminal tabs, and browser tabs/windows), enabling fast switching between projects by closing only project-specific resources while keeping workspace-level applications running. Terminal tabs go through [Close-ProjectTerminals](#close-projectterminals), which never closes the tab the command runs in. Focus then returns to this shell's own terminal window, and any keyboard modifier left held by synthesized keystrokes is released ([Reset-KeyboardModifiers](window.md#reset-keyboardmodifiers)). If no project is given, an interactive selection menu is shown. Entries put inside [groups](../configuration/configuration-reference.md#menu-groups) are shown that way in the menu, and a group stands for everything in it.
- **Parameters:** -Project
- **Usage:** `Close-Project`, `Close-Project MyProject`, `Close-Project -Project MyProject, OtherProject`
- **Implementation Note:** Uses Helper-module support functions to resolve configured solution/folder paths into real window-title candidates (`Get-WindowTitleCandidates`) and to match Visual Studio and VS Code windows against them (`Test-WindowTitleCandidates`, with the window's process name); Swagger tab patterns are delegated to `Get-SwaggerCloseTitlePatterns`.

Projects must be defined in `$Configuration.ProjectActions` (there is no separate project list); the project's action list there is also what tells the function what to close. For each selected project the function closes:

- **Visual Studio** windows for each `Open-VisualStudio` action, matched by its `Solution` parameter (`{ProjectName}` replaced) and the path that name resolves to via `VisualStudioSolutions`, including a window in a debug session (`MySolution (Debugging) - Microsoft Visual Studio`).
- **VSCode** windows for each `Open-VSCode` action, matched by its `Folder` parameter (`{ProjectName}` replaced) and the path that name resolves to via `VSCodeProjects`.

A Visual Studio or VS Code window is closed only when a candidate is a whole ` - ` separated segment of its title, as [Test-WindowTitleCandidates](helper.md#test-windowtitlecandidates) describes. Closing a project whose folder is `MyApp` therefore leaves a `myapp-ui` window open, and closing `MySolution` leaves `MySolution.Tests` open.
- **Terminal tabs** named after the project (e.g. `MyProject.Api`, `MyProject.Ui`), when the project has an `Open-ProjectTerminals-Or-RunProject`, `Open-ProjectTerminals` or `Run-Project` action - delegated to `Close-ProjectTerminals`, which closes matching tabs through their UI Automation close buttons (no keystrokes).
- **Browser tabs** in the configured `Universal.DefaultBrowser` (skipped when it is empty or not a `Universal.Browsers` key) whose titles contain the project name. If a `Swagger` entry under `BrowserGroups` matches the project, it also closes tabs titled "Swagger UI" (backend running) or, for localhost URLs, "Problem loading page" (backend not running) - those extra patterns come from [Get-SwaggerCloseTitlePatterns](#get-swaggerclosetitlepatterns) and are empty for a project with no `Swagger` entry. Closing is delegated to `Close-BrowserTabsByPattern`, which cycles through all tabs so it works even when a different tab is focused.

After closing, `Focus-TerminalTab` refocuses the terminal window this shell runs in (resolved with `Resolve-HostingTerminalTab`), falling back to the first `WindowsTerminal` process's main window when that cannot be resolved. Resolving configured paths to window-title candidates makes matching reliable when the project key differs from the actual solution/folder name shown in the title (e.g. `MyProjectKey` vs `My.Project.Solution` / `Project`).

| Parameter  | Description                                                                                                                |
| ---------- | -------------------------------------------------------------------------------------------------------------------------- |
| `-Project` | One or more project names to close (must exist in `$Configuration.ProjectActions`). Omit to show the interactive selection menu. |

```powershell
# Interactive menu to select project(s) to close
Close-Project

# Close all resources for a single project
Close-Project MyProject

# Close resources for multiple projects at once
Close-Project -Project MyProject, OtherProject

# Verbose diagnostic output
Set-LogLevel Verbose { Close-Project MyProject }
```

**See also:** [Close-ProjectTerminals](workflow.md#close-projectterminals)

## [Close-ProjectTerminals](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Close-ProjectTerminals.ps1)

- **Description:** Closes all Windows Terminal tabs matching a specific project name pattern. Reads the tab strip of every Windows Terminal window through UI Automation ([Get-WindowsTerminalTabTitles](helper.md#get-windowsterminaltabtitles)) and closes the tabs whose titles match `ProjectName.*` (e.g., `MyProject.Api`, `MyProject.Ui`) through each tab's own close button ([Close-WindowsTerminalTab](helper.md#close-windowsterminaltab)). No window is focused and no keystroke is sent. The tab this shell runs in ([Resolve-HostingTerminalTab](helper.md#resolve-hostingterminaltab)) and the tab named by `-StartingTabTitle` are never closed. Used by both Close-Project and Run-Project to prevent duplicate tabs. Returns the count of closed tabs.
- **Parameters:** -ProjectName, -TerminalWindowHandle, -StartingTabTitle
- **Usage:** `Close-ProjectTerminals -ProjectName MyProject`

A terminal window whose tabs cannot be read - Windows Terminal composes its tab strip only while its virtual desktop is on screen - has that desktop brought up for the read ([Ensure-DesktopVisible](window.md#ensure-desktopvisible)), and the view is put back afterwards. A window that stays unreadable is reported with a warning and its tabs are left open. There is no Ctrl+Tab / Ctrl+W fallback: those keys act on whatever tab is active, which is how the calling tab used to get closed (see [Close-Project Closes The Calling Tab](../reference/troubleshooting.md#close-project-closes-the-calling-tab-and-leaves-the-project-tabs-open)). Because `Open-Terminal` uses `--suppressApplicationTitle`, tab names are preserved even while child processes (npm, node, dotnet) are running, so matching tabs can be closed directly.

| Parameter               | Description                                                                       |
| ----------------------- | --------------------------------------------------------------------------------- |
| `-ProjectName`          | Project prefix used to match tab titles like `MyProject.Api` (mandatory).         |
| `-TerminalWindowHandle` | Only close tabs in this Windows Terminal window. Without it every window is used. |
| `-StartingTabTitle`     | Title of a tab that must never be closed, besides the tab this shell runs in.     |

```powershell
# Close all tabs named MyProject.* (e.g., MyProject.Api, MyProject.Ui)
Close-ProjectTerminals -ProjectName MyProject

# Verbose diagnostic output
Set-LogLevel Verbose { Close-ProjectTerminals -ProjectName MyProject }
```

**See also:** [Close-Project](#close-project), [Run-Project](helper.md#run-project), [Focus-TerminalTab](#focus-terminaltab)

## [Close-Workspace](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Close-Workspace.ps1)

- **Description:** The counterpart to `Open-Workspace`, one level above `Close-Project`: closes every window and every Windows Terminal tab that a workspace open produced. Where `Close-Project` closes one project's resources and deliberately leaves workspace-level applications running, this tears the whole workspace down. Ownership comes from the tracker `Open-Workspace` writes, never from `WorkspaceActions` - configuration cannot express which *instance* of a shared application belongs to which workspace, and guessing is what this exists to avoid. If no workspace is given, an interactive menu lists the workspaces currently tracked as open.
- **Parameters:** -Workspace, -StatePath, -WhatIf
- **Usage:** `Close-Workspace`, `Close-Workspace Server`, `Close-Workspace -Workspace Server, WinuX`, `Close-Workspace Server -WhatIf`
- **Alias:** cw
- **Implementation Note:** Reads [Get-WorkspaceState](#get-workspacestate); closes windows with `WM_CLOSE` and terminal tabs through their UI Automation close button; verifies with [Wait-WindowsClosed](window.md#wait-windowsclosed); rewrites the tracker with [Save-WorkspaceState](#save-workspacestate).

### Where ownership comes from

Every `Open-Workspace` invocation records what it actually opened - a before/after diff of the windows on screen and of the Windows Terminal tab strip - as one tracker entry (see [Get-WorkspaceOpenDelta](#get-workspaceopendelta)). `Close-Workspace` closes exactly what that entry lists, and nothing else.

That single fact delivers the single-instance guarantee for free. Obsidian launched by workspace A is already running when B is opened alongside, so B's `Open-Obsidian` action creates no window, so Obsidian never enters B's record, so closing B leaves it running.

A **plain** open additionally claims what was already on screen when it finishes, because it reset the virtual desktops first - the screen *is* that workspace. That is what stops an application which was already running from surviving every teardown forever: it produced no new window to diff, so a strict diff would never record it, it would still be running at the next open, and it would never become closable. An **`-Alongside`** open never claims, because it adds to a screen other workspaces are already using and taking their windows would let closing this one close theirs. Processes named in `Universal.VisibleWindowExclusions` - the same list `Kill-All` uses to decide what a blunt teardown leaves alone - are never claimed that way, so a plain open does not take ownership of the whole terminal window it was typed in, of PowerToys, or of anything else that merely happened to be running. A window the open genuinely *created* is always recorded, whatever its process is called.

With no tracker at all - a workspace opened before this feature existed, from another session, or left over from before a reboot - the command says so and stops, rather than falling back to `WorkspaceActions`, which would reintroduce exactly the ownership ambiguity the tracker removes.

### The second claim: the workspace's own virtual desktops

A workspace owns the virtual desktops it opened on, so **a window sitting on one of them belongs to it** even when the diff never recorded it - a browser window that was already open and got reused, a dialog an action spawned indirectly, anything that had no top-level window yet when the snapshot was taken. This is what makes "everything on that workspace's desktops goes" true rather than approximately true, and it is also what tells the teardown which desktops to remove.

Which desktops those are is resolved from **where the workspace's own windows are standing at teardown time**, never from a stored index. Desktop indexes shift whenever a desktop to their left is removed, so a stored one goes stale, and acting on a stale index would reach onto another workspace's desktop. Handles are stable, so resolving them live ([Get-WindowDesktopIndex](window.md#get-windowdesktopindex)) is the one answer that cannot be wrong. Desktops belonging to a workspace that stays open are excluded from both halves of this - the claim and the removal.

### What a teardown does

- **Windows** are matched by [Resolve-TrackedWorkspaceWindow](#resolve-trackedworkspacewindow): recorded handle, then re-resolved by process id + process name only when that process has a single live window (Electron applications recreate their window without restarting), then by process name + **exact** title (the application restarted outright). A record that named no process is never matched on title alone - a title is not evidence of ownership.
- **A window matched by its own live handle is unambiguously this workspace's.** The survivor guard - the handles and process/title identities of every workspace that stays open, claimed up front - applies in full to a *re-resolved* window, but only its handles apply to an exact handle match. Process name plus title is **not** unique across workspaces: open WinuX and Client and each has a `YouTube - Mozilla Firefox` and a `New chat - Claude - Mozilla Firefox`. Guarding an exact match on identity therefore left the closing workspace's own YouTube and AI windows on screen, protected by the other workspace's identically titled ones.
- **Anything else standing on this workspace's desktops** is closed too, unless a workspace that stays open recorded it or owns the desktop it is on. Identity is deliberately not consulted here either, for the same reason - the desktop already discriminates.
- **A locked window** ([Lock-Windows](window.md#lock-windows)) stays open and is named at the end. The workspace is closed around it: its desktops go as usual, so Windows moves the window to a neighbouring one, and it belongs to no workspace afterwards.
- **Closing** is `WM_CLOSE`, exactly as `Close-Project` does it, so unsaved work still prompts. A window that refuses is reported and left alone - never force-killed.
- **Terminal tabs** are closed through their UI Automation close button (no focus stealing, no synthesized keystrokes), and the window is left to disappear with its last tab, because a `WM_CLOSE` on a multi-tab window raises a "close all tabs?" confirmation. A terminal window the workspace *opened* (the `-Alongside` flow creates one) belongs to it whole, so every tab in it goes; a window it merely put tabs into keeps everything else. An owned window still standing after the tab pass is closed directly, so it can never be orphaned.
- **The shell a plain open was typed in** has its tab in that same window, next to the project tabs, and no diff records it. Its tab is closed as well when it is the only one the workspace would leave there, so the window goes with the workspace. It stays when other tabs are open next to it, when `Close-Workspace` runs in it, when a workspace that stays open uses the window, or when that shell has ended (its process ID is gone, or belongs to something that started after the open). Windows Terminal does not say which tab a process runs in, so that tab is found by elimination: after dragging it into another window, the one other tab left behind would be closed in its place.
- **A workspace opened again** keeps what its earlier open recorded in Windows Terminal: the tabs that are still there, the terminal windows it opened and, when the second open was typed in another window or in one of the workspace's own tabs, the shell it was first opened from. The second open creates none of these, so its own diff does not see them.
- **Terminals on other desktops** are handled by [Ensure-DesktopVisible](window.md#ensure-desktopvisible): Windows Terminal composes its tab strip only while its desktop is visible and reports no tabs at all otherwise, and a workspace's terminal is by definition parked on one of the workspace's own desktops once the layout pass has moved it. The desktop is brought up only when the first read comes back empty, at most once per window, and the view is put back before the desktop sweep.
- **The calling tab**, when it belongs to the workspace being closed, is closed last through `Invoke-TerminateWindowsTerminalTabsExit` - it cannot close itself mid-run. The tracker is written *before* that, because the exit skips everything after it.
- **Afterwards the workspace's desktops go with it** - named explicitly via `Remove-VirtualDesktops -Index`, then `-EmptyOnly` as a net for any desktop this teardown emptied without ever having had a window on it - and focus returns to the calling terminal. Both run last, once everything has actually gone, rather than opening the teardown with a report about desktops the *previous* run emptied.

  Naming them explicitly matters: the one window a teardown cannot close before that point is **the shell it is running in**. When the workspace opened that shell (the `-Alongside` flow does), its desktop is never empty at sweep time, so an `-EmptyOnly` sweep can never remove it and no later run ever would either - the session ends up one desktop wider per open/close cycle. Removing the desktop relocates that window instead of stranding it, which Windows does automatically. Nothing has to be re-mapped afterwards, because no desktop index is ever stored.

Closed entries are dropped from the tracker, so a second call is a clean no-op. There is no confirmation prompt - closing is not destructive and it is the caller's job to know when to run it - but `-WhatIf` gates every close, the tracker write, the desktop removal and the process exit.

### One row per instance

The menu lists one row per tracked **instance**, not per name. Opening the same workspace twice - `w Example -Browser Chrome` then `w Example -Browser Edge -Alongside` - produces two entries describing two separate sets of windows sitting side by side, so either can be closed on its own:

```text
[Open workspaces to close]

 [1] Example (plain, desktop 1)
 [2] Example (alongside, desktop 6)
 [3] WinuX

Enter workspace(s) to close or press [Enter] to cancel (space/comma-separated): 2
```

A name with a single instance keeps its bare name, so the everyday menu gains nothing to read. Several instances of one name are labelled by **where they are**, because that is what the choice is actually between when two of them are on screen at once; the desktop number is 1-based, matching the layout-file convention, and names the desktop the workspace starts on. The teardown title uses the same number, so the two never disagree about which instance is going.

Naming a whole workspace still closes every instance of it, so `Close-Workspace Example` ends that workspace entirely and stays usable from a script - it does not stop to ask. To target one exactly, pick its row or pass the full label as an argument (`Close-Workspace 'Example (alongside, desktop 6)'`). The menu is multi-select, so `1,2` closes both.

One mechanical detail worth knowing: `Resolve-Selection` splits *typed* input on whitespace and commas, so a label containing spaces can only be chosen by its number at the prompt. Passed as an argument it is matched whole, which is why both forms are supported.

| Parameter    | Description                                                                                                                                                        |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `-Workspace` | One or more workspace names to close, or the full label of a single instance. A bare name closes every tracked instance of it. Omit for an interactive menu. Only *tracked* names and labels are offered or accepted - a workspace that is configured but not open is not something this command can close. |
| `-StatePath` | Full path to the tracker file. Defaults to [Get-WorkspaceStatePath](#get-workspacestatepath). Mainly a test seam.                                                    |
| `-WhatIf`    | Report every window, tab and desktop that would be closed, and change nothing.                                                                                      |

```powershell
# Interactive menu listing the workspaces currently open
Close-Workspace

# Close every tracked instance of a workspace, however it was opened
Close-Workspace Server

# Or via the alias
cw Server

# Close ONE instance of a workspace that is open twice, leaving the other running
cw 'Example (alongside, desktop 6)'

# Close two workspaces in one pass
Close-Workspace -Workspace Server, WinuX

# See the whole plan without touching anything
Close-Workspace Server -WhatIf

# Verbose diagnostic output (per-window and per-tab decisions)
Set-LogLevel Verbose { Close-Workspace Server }
```

**See also:** [Open-Workspace](#open-workspace), [Close-Project](#close-project), [Get-WorkspaceState](#get-workspacestate), [Get-WorkspaceOpenDelta](#get-workspaceopendelta), [Wait-WindowsClosed](window.md#wait-windowsclosed), [Ensure-DesktopVisible](window.md#ensure-desktopvisible), [Get-WindowDesktopIndex](window.md#get-windowdesktopindex), [Remove-VirtualDesktops](system.md#remove-virtualdesktops)

## [ConvertTo-WorkspaceOpenSummary](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/ConvertTo-WorkspaceOpenSummary.ps1)

- **Description:** The arithmetic behind [Measure-WorkspaceOpen](#measure-workspaceopen)'s closing table and [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement)'s replay, kept in one place so a table rebuilt from the file says the same thing the live run said. Takes the per-run rows of one session (warm-ups dropped by their `Measured` flag) and returns one summary per variant, in the order the variants first ran: measured runs, `Clean` (ended `Applied` on the first attempt), `Retries`, `NotApplied`, median/min/max total, the clean-run median, and the medians of the phases the layout flags control (`Layout`, `FancyZones`, `Wait`, `Position+Snap`, `Verify`). Medians, not averages, so one outlier cannot decide the experiment. Every variant is also compared with the reference - the first variant by default, `Baseline` in the one-factor-at-a-time set, or `-Reference` by name: `Effect` is the variant's clean median minus the reference's in seconds (negative is faster; the plain median stands in for a variant with no clean run), `Spread` is the range of the variant's own clean-run totals (all its totals when it has no clean run) - how much two opens of the same configuration differed - and `Verdict` is `Reference`, `Noise` when |`Effect`| is not larger than half the larger of the two spreads (a difference smaller than the within-variant scatter is not evidence of anything), otherwise `Faster` or `Slower`. A coarse sanity check, not a significance test: with five runs per variant it resolves effects of a few seconds and nothing finer.
- **Parameters:** -Row, -Reference
- **Usage:** `Read-WorkspaceOpenMeasurement -Session 20260907-135804 | ConvertTo-WorkspaceOpenSummary | Format-Table -AutoSize`, `ConvertTo-WorkspaceOpenSummary -Row $rows -Reference 'ApplyMethod=Hotkeys'`

| Parameter    | Description                                                                                                        |
| ------------ | ------------------------------------------------------------------------------------------------------------------ |
| `-Row`       | The per-run rows, as `Measure-WorkspaceOpen` produced them or `Read-WorkspaceOpenMeasurement` read them back. Pipeline input works. |
| `-Reference` | The variant every other one is compared with. The first variant to run by default, and also when the name matches no variant. |

**See also:** [Measure-WorkspaceOpen](#measure-workspaceopen), [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement), [Read-WorkspaceOpenMeasurement](#read-workspaceopenmeasurement)

## [Docker-Cleanup](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Docker-Cleanup.ps1)

- **Description:** Menu-driven Docker maintenance that shows what each action would touch before one confirmation. Presents the actions defined in `Configuration.DockerCleanupActions` (each entry: `Name`, `Command`, optional `Description`, `PreviewCommand` and `ConfirmationMessage`) plus an `All` option on a multi-select menu, and runs the selected ones in configuration order, whatever order they were picked in. Before anything runs, every selected action prints its name, its `Description` and the items its `PreviewCommand` lists (the running containers, the images, the volumes...); an action whose preview lists nothing is skipped with "nothing to do", and when nothing is left the function returns without asking. One red confirmation then covers every remaining action that carries a `ConfirmationMessage` - the action's own message when it is the only one, "Are you sure you want to run these N actions?" otherwise - and pressing Enter defaults to "No", so destructive operations can never fire on muscle memory. A failing action is reported with its exit code and the remaining ones still run. When the Docker daemon is not running (`docker info` fails), `Configuration.DockerCleanupStartMode` decides: `"Ask"` (the default, also used for an empty or unknown value) asks whether to start Docker with Enter meaning Yes, `"Always"` starts it without asking, `"Never"` warns and returns. Docker is started through [DockerWizard](#dockerwizard) `-PassThru`, and the menu appears only once it reports `Success`; a declined prompt or a failed start returns without touching anything. Warns and returns without a menu when the `docker` CLI is not installed or no actions are configured; a non-zero exit code from the command is reported as a failure. Needs `docker` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command. Entries put inside [groups](../configuration/configuration-reference.md#menu-groups) are shown that way in the menu, and a group stands for everything in it.
- **Parameters:** -Action
- **Usage:** `Docker-Cleanup`, `Docker-Cleanup "Delete all volumes"`, `Docker-Cleanup All`

The shipped defaults are five actions in a safe order - stop all containers, delete all containers (running ones too), delete all images, delete all volumes (named and anonymous), and prune unused networks and the build cache - so `All` wipes Docker completely, which `docker system prune -a --volumes` alone does not (it keeps running containers and the images they use). The list is plain configuration: forks replace it wholesale in `Configuration.local.psd1` to add or reword actions (the override replaces the array, so carry over any defaults you want to keep). The safeguard itself is [Resolve-Selection](helper.md#resolve-selection)'s `-ConfirmationMessage` parameter, so any other caller can reuse it.

| Parameter | Description                                                                                          |
| --------- | ----------------------------------------------------------------------------------------------------- |
| `-Action` | Optional configured action name(s), menu numbers, or `All`, run directly, skipping the menu. The preview and the confirmation still apply. |

```powershell
# Interactive menu of configured cleanup actions
Docker-Cleanup

# Run a specific action directly - the preview and the red confirmation prompt still gate it
Docker-Cleanup "Delete all volumes"

# Wipe everything: every configured action, previewed together, one confirmation
Docker-Cleanup All

# Several actions, run in configuration order
Docker-Cleanup "Delete all containers", "Delete all volumes"
```

**See also:** [DockerWizard](#dockerwizard), [Start-Containers](#start-containers), [Resolve-Selection](helper.md#resolve-selection)

## [DockerWizard](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/DockerWizard.ps1)

- **Description:** Starts or stops Docker Desktop with loading-spinner feedback, daemon readiness detection, graceful Docker Desktop CLI integration, and Docker-owned WSL cleanup. When starting, it can clean up a partial Docker state, launch Docker Desktop in detached mode (falling back to `Open-Docker`), wait for `docker info` to succeed, and optionally start Docker Compose services from an explicit compose file path or a project directory (probing `compose.yaml`, `compose.yml`, `docker-compose.yaml` and `docker-compose.yml`, the same precedence `docker compose` itself uses). When stopping, it first requests a graceful shutdown and then force-cleans Docker-owned helper processes and `docker-desktop` WSL distros only if Docker gets stuck. Used by `Run-Project` and `Start-Containers` to transparently spin up database containers, by `Docker-Cleanup` to start a stopped daemon before its menu (per `DockerCleanupStartMode`), and by `Kill-All` (`DockerWizard -Stop`) to shut Docker down. Needs `docker` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command.
- **Parameters:** -Stop, -ComposeProjectPath, -ComposeFilePath, -PassThru
- **Usage:** `DockerWizard`, `DockerWizard -Stop`, `DockerWizard -ComposeProjectPath "<DevRoot>\MyProject"`, `DockerWizard -ComposeFilePath "C:\WinuX\Docker\docker-compose.postgresql.yml"`

`DockerWizard` treats Docker Desktop as more than a single Windows process. It also checks for Docker-owned `wsl.exe` helper processes and terminates `docker-desktop` WSL distros when Docker is stuck in a partial `starting` state. On start it polls for daemon readiness; on stop it requests a graceful shutdown and only escalates to force-cleanup if the shutdown stalls. The polling budgets come from `Configuration.DockerTimeouts` (`StartSeconds`/`StopSeconds`/`CleanupSeconds`, defaulting to 180/60/30) so slower machines can raise them.

The project-directory probe follows the Compose spec's own precedence, so a project that carries several compose files starts the same file `docker compose` would pick, and a project whose only compose file is the spec-preferred `compose.yaml` is no longer reported as having none. Compose startup runs `docker compose up -d` unconditionally - `up -d` is idempotent, so a half-stopped stack is reconciled to the compose file instead of being skipped because one container still runs. A compose path that does not exist is reported with a warning instead of being silently ignored.

| Parameter             | Description                                                                                                                                 |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Stop`               | Stops Docker Desktop: requests a graceful shutdown, then force-cleans Docker-owned WSL distros and helper processes if the shutdown stalls. |
| `-ComposeProjectPath` | Project directory to start Compose services from; probes `compose.yaml`, `compose.yml`, `docker-compose.yaml`, `docker-compose.yml` in that order and takes the first that exists. |
| `-ComposeFilePath`    | Explicit Docker Compose file path; used directly, taking precedence over `-ComposeProjectPath`.                                             |
| `-PassThru`           | Returns `[PSCustomObject]@{ Success; ComposeFilePath }` so callers can branch on the outcome instead of reading module-scoped state.        |

```powershell
# Start Docker Desktop and wait for the daemon to become ready
DockerWizard

# Stop Docker Desktop cleanly
DockerWizard -Stop

# Start Docker and spin up Compose services from a project directory
DockerWizard -ComposeProjectPath "<DevRoot>\MyProject"

# Start Docker and spin up Compose services from a specific compose file
DockerWizard -ComposeFilePath "C:\WinuX\Docker\docker-compose.postgresql.yml"

# Branch on the outcome (what Run-Project and Start-Containers do)
$result = DockerWizard -ComposeFilePath "C:\WinuX\Docker\docker-compose.postgresql.yml" -PassThru
if (-not $result.Success) { return }
```

**See also:** [Start-Containers](#start-containers), [Docker-Cleanup](#docker-cleanup), [Resolve-ProjectDockerCompose](#resolve-projectdockercompose), [Kill-All](system.md#kill-all)

## [EfCoreMigrationWizard](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/EfCoreMigrationWizard.ps1)

- **Description:** Interactive, menu-driven Entity Framework Core migration manager for a .NET solution. Searches up and down from the current directory to locate the nearest `.sln`, then discovers migration projects (dedicated `*.Migrations` csproj files or any project containing a `*ModelSnapshot.cs`), detects the active database provider from appsettings (PostgreSQL, Oracle, SqlServer), and resolves the startup project and DbContext. Offers menu options to add, remove, redo, squash, and sync migrations across database projects. Needs `dotnet` and the `dotnet-ef` tool: a missing `dotnet` is offered for install by [Confirm-ExternalTool](application.md#confirm-externaltool), a missing `dotnet-ef` is reported with its install command (`dotnet tool install --global dotnet-ef`), and the wizard stops before it searches for a solution.
- **Usage:** `EfCoreMigrationWizard`, `efm`
- **Alias:** efm

Discovery work is delegated to focused Helper-module functions (`Find-EfMigrationProjects`, `Get-EfCurrentDatabaseType`, `Find-EfStartupProject`, `Resolve-EfMigrationDbContext`, `Get-EfMigrations`). DbContext resolution is optimized for the common case: when a migrations project has a single `ModelSnapshot` (one DbContext), commands run without `--context` and the slow `dotnet ef dbcontext list` design-time build is skipped; ambiguous or absent cases fall back to a project source scan plus design-time discovery, prompting for selection only when multiple contexts exist. Project and startup paths are normalized to the solution root for reliable `dotnet ef` execution.

The menu adapts to the current state (redo appears only with at least two migrations, remove and squash with at least one, sync only when multiple migration projects are present):

| Option                              | Behavior                                                                                                                 |
| ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| Add new migration                   | Prompts for a name and runs `dotnet ef migrations add`.                                                                  |
| Redo last migration                 | Reverts the database to the previous migration, removes the last migration, then re-adds it with the same name.          |
| Remove last migration               | Reverts the database to the previous migration (or initial state), then runs `dotnet ef migrations remove`.              |
| Squash all migrations               | After a confirmation, deletes every `*.cs` file in the migrations folder and creates a single `initial-migration`. Intended for use before an app reaches production. |
| Sync migration to other database(s) | Adds a migration with the same name (it offers the last migration's name, else prompts) to the selected other database projects, running it now or printing the command to run manually. It does not change appsettings: it names the provider flag each target needs enabled (`UseNpgSql`, `UseOracle`, `UseSqlServer` in `appsettings.Development.json`). |

```powershell
# Open the wizard in the context of the nearest solution file
EfCoreMigrationWizard

# Same, via alias
efm
```

> [!TIP]
> If migration creation fails with "No DbContext named ...", rerun the wizard after a profile reload. The wizard prefers EF CLI-discovered design-time contexts over stale snapshot names.

## [Focus-TerminalTab](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Focus-TerminalTab.ps1)

- **Description:** Helper that focuses Windows Terminal and optionally navigates to a specific tab by title. With a `-TargetTitle` and no `-WindowHandle`, it first finds the terminal window that holds that tab (UI Automation, no focus change) and activates exactly that window; the tab is then selected through [Select-WindowsTerminalTab](helper.md#select-windowsterminaltab). Only when UI Automation cannot select it does it fall back to cycling tabs with Ctrl+Tab until the window title matches. Without a handle to activate it uses `AppActivate` with a `SetForegroundWindow` fallback when the process ID is stale. Used by Close-Project (with its own terminal window's handle), Run-Project, Close-Workspace, Reset-Windows, Kill-All and Focus-VirtualDesktop to land back on the terminal window or the starting tab.
- **Parameters:** -TargetTitle, -WindowHandle, -Quiet
- **Usage:** `Focus-TerminalTab`, `Focus-TerminalTab -TargetTitle "PowerShell"`, `Focus-TerminalTab -WindowHandle $window.Handle -Quiet`

`-WindowHandle` exists because `AppActivate` takes a **process** id and one Windows Terminal process hosts every one of its windows: without it the window that comes forward is that process's main window, not necessarily the wanted one. A caller that has already resolved which terminal window it means - [Focus-VirtualDesktop](window.md#focus-virtualdesktop), which must not let focus wander onto a window living on another virtual desktop - passes the handle, and that exact window is activated through [Confirm-WindowForeground](window.md#confirm-windowforeground) (force and verify, retried while the focus handoff settles), falling back to `SetForegroundWindow` on the same handle. The tab-cycling loop reads its title back from that window too, so it cannot cycle tabs in one window while judging the result by another.

| Parameter      | Description                                                                                          |
| -------------- | ---------------------------------------------------------------------------------------------------- |
| `-TargetTitle` | Title of the tab to focus. Omit to only activate the Windows Terminal window without switching tabs. |
| `-WindowHandle` | Activate exactly this terminal window instead of the first `WindowsTerminal` process's main window. |
| `-Quiet`       | Switch. Suppresses the informational output while focusing.                                          |

```powershell
# Activate Windows Terminal without switching tabs
Focus-TerminalTab

# Activate Windows Terminal and cycle to the tab titled "PowerShell"
Focus-TerminalTab -TargetTitle "PowerShell"

# Activate one specific terminal window (the caller owns the section output)
Focus-TerminalTab -WindowHandle $terminalOnTarget.Handle -Quiet
```

## [Format-WorkspaceInvocation](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Format-WorkspaceInvocation.ps1)

- **Description:** Writes an [Open-Workspace](#open-workspace) call as the command line that repeats it. Used wherever the open has to run again in another shell: the new window of [Start-AlongsideWorkspace](#start-alongsideworkspace), and the rerun after a failed layout ([Set-WorkspaceRerunCommand](window.md#set-workspacereruncommand)). Names and values are single-quoted with a quote inside doubled, so they arrive as they were and nothing in them is run. Extra arguments keep their order: a string that starts with `-` is a parameter name, a boolean becomes `$true` or `$false`, and a list is written comma-separated. Reads no configuration.
- **Parameters:** -Workspace, -Project, -Alongside, -ExtraArgs
- **Usage:** `Format-WorkspaceInvocation -Workspace 'MyProject', 'MyRepo' -Alongside -ExtraArgs '-Repository', 'OtherGroup'`

```powershell
Format-WorkspaceInvocation -Workspace 'MyProject', 'MyRepo' -Alongside -ExtraArgs '-Repository', 'OtherGroup'
# Open-Workspace -Workspace 'MyProject', 'MyRepo' -Alongside -Repository 'OtherGroup'
```

**See also:** [Open-Workspace](#open-workspace), [Start-AlongsideWorkspace](#start-alongsideworkspace)

## [Format-WorkspaceStateContent](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Format-WorkspaceStateContent.ps1)

- **Description:** Renders open-workspace tracker entries as the PowerShell data file [Get-WorkspaceState](#get-workspacestate) reads back, so the tracker is parsed in restricted language mode (data only, never executed) exactly like the repository's layout and configuration `.psd1` files.
- **Parameters:** -Entry
- **Usage:** `Set-Content -Path $path -Value (Format-WorkspaceStateContent -Entry $entries) -NoNewline`

Deliberately *not* a general-purpose serializer. The tracker schema is fixed and entirely scalar - strings, integers and booleans in a known shape - so each field is written by name with the right conversion. That makes the output predictable, keeps a rogue value from silently changing the file's structure, and avoids a second copy of the recursive serializer `Save-CurrentLayout` carries for its own, differently shaped snapshot. Every string is single-quoted with embedded quotes doubled (the only escaping a PowerShell single-quoted literal needs) because window titles routinely contain apostrophes. An empty array produces a valid file with no entries, which is how a teardown clears the tracker.

| Parameter | Description                                                                              |
| --------- | ---------------------------------------------------------------------------------------- |
| `-Entry`  | The tracker entries to render. Mandatory; may be an empty collection. |

```powershell
# Write the tracker
Set-Content -LiteralPath (Get-WorkspaceStatePath) -Value (Format-WorkspaceStateContent -Entry $entries) -NoNewline -Encoding UTF8
```

**See also:** [Save-WorkspaceState](#save-workspacestate), [Get-WorkspaceState](#get-workspacestate)

## [Get-StartupTaskDefinitions](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-StartupTaskDefinitions.ps1)

- **Description:** Reads the startup tasks of the configuration (`Startup.Tasks`), validated and with every default filled in. The one place that knows the shape of an entry, so [Invoke-StartupTasks](#invoke-startuptasks) (what runs), [Set-StartupTasks](bootstrap.md#set-startuptasks) (what Windows is told) and [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck) (which open shells look again) can never disagree. Returns one object per task, in configuration order: `Name`, `Trigger` (an array, in canonical spelling whatever the file's casing), `InScope` (whether the task's `Machine` scope, checked by [Test-MachineTypeScope](bootstrap.md#test-machinetypescope), and its `Hostname` list cover this machine - a task with neither runs on every machine, and with both, both must match), `Valid`, `Errors` and `Parameters`, the hashtable to splat onto [Invoke-StartupTask](#invoke-startuptask) (every option with its default filled in, without `Trigger`). An entry that breaks a rule comes back with `Valid = $false` and its `Errors`, and is never run - `Invoke-StartupTasks` reports it at every run: an entry that is not a hashtable, an unknown key, a missing, malformed or repeated `Name`, a missing or unknown `Trigger` (`Boot` is refused by name, because nothing can run before sign-in with a desktop and the user's saved credentials), an unknown `Window`, `KeepOpen`, `Frequency` or `Elevation`, `Elevation` `Prompt` or `Silent` on a task that has the `TerminalOpen` trigger (an inline run cannot be elevated), a `DayStartHour` outside 0-23, an `IntervalHours` that is not a number, a `Timeout` that is not a number of seconds of 0 or more, or a `Requires` name with no `Startup.Conditions` entry.
- **Parameters:** -Name, -Trigger (SignIn, Unlock, Wake, TerminalOpen), -Configuration
- **Usage:** `Get-StartupTaskDefinitions | Format-Table Name, Trigger, InScope, Valid`, `Get-StartupTaskDefinitions -Trigger SignIn | Where-Object { $_.Valid -and $_.InScope }`, `(Get-StartupTaskDefinitions -Name MyTask).Errors`

The options of an entry, their values and their defaults are listed under [Invoke-StartupTasks](#invoke-startuptasks). Two defaults depend on the entry itself: `KeepOpen` is `OnFailure`, or `Always` for a task without a `Command` (a plain terminal that closed at once would be no terminal), and an absent or empty `Elevation` is `None`.

| Parameter                | Type          | Default                 | Description                                                                                         |
| ------------------------ | ------------- | ----------------------- | --------------------------------------------------------------------------------------------------- |
| `-Name`                  | `string[]`    | -                       | Return only the tasks with these names.                                                             |
| `-Trigger`               | `string`      | -                       | Return only the tasks that have this trigger: `SignIn`, `Unlock`, `Wake` or `TerminalOpen`.         |
| `-Configuration`         | `object`      | `$global:Configuration` | The configuration to read `Startup` from. The machine scope (`Test-MachineTypeScope`) is always resolved against the loaded configuration. |

```powershell
# Every configured startup task, and whether it applies to this machine
Get-StartupTaskDefinitions | Format-Table Name, Trigger, InScope, Valid

# Why is MyTask never started?
(Get-StartupTaskDefinitions -Name MyTask).Errors

# The options MyTask runs with, defaults filled in
(Get-StartupTaskDefinitions -Name MyTask).Parameters
```

**See also:** [Invoke-StartupTasks](#invoke-startuptasks), [Invoke-StartupTask](#invoke-startuptask), [Set-StartupTasks](bootstrap.md#set-startuptasks), [Test-StartupCondition](#test-startupcondition), [Get-StartupTaskDefinitions configuration guide](../configuration/guides/workflow/Get-StartupTaskDefinitions.md)

## [Get-SwaggerCloseTitlePatterns](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-SwaggerCloseTitlePatterns.ps1)

- **Description:** Returns the Swagger-specific browser tab title patterns to close for a project. Maps the project name to its entry in the `BrowserGroups` `Swagger` group (case-insensitive match on the entry's `Name`) and returns the regex patterns `Close-Project` hands to `Close-BrowserTabsByPattern`. A project with no `Swagger` entry (or a setup with no `Swagger` group at all) returns nothing, so Swagger closing is inert without Swagger configuration.
- **Parameters:** -Project
- **Usage:** `Get-SwaggerCloseTitlePatterns -Project "MyProject"`, `$patterns += @(Get-SwaggerCloseTitlePatterns -Project "MyProject")`

The returned set depends on the entry's URLs: a matched entry always contributes `(?i)swagger ui` (the title the rendered Swagger page carries when the backend is up), and any `localhost`/`127.0.0.1` URL additionally contributes `(?i)problem loading page` (what a failed load renders when the backend is down). This is the Swagger-closing logic that previously lived inline inside `Close-Project`, extracted so that function stays thin and the patterns can be reused. Wrap the call in `@(...)` when appending - an empty result is `AutomationNull`, which would otherwise vanish rather than append nothing.

| Parameter  | Description                                            |
| ---------- | ------------------------------------------------------ |
| `-Project` | Project name to map to a `Swagger` entry. Mandatory.   |

```powershell
# Append a project's Swagger close patterns to an existing pattern list
$patterns = @("(?i)$([regex]::Escape($projectName))")
$patterns += @(Get-SwaggerCloseTitlePatterns -Project $projectName)
```

**See also:** [Close-Project](#close-project), [Close-BrowserTabsByPattern](#close-browsertabsbypattern), [Open-ProjectSwagger](#open-projectswagger)

## [Get-WorkspaceBenchmark](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceBenchmark.ps1)

- **Description:** Reads the workspace benchmark back. [Write-WorkspaceBenchmark](#write-workspacebenchmark) appends one row per workspace open to `WorkspaceBenchmark.csv` (resolved by [Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath)); this returns those rows as objects with typed numbers, oldest first: the total, the seconds the launch actions took, the seconds `Set-WorkspaceWindowLayout` spent in each phase (`Preamble`, `Desktops`, `FancyZones`, `Wait`, `Normalize`, `Position`, `Snap`, `Verify`, `Retry`, `Save`), the attempt count and the outcome. This is what a change to the open flow is judged by - run the same workspace a few times before and after, compare the phase columns, and read `Attempts` and `Outcome` first, because a saving that arrives with retries is not a saving. `-Workspace` keeps one or more workspaces, `-Last` bounds the result to the most recent N runs after filtering (10 by default, 0 for all), and `-Summary` aggregates instead: per workspace and mode, the number of runs, average/min/max total, the averages of the `Actions`, `FancyZones`, `Wait`, `Position`, `Snap`, `Verify` and `Other` seconds, the retries, the runs that ended neither `Applied` nor `NoLayout` (`NotApplied`), and the last run's timestamp. The rows have more columns than PowerShell shows as a table by default, so pipe them to `Format-Table` - or pass `-Formatted`, which renders the standard columns (`Timestamp`, `Attempts`, `Outcome`, `TotalSeconds`, `ActionsSeconds`, `FancyZonesSeconds`, `WaitSeconds`, `PositionSeconds`, `SnapSeconds`) as an auto-sized table, and the summary table when combined with `-Summary`; that is the view [Open-Workspace](#open-workspace) shows at the end of an open when `WorkspaceBenchmark.Display` is `Table`. The opens [Measure-WorkspaceOpen](#measure-workspaceopen) runs land in the same file, stamped `Measure-WorkspaceOpen <session>` in the `Source` column; they are the experiment's, not your day's, so they are left out by default - `-IncludeMeasured` keeps them and `-Source` keeps only the rows of the given source(s). Warns and returns nothing when no run has been recorded yet.
- **Parameters:** -Workspace, -Last, -Source, -IncludeMeasured, -Summary, -Formatted, -BenchmarkPath
- **Usage:** `Get-WorkspaceBenchmark -Workspace MyWorkspace -Formatted`, `Get-WorkspaceBenchmark | Format-Table -AutoSize`, `Get-WorkspaceBenchmark -Workspace MyWorkspace -Last 20 | Format-Table Timestamp, Attempts, TotalSeconds, FancyZonesSeconds, WaitSeconds, SnapSeconds`, `Get-WorkspaceBenchmark -Summary -Formatted`

| Parameter        | Description                                                                                                                             |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| `-Workspace`     | One or more workspace names to keep. Omit for every workspace.                                                                          |
| `-Last`          | Number of most recent runs to return, after filtering. `10` by default; `0` for all.                                                    |
| `-Source`        | Keep only the rows whose `Source` is one of these (a `Measure-WorkspaceOpen` session tag, for instance). Implies `-IncludeMeasured`.    |
| `-IncludeMeasured` | Also return the rows `Measure-WorkspaceOpen` recorded, which are left out by default.                                                 |
| `-Summary`       | Aggregate per workspace and mode instead of returning the raw rows.                                                                     |
| `-Formatted`     | Render a table instead of returning objects: the standard nine columns for rows, every column for `-Summary`, both auto-sized.          |
| `-BenchmarkPath` | Read a different benchmark file. Defaults to `Get-WorkspaceBenchmarkPath`.                                                             |

```powershell
# The last ten opens of one workspace as a table - what Open-Workspace shows after an open
Get-WorkspaceBenchmark -Workspace MyWorkspace -Formatted

# The last ten opens, one row each
Get-WorkspaceBenchmark | Format-Table -AutoSize

# Before/after comparison for one workspace
Get-WorkspaceBenchmark -Workspace MyWorkspace -Last 20 |
    Format-Table Timestamp, Attempts, TotalSeconds, ActionsSeconds, FancyZonesSeconds, WaitSeconds, PositionSeconds, SnapSeconds

# Averages per workspace and mode
Get-WorkspaceBenchmark -Summary | Format-Table -AutoSize
```

**See also:** [Write-WorkspaceBenchmark](#write-workspacebenchmark), [Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath), [Get-WorkspaceLayoutTimings](window.md#get-workspacelayouttimings), [Open-Workspace](#open-workspace)

## [Get-WorkspaceBenchmarkPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceBenchmarkPath.ps1)

- **Description:** Resolves the path of the workspace benchmark file - `WorkspaceBenchmark.csv` in the Logging module's `Logs` folder (`Get-LogPath -Directory`, which honours the `Logging.FileLogging.Directory` override) - so [Write-WorkspaceBenchmark](#write-workspacebenchmark) and [Get-WorkspaceBenchmark](#get-workspacebenchmark) can never disagree about where the rows live. Falls back to the Workflow module's `State` folder, beside the open-workspace tracker, when the Logging module is not loaded. Both locations are git-ignored: the rows are per-machine measurements with no meaning anywhere else. The file may not exist yet; nothing here creates it.
- **Usage:** `Get-WorkspaceBenchmarkPath`, `Import-Csv (Get-WorkspaceBenchmarkPath)`

**See also:** [Get-WorkspaceBenchmark](#get-workspacebenchmark), [Write-WorkspaceBenchmark](#write-workspacebenchmark), [Get-WorkspaceStatePath](#get-workspacestatepath), [Get-LogPath](logging.md#get-logpath)

## [Get-WorkspaceOpenDelta](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceOpenDelta.ps1)

- **Description:** The ownership rule for [Close-Workspace](#close-workspace), in one place. Given the window handles and the Windows Terminal tab snapshot taken *before* an `Open-Workspace` invocation ran its actions, this enumerates what exists now and returns the difference as a single tracker entry.
- **Parameters:** -Workspace, -ExistingWindowHandles, -ExistingTerminalTabs, -PreCapturedTerminalTabs, -DesktopOffset, -Alongside, -AdoptUnclaimed, -ProtectedWindowHandles, -ShellWindowHandle, -PreviousEntry
- **Usage:** `Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles $before -ExistingTerminalTabs $tabsBefore`

**Windows** are differenced by handle. Anything on screen whose handle was not there before belongs to this open; anything that was already there does not - which is exactly what keeps a single-instance application out of a later workspace's entry. The process id, process name and window title are recorded alongside the handle, because handles are the only unambiguous key while a window lives but Electron applications recreate their window (new handle, same process) and a restarted application keeps neither; the extra fields let `Close-Workspace` re-resolve a record whose handle has gone stale.

Which virtual desktops the workspace occupies is deliberately **not** recorded. Desktop indexes shift whenever a desktop to their left is removed, so a stored index goes stale and acting on a stale one would reach onto another workspace's desktop; `Close-Workspace` derives the set live from where the entry's windows actually are instead.

**Terminal tabs** cannot be differenced by handle - they are not top-level windows - so they are differenced per Windows Terminal window by title, and **by count rather than by set membership**. A second tab titled `MyProject.Api` opened next to an existing one is a new tab even though the title was already present; set subtraction would miss it and leave it running. The current tab strip normally arrives ready-made in `-PreCapturedTerminalTabs`: `Open-Workspace` takes that snapshot while the terminal is still on the visible desktop, right before its layout action parks it on one of the workspace's own desktops. Reading it *here* is the expensive path, because this runs at the **end** of an open and Windows Terminal exposes no tab strip while its desktop is off screen - so the fallback read uses [Get-TerminalTabSnapshot](helper.md#get-terminaltabsnapshot) `-EnsureVisible` and pays a desktop round trip, which the user sees as the view jumping to the terminal and back *after* the workspace's final [Focus-VirtualDesktop](window.md#focus-virtualdesktop) landing. A supplied but **empty** map is honoured rather than re-read: it means the caller looked and found no readable terminal.

`-AdoptUnclaimed` also claims what was already on screen, which is what makes an already-running application closable at all (see [Close-Workspace](#close-workspace) for why that matters). Adoption reaches only for what `Universal.VisibleWindowExclusions` does not name and for none of the shell hosts `Get-ShellProcessName` lists (`explorer`, the Start menu, Search, the notification host), and it never overrides the diff: a window this open genuinely created is always recorded. Use it for the **first** workspace of a plain run only - never for `-Alongside`, which would steal another workspace's windows, and never twice in one run, because both entries would then claim the same windows and each would protect them from the other's teardown. `-ProtectedWindowHandles` bounds adoption once more: the handles of alongside workspaces a plain open preserves (from [Get-WorkspaceOpenProtection](#get-workspaceopenprotection)) are never adopted - neither the windows nor, for a protected terminal window, its tabs - or closing this workspace would take the preserved one's windows down with it.

Returns one ordered entry: `Workspace`, `Alongside`, `DesktopOffset`, `OpenedUtc` (round-trippable `o` format), `ShellPid`, `ShellWindow` (the terminal window the open was typed in, `0` when not known), `Windows`, `TerminalTabs`.

| Parameter                | Type      | Default | Description                                                                                                          |
| ------------------------ | --------- | ------- | -------------------------------------------------------------------------------------------------------------------- |
| `-Workspace`             | string    | -       | Name of the workspace this entry belongs to. Mandatory.                                                               |
| `-ExistingWindowHandles` | object    | -       | Handles that existed before the open. Accepts a `HashSet[IntPtr]`, raw handle values, or window objects exposing `.Handle`. |
| `-ExistingTerminalTabs`  | hashtable | -       | The pre-open `Get-TerminalTabSnapshot` (window handle -> tab titles). Omit and every tab on screen counts as new.       |
| `-PreCapturedTerminalTabs` | hashtable | -     | The matching **after** snapshot, taken by the caller while the terminal was still on screen. Supply it and no tab strip is read here (and no desktop is switched); omit it for the `-EnsureVisible` read. |
| `-DesktopOffset`         | int       | `0`     | Desktop offset the open used (`0` normally, `+N` for `-Alongside`). Recorded for context.                              |
| `-Alongside`             | switch    | off     | Records that the workspace was opened alongside existing desktops.                                                     |
| `-AdoptUnclaimed`        | switch    | off     | Also claim what was already on screen, minus `Universal.VisibleWindowExclusions` and the `Get-ShellProcessName` shell hosts. First workspace of a plain run only.  |
| `-ProtectedWindowHandles` | object   | -       | Live handles of preserved alongside workspaces (same accepted shapes as `-ExistingWindowHandles`). Adoption never claims them, tabs included; diff-created windows are always recorded regardless. |
| `-ShellWindowHandle`     | int64     | `0`     | Handle of the terminal window the open was typed in. Recorded as `ShellWindow`, which lets `Close-Workspace` close that shell's tab when it is the last one left there. |
| `-PreviousEntry`         | object[]  | -       | The entries this workspace had before a plain open of it. Their terminal tabs and windows that are still open are carried over. |

```powershell
# What did this open actually produce?
$entry = Get-WorkspaceOpenDelta -Workspace 'Server' -ExistingWindowHandles $before -ExistingTerminalTabs $tabsBefore
"$(@($entry.Windows).Count) window(s), $(@($entry.TerminalTabs).Count) tab(s)"
```

**See also:** [Save-WorkspaceState](#save-workspacestate), [Close-Workspace](#close-workspace), [Get-WorkspaceOpenProtection](#get-workspaceopenprotection), [Get-TerminalTabSnapshot](helper.md#get-terminaltabsnapshot)

## [Get-WorkspaceOpenMeasurement](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceOpenMeasurement.ps1)

- **Description:** Replays the summary table of a [Measure-WorkspaceOpen](#measure-workspaceopen) session. The experiment prints its table once, at the end of a run that took ten minutes or more, and when the scrollback is gone the table is gone with it; this rebuilds it from `WorkspaceOpenMeasurements.csv` ([Get-WorkspaceOpenMeasurementPath](#get-workspaceopenmeasurementpath)) with the same arithmetic ([ConvertTo-WorkspaceOpenSummary](#convertto-workspaceopensummary)), so the replayed table says exactly what the live run said - one row per variant with runs, `Clean`, `Retries`, `NotApplied`, the medians and `Effect`/`Spread`/`Verdict` against the reference. Without `-Session` the most recent session is summarized; `-ListSessions` returns one row per recorded session (id, workspace, project, when it started, opens, measured opens, variants) so an older id can be found; `-Formatted` renders an auto-sized table; `-PassThru` returns one object with `Session`, `Summary` and `Runs` (the typed per-run rows). Warns and returns nothing when no experiment has been recorded yet.
- **Parameters:** -Session, -ListSessions, -Reference, -Formatted, -PassThru, -ResultPath
- **Usage:** `Get-WorkspaceOpenMeasurement -Formatted`, `Get-WorkspaceOpenMeasurement -ListSessions -Formatted`, `Get-WorkspaceOpenMeasurement -Session 20260907-135804 -Formatted`, `(Get-WorkspaceOpenMeasurement -PassThru).Runs`

| Parameter       | Description                                                                                                   |
| --------------- | ------------------------------------------------------------------------------------------------------------- |
| `-Session`      | The session id to summarize (the `yyyyMMdd-HHmmss` stamp the experiment printed). The most recent by default. |
| `-ListSessions` | One row per recorded session instead of a summary.                                                            |
| `-Reference`    | The variant the others are compared with. The first variant that ran by default.                              |
| `-Formatted`    | Render an auto-sized table instead of returning objects.                                                      |
| `-PassThru`     | Return one object with `Session`, `Summary` and `Runs`. Ignored with `-Formatted` or `-ListSessions`.          |
| `-ResultPath`   | Read a different file. Defaults to `Get-WorkspaceOpenMeasurementPath`.                                        |

```powershell
# The table of the most recent experiment
Get-WorkspaceOpenMeasurement -Formatted

# Which experiments have been recorded, then one of them
Get-WorkspaceOpenMeasurement -ListSessions -Formatted
Get-WorkspaceOpenMeasurement -Session 20260907-135804 -Formatted

# The per-run rows of the latest session, for your own analysis
(Get-WorkspaceOpenMeasurement -PassThru).Runs | Format-Table Variant, Round, Outcome, Attempts, TotalSeconds
```

**See also:** [Measure-WorkspaceOpen](#measure-workspaceopen), [Read-WorkspaceOpenMeasurement](#read-workspaceopenmeasurement), [ConvertTo-WorkspaceOpenSummary](#convertto-workspaceopensummary), [Get-WorkspaceOpenMeasurementPath](#get-workspaceopenmeasurementpath)

## [Get-WorkspaceOpenMeasurementPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceOpenMeasurementPath.ps1)

- **Description:** Resolves the path of the experiment result file - `WorkspaceOpenMeasurements.csv` in the same folder as `WorkspaceBenchmark.csv` ([Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath): the Logging module's `Logs` folder, or the Workflow module's `State` folder when Logging is not loaded) - so [Measure-WorkspaceOpen](#measure-workspaceopen) and [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement) can never disagree about where the rows live. Both locations are git-ignored: the rows are per-machine measurements. The file may not exist yet; nothing here creates it.
- **Usage:** `Get-WorkspaceOpenMeasurementPath`, `Import-Csv (Get-WorkspaceOpenMeasurementPath)`

**See also:** [Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath), [Measure-WorkspaceOpen](#measure-workspaceopen), [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement)

## [Get-WorkspaceOpenProtection](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceOpenProtection.ps1)

- **Description:** Resolves what a plain workspace open must leave alone: tracked `-Alongside` workspaces that still have at least one live window. Returns their tracker entries verbatim plus a `HashSet[IntPtr]` of the live window handles they own, or `$null` when there is nothing to preserve. This is what makes a plain rerun of workspace A stop destroying a workspace B that is open alongside it. The alongside instance of a workspace named in `-Opening` is never preserved: a plain open of that workspace adopts and re-lays it out instead of launching a second copy beside it.
- **Parameters:** -Opening, -StatePath
- **Usage:** `Get-WorkspaceOpenProtection -Opening 'Server'`, `Get-WorkspaceOpenProtection -StatePath $trackerPath`

Without protection a plain rerun destroyed a live alongside workspace three ways at once: the virtual-desktop resize shrank the count back to the plain layout's requirement and removed exactly the alongside desktops (with their FancyZones grids), the plain layout pass matched and moved the alongside windows (layout entries match by process/title, and `Browser` matches any browser window), and the plain tracker/CurrentLayout writes replaced both files wholesale - wiping the alongside entry (making it unclosable) and its zone-pinning section.

The protection set is derived the same way [Close-Workspace](#close-workspace) derives what a teardown must spare: from the tracker [Save-WorkspaceState](#save-workspacestate) wrote, never from configuration. Every tracked entry with `Alongside = $true` is checked against the live windows; an entry with at least one live window is **preserved** - its tracker entry travels forward verbatim (dead records included, the same staleness `Close-Workspace` tolerates) and its resolved handles become untouchable for the whole open. Records are resolved with `Close-Workspace`'s ladder, [Resolve-TrackedWorkspaceWindow](#resolve-trackedworkspacewindow): live handle first, then same `ProcessId` + `ProcessName` when that process has exactly one live window (Electron applications recreate their window without restarting), then same `ProcessName` + exact `Title` (the application restarted outright) - the third step sharing that function's accepted false-positive risk, since two workspaces routinely hold identically titled windows. Windows Terminal records resolve by handle only: all terminal windows share one process and a generic title, so a dead alongside terminal record used to re-resolve onto the plain session's own terminal, protect it, and leave the plain layout reporting it as "Window not found". Plain entries are never preserved: a plain rerun replaces the plain session by design. Nor is the alongside entry of a workspace this open is itself opening (`-Opening`, matched case-insensitively): `Open-Workspace Server` after `Open-Workspace Server -Alongside` is a re-layout of the same workspace, and protecting its own instance would hide its windows from every "already open" check, launch duplicates of all of them, and carry forward a tracker entry describing windows the plain session now owns. The common case - no alongside workspace tracked - pays one file parse and short-circuits to `$null` before any window enumeration.

Consumed by [Open-Workspace](#open-workspace), which resolves it once per plain run (before any action can spawn a process) and threads the handle set to every action that declares `-ProtectedWindowHandles` and the entries into the tracker write. [Set-WorkspaceWindowLayout](window.md#set-workspacewindowlayout) also self-derives the set on a standalone plain call when this function is available.

| Parameter    | Description                                                                                  |
| ------------ | ---------------------------------------------------------------------------------------------- |
| `-Opening`   | Names of the workspaces the plain open is opening. Their own alongside entries are adopted, not preserved. |
| `-StatePath` | Full path to the tracker file. Defaults to [Get-WorkspaceStatePath](#get-workspacestatepath). Mainly a test seam. |

```powershell
# What would a plain open preserve right now?
$protection = Get-WorkspaceOpenProtection
if ($protection) {
    "preserving $(@($protection.Entries).Count) alongside workspace(s), $($protection.WindowHandles.Count) window(s)"
}
```

**See also:** [Open-Workspace](#open-workspace), [Close-Workspace](#close-workspace), [Save-WorkspaceState](#save-workspacestate), [Get-WorkspaceOpenDelta](#get-workspaceopendelta), [Set-WorkspaceWindowLayout](window.md#set-workspacewindowlayout)

## [Get-WorkspaceState](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceState.ps1)

- **Description:** Reads the open-workspace tracker written by [Save-WorkspaceState](#save-workspacestate), parsing it with the same `Import-PowerShellDataFile` used for layout and configuration `.psd1` files. This tracker is the **only** input to a [Close-Workspace](#close-workspace) teardown.
- **Parameters:** -Workspace, -StatePath
- **Usage:** `Get-WorkspaceState`, `Get-WorkspaceState -Workspace Server`

Each entry describes one `Open-Workspace` invocation. A plain open replaces the file (it resets the virtual desktops, so nothing earlier survives it); every `-Alongside` open appends, so the same workspace name can legitimately appear more than once - those are separate instances with separate windows, and entries keep their recorded order so the oldest open for a name comes first.

Reading never throws. A missing file returns `$null`, and so does an unparseable one, so callers can treat "no tracker" as a single case. A file that parses but holds no entries returns an object with an **empty** `Entries` array instead: "the tracker exists and nothing is open" is a different answer from "there is no tracker", and `Close-Workspace` reports them differently. Returns a `PSCustomObject` with `Path` and `Entries`.

| Parameter    | Description                                                                                                        |
| ------------ | ------------------------------------------------------------------------------------------------------------------ |
| `-Workspace` | Optional. Return only the entries for these workspace names (case-insensitive).                                     |
| `-StatePath` | Full path to the state file. Defaults to [Get-WorkspaceStatePath](#get-workspacestatepath).                          |

```powershell
# Is anything tracked as open?
$state = Get-WorkspaceState
if (-not $state) { "nothing has been opened since the tracker was last cleared" }
elseif (@($state.Entries).Count -eq 0) { "the tracker exists, but nothing is open" }

# Every tracked instance of one workspace, oldest first
(Get-WorkspaceState -Workspace Server).Entries | Format-Table Workspace, Alongside, DesktopOffset, OpenedUtc
```

**See also:** [Save-WorkspaceState](#save-workspacestate), [Get-WorkspaceStatePath](#get-workspacestatepath), [Close-Workspace](#close-workspace)

## [Get-WorkspaceStatePath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Get-WorkspaceStatePath.ps1)

- **Description:** Resolves the path of the open-workspace tracker file - `Workflow\State\OpenWorkspaces.txt` inside the repository this function was loaded from - so neither the writer nor the reader has to know the folder depth and the two can never disagree. Resolved through `Get-RepositoryPath` rather than by counting parent folders.
- **Parameters:** -StartPath
- **Usage:** `Get-WorkspaceStatePath`, `Get-Content (Get-WorkspaceStatePath)`

The `State` folder is git-ignored with a `.gitkeep`, following `Logging\Logs` and `Window\Layouts\CurrentLayout.txt`: it is per-machine runtime state describing which windows are open *right now*, which is meaningless on any other machine and in any later session. Deleting the file is safe - `Close-Workspace` then reports that nothing is tracked rather than guessing. Like `Save-CurrentLayout`'s snapshot the file is named `.txt`, not `.psd1`, even though its contents are a PowerShell data file: nothing should mistake per-machine runtime state for a module manifest or a configuration file that belongs under version control. The file itself may not exist yet.

| Parameter     | Description                                                                                                    |
| ------------- | -------------------------------------------------------------------------------------------------------------- |
| `-StartPath`  | Directory to anchor the repository search on. Defaults to this function's own location.                         |

```powershell
# Show the raw tracker contents
Get-Content (Get-WorkspaceStatePath)
```

**See also:** [Get-WorkspaceState](#get-workspacestate), [Save-WorkspaceState](#save-workspacestate), [Get-RepositoryPath](helper.md#get-repositorypath)

## [Invoke-StartupTask](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Invoke-StartupTask.ps1)

- **Description:** Runs one startup task: any command, with conditions, a frequency, a window and an elevation. It is the generic runner behind startup tasks - every option of a `Startup.Tasks` entry is a parameter here, so an entry is exactly a set of parameters for this function and the same call works by hand. Called with a `-Name` and no `-Command` it runs the configured task of that name ([Get-StartupTaskDefinitions](#get-startuptaskdefinitions)) in the current shell: parameters given on the command line win over the entry's, the entry's `Window`, `KeepOpen` and `Parallel` are left out (a task typed at a prompt runs in that shell unless `-Window` says otherwise), and a name that is not configured, or whose entry is not valid, is `Failed`. First come the gates: a task with `-Enabled:$false` is `Disabled`, one whose `-Machine` scope ([Test-MachineTypeScope](bootstrap.md#test-machinetypescope)) or `-Hostname` list does not cover this machine is `OutOfScope`, and one whose `-Frequency` says it already ran is `NotDue` ([Test-StartupTaskDue](#test-startuptaskdue)); `-Force` passes the Enabled and frequency gates, never the scope. Then where it runs: `-Window Current` (default) runs the task in this shell, while `Tab` or `Hidden` starts a shell for it ([Start-StartupTaskShell](#start-startuptaskshell)), which runs this function again inline, and waits for its result up to `-Timeout` seconds ([Wait-StartupTaskResult](#wait-startuptaskresult)) - or, with `-Parallel`, returns at once with the status `Started`. The inline run takes the task's lock (`Logs\.startup-task-<Name>.lock`, held open for the whole run, so the same task never runs twice at once whichever trigger or shell asks: the loser is `AlreadyRunning`, and a lock left by a shell that died mid-run is cleared), checks the frequency again under it, waits for every `-Requires` condition ([Test-StartupCondition](#test-startupcondition); one that is not met in time makes the task `Skipped`, with a warning) and runs `-Command`. With `-NoConditionWait` each condition is tested once and a task whose condition is not met is skipped without a word - what a newly opened terminal does, so a shell opened offline is never held up. The command runs as typed at a prompt, so aliases and functions work; it has `Failed` when it throws, errors it only writes do not count, and its `$LASTEXITCODE` never leaks into the calling shell. Without a `-Command` the task only passes its gates and conditions - in a tab, that is a plain terminal. Only a run that `Succeeded` writes the stamp (`Logs\.startup-task-<Name>.stamp`) the frequency is measured from, so a failed or skipped task is due again at the next trigger; a task that closes its own shell counts as finished (`Ended`) and its stamp is written by the waiting side. With `-Elevation None` (default) the task runs unelevated, and a command that asks for Administrator privileges through [Test-AdminPrivileges](helper.md#test-adminprivileges) fails at once with a message naming this option, instead of showing a question nobody is there to answer. `Relaunch` lets that request through: the task starts again in an Administrator tab (Windows asks for consent) and this run ends as `HandedOff`. `Prompt` starts the task's shell elevated from the beginning, with one consent dialog, and tracks it like any other; a `Current` run that needs it moves to a tab. `Silent` is `Prompt` without the dialog, and only when [Set-StartupTasks](bootstrap.md#set-startuptasks) registered the task's own elevated scheduled task - started any other way it asks like `Prompt`. `-WhatIf` is the rehearsal: once the gates are passed it runs nothing and returns `WouldRun`, the reason naming the conditions the task would have to wait for. Returns one object with `Name`, `Status`, `Reason`, `Trigger`, `Window`, `Duration` and `ResultFile`.
- **Parameters:** -Name, -Command, -Trigger (Manual, SignIn, Unlock, Wake, TerminalOpen), -Machine, -Hostname, -Requires, -ConditionDefinitions, -NoConditionWait, -Window (Current, Tab, Hidden), -KeepOpen (OnFailure, Always, Never), -Parallel, -Frequency (EveryTime, OncePerBoot, OncePerDay, Interval), -DayStartHour, -IntervalHours, -Elevation (None, Relaunch, Prompt, Silent), -Timeout, -Enabled, -Force, -ResultFile, -WhatIf
- **Usage:** `Invoke-StartupTask -Name MyTask -Command "Open-Workspace MyWorkspace" -Requires MyVpn -Window Tab`, `Invoke-StartupTask MyTask`, `Invoke-StartupTask MyTask -Force`, `Invoke-StartupTask -Name MyTask -Command "Clear-MyCache" -Window Hidden -Frequency Interval -IntervalHours 4 -WhatIf`

**Statuses.** `Status` is one of:

| Status           | Meaning                                                                                                                                                        | Stamp written |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| `Succeeded`      | The command ran and did not throw (or the task has no command and passed its gates and conditions).                                                             | Yes           |
| `Failed`         | The command threw, was stopped before it finished, the task's shell could not be started, its lock could not be taken, or the configured task is missing or not valid. | No            |
| `Skipped`        | A `-Requires` condition was not met in time (or, with `-NoConditionWait`, is not met right now).                                                                | No            |
| `TimedOut`       | A `Tab` or `Hidden` run reported no result within `-Timeout` seconds. The task is left running and may still finish and write its own stamp.                    | No            |
| `Ended`          | The task's shell closed before it reported a result - a task that closes its own tab. Counts as finished.                                                       | Yes           |
| `Started`        | `-Parallel`: the shell was started and nobody waited. `Invoke-StartupTasks` collects the result at the end of its run.                                          | By the task   |
| `HandedOff`      | `-Elevation Relaunch`: the command asked for Administrator privileges and was started again in an Administrator tab.                                            | By that tab   |
| `NotDue`         | The frequency says the task already ran.                                                                                                                       | No            |
| `OutOfScope`     | `-Machine` or `-Hostname` does not cover this machine.                                                                                                         | No            |
| `Disabled`       | `-Enabled:$false`.                                                                                                                                             | No            |
| `AlreadyRunning` | Another shell holds the task's lock.                                                                                                                           | No            |
| `WouldRun`       | `-WhatIf`: the task would run now. `Reason` lists the conditions it would wait for.                                                                            | No            |

**Elevation and the calling shell.** [Test-AdminPrivileges](helper.md#test-adminprivileges) stops the pipeline it was called from, as it always does, whether it refuses (`None`) or relaunches (`Relaunch`). The task's result file, stamp and lock are settled first, but an inline run then returns nothing and whatever called it stops with it. A task in its own tab or hidden shell is unaffected: only that shell stops, and the result file tells the waiting side. While the command runs, the task is described in `$global:WinuXStartupTask` (`Name`, `Elevation` and, for `Relaunch`, `RelaunchCommand` - the self-contained, forced call built by [New-StartupTaskShellCommand](#new-startuptaskshellcommand) that the Administrator tab runs); that variable is what tells `Test-AdminPrivileges` it is inside a startup task. `Prompt` and `Silent` need no new shell when the calling shell is elevated already.

**Files.** All three live in the Logs folder ([Get-LogPath](logging.md#get-logpath) `-Directory`): `.startup-task-<Name>.stamp` (the last success), `.startup-task-<Name>.lock` (held while the task runs) and `.startup-task-<Name>.result` (what a `Tab` or `Hidden` run reports to the shell that waits for it).

| Parameter               | Type          | Default              | Description                                                                                                         |
| ----------------------- | ------------- | -------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `-Name`                 | `string`      | required             | The task's name: letters, digits, `-` and `_`. Names its stamp, lock and result files. Positional.                    |
| `-Command`              | `string`      | -                    | The command line to run. Not passed at all: the configured task of that name supplies it. Positional.                |
| `-Trigger`              | `string`      | `Manual`             | What caused this run: `Manual`, `SignIn`, `Unlock`, `Wake` or `TerminalOpen`. Reported in the result.                |
| `-Machine`              | `string`      | -                    | Machine scope (`"PC/Laptop"`) the task is limited to.                                                               |
| `-Hostname`             | `string[]`    | -                    | Computer names the task is limited to.                                                                              |
| `-Requires`             | `string[]`    | -                    | Names of the conditions to wait for before the command runs.                                                        |
| `-ConditionDefinitions` | `IDictionary` | `Startup.Conditions` | The conditions `-Requires` names: name => `@{ Test; Timeout; Interval }`.                                           |
| `-NoConditionWait`      | `switch`      | off                  | Test each condition once instead of waiting for it, and skip quietly when one is not met.                           |
| `-Window`               | `string`      | `Current`            | `Current`, `Tab` or `Hidden`.                                                                                       |
| `-KeepOpen`             | `string`      | `OnFailure`          | `OnFailure`, `Always` or `Never`: whether a tab stays open when the task is over.                                   |
| `-Parallel`             | `switch`      | off                  | With `Tab` or `Hidden`: return as soon as the shell is started.                                                     |
| `-Frequency`            | `string`      | `EveryTime`          | `EveryTime`, `OncePerBoot`, `OncePerDay` or `Interval`.                                                             |
| `-DayStartHour`         | `int`         | `6`                  | The hour (0-23) a new day starts, for `OncePerDay`.                                                                 |
| `-IntervalHours`        | `double`      | `24`                 | Minimum hours between two successful runs, for `Interval`.                                                          |
| `-Elevation`            | `string`      | `None`               | `None`, `Relaunch`, `Prompt` or `Silent`.                                                                           |
| `-Timeout`              | `double`      | `600`                | Seconds to wait for a `Tab` or `Hidden` run; `0` waits without limit. The task itself is never stopped.             |
| `-Enabled`              | `bool`        | `$true`              | `$false` parks the task.                                                                                            |
| `-Force`                | `switch`      | off                  | Run even when the task is disabled or not due. |
| `-ResultFile`           | `string`      | -                    | Where an inline run reports to the shell that started it. Handed to the task's shell by this function; not set by hand. |

```powershell
# Open a tab, wait there for MyVpn, open the workspace and close the tab
Invoke-StartupTask -Name MyTask -Command "Open-Workspace MyWorkspace" -Requires MyVpn -Window Tab

# Run the configured task MyTask here and now, whatever its frequency says
Invoke-StartupTask MyTask -Force

# Would it run now? Runs nothing
Invoke-StartupTask -Name MyTask -Command "Clear-MyCache" -Window Hidden -Frequency Interval -IntervalHours 4 -WhatIf

# When did MyTask last succeed?
Get-Item (Join-Path (Get-LogPath -Directory) ".startup-task-MyTask.stamp") -Force | Select-Object LastWriteTime
```

**See also:** [Invoke-StartupTasks](#invoke-startuptasks), [Get-StartupTaskDefinitions](#get-startuptaskdefinitions), [Test-StartupTaskDue](#test-startuptaskdue), [Test-StartupCondition](#test-startupcondition), [Start-StartupTaskShell](#start-startuptaskshell), [Wait-StartupTaskResult](#wait-startuptaskresult), [Set-StartupTasks](bootstrap.md#set-startuptasks), [Test-AdminPrivileges](helper.md#test-adminprivileges), [Invoke-StartupTask configuration guide](../configuration/guides/workflow/Invoke-StartupTask.md)

## [Invoke-StartupTaskPromptCheck](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Invoke-StartupTaskPromptCheck.ps1)

- **Description:** The prompt function [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck) installs: the original prompt, plus the once-a-day startup tasks when a new day starts. Runs the original prompt first - as its very first statement, so the original still sees the last command's `$?` (the Oh My Posh error indicator) - and keeps its text. Once the next day boundary recorded in `$global:WinuXStartupTaskPrompt` has passed, it runs [Invoke-StartupTasks](#invoke-startuptasks) `-Trigger TerminalOpen` - each task checks its stamp and its lock itself, so a shell that loses the race to another one prints nothing - puts `$LASTEXITCODE` back so nothing a task ran shows up as the exit code of your last command, and has `Register-StartupTaskPromptCheck` move the boundary on. The boundary is pushed a day ahead before the tasks run, so a run that throws is not tried again at every prompt. The tasks print before the prompt text is returned, so the prompt is drawn below them. Never throws: a failure is swallowed and the prompt text is still returned; without a recorded original it returns PowerShell's default prompt text.
- **Usage:** `Invoke-StartupTaskPromptCheck` - not called by hand; it is the body of the wrapped `prompt` function.

**See also:** [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck), [Invoke-StartupTasks](#invoke-startuptasks)

## [Invoke-StartupTasks](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Invoke-StartupTasks.ps1)

- **Description:** Runs the configured startup tasks of one trigger: sign-in, unlock, wake or a newly opened terminal. It is the runner Windows and the profile call: it reads `Startup.Tasks` ([Get-StartupTaskDefinitions](#get-startuptaskdefinitions)), takes the tasks that have `-Trigger`, in the order they are written, and hands each to [Invoke-StartupTask](#invoke-startuptask) with the entry's own options - so the gates (enabled, machine and hostname scope, frequency), the conditions, the lock and the stamp written only after a success are that function's. The list is read at every run, so an edited configuration takes effect at the next trigger with nothing to register again. `SignIn`, `Unlock` and `Wake` are started by the scheduled tasks [Set-StartupTasks](bootstrap.md#set-startuptasks) registers, in a shell with no window: each task runs in its own tab or hidden shell (`Window`), the runner waits for a task before it starts the next (up to the task's `Timeout`), except one marked `Parallel`, which is started and collected at the end, and one task failing never stops the next. `TerminalOpen` is started by the profile (startup stage `StartupTasks`) once the first prompt is drawn: every task runs inline, in that shell, whatever its `Window` says, and prints under the prompt; `-RedrawPrompt` draws the prompt again below the output when anything ran ([Restore-ShellPrompt](helper.md#restore-shellprompt)). There a condition is tested once, never waited for: a task whose condition is not met is skipped silently and, having written no stamp, is due again in the next shell. Nothing runs in a shell that itself belongs to a startup task. A task with `Elevation = "Silent"` is not run from here on `SignIn`, `Unlock` or `Wake` - its own elevated scheduled task does that - and is listed as `Delegated`, or as `Failed` when that scheduled task is missing (run `Set-StartupTasks`). A task that is not valid is reported at every run, whichever trigger it names, and never started. After a `SignIn`, `Unlock` or `Wake` run in which a task failed, was skipped for a condition or timed out, one terminal tab opens with the list, unless `Startup.FailureReport` is `"None"`; every line is also in the session log ([Get-LogPath](logging.md#get-logpath)). `-WhatIf` is the rehearsal: it runs nothing and returns, per task, what would happen now - `WouldRun` (with the conditions it would wait for), `NotDue`, `OutOfScope` or `Disabled` - which is the way to try a trigger without signing out. Returns nothing, or with `-PassThru` (and always with `-WhatIf`) one result object per task: `Name`, `Status`, `Reason`, `Trigger`, `Window`, `Duration`, `ResultFile`.
- **Parameters:** -Trigger (SignIn, Unlock, Wake, TerminalOpen), -Name, -RedrawPrompt, -PassThru, -WhatIf
- **Usage:** `Invoke-StartupTasks -Trigger SignIn -WhatIf`, `Invoke-StartupTasks -Trigger SignIn`, `Invoke-StartupTasks -Trigger TerminalOpen -Name MyTask -PassThru`

A `Startup.Tasks` entry is a hashtable. `Name` and `Trigger` are required, everything else is optional, and an unknown key makes the entry invalid:

| Option          | Values                                                        | Default                                       | What it does                                                                                                                                                                                             |
| --------------- | ------------------------------------------------------------- | --------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Name`          | Letters, digits, `-` and `_`                                  | required                                      | Unique. Names the task's stamp, lock and result files and, for `Elevation = "Silent"`, its scheduled task.                                                                                                |
| `Command`       | A command line                                                | none                                          | What runs, as typed at a prompt (aliases work). Without one the task only opens a terminal.                                                                                                               |
| `Trigger`       | `SignIn`, `Unlock`, `Wake`, `TerminalOpen` - one or several   | required                                      | When the task runs. `Boot` is refused: nothing runs before sign-in.                                                                                                                                       |
| `Machine`       | A machine scope such as `"PC/Laptop"`                         | every machine                                 | Limits the task to those machine types.                                                                                                                                                                  |
| `Hostname`      | One or several computer names                                 | every machine                                 | Limits the task to those computers. With `Machine`, both must match.                                                                                                                                      |
| `Requires`      | Names of `Startup.Conditions` entries                         | none                                          | The conditions the task waits for ([Test-StartupCondition](#test-startupcondition)). A `TerminalOpen` run tests them once and never waits.                                                                |
| `Window`        | `Tab`, `Hidden`                                               | `Tab`                                         | Where a `SignIn`, `Unlock` or `Wake` run happens. A `TerminalOpen` run is always inline, in the shell that just opened.                                                                                    |
| `KeepOpen`      | `OnFailure`, `Always`, `Never`                                | `OnFailure` (`Always` without a `Command`)    | Whether the task's tab stays open when the task is over.                                                                                                                                                 |
| `Parallel`      | `$true`, `$false`                                             | `$false`                                      | `$true` starts the task and moves on to the next without waiting for it.                                                                                                                                  |
| `Frequency`     | `EveryTime`, `OncePerBoot`, `OncePerDay`, `Interval`          | `EveryTime`                                   | How often the task runs ([Test-StartupTaskDue](#test-startuptaskdue)). Only a run that succeeded counts, so a failed or skipped task is due again.                                                        |
| `DayStartHour`  | `0` to `23`                                                   | `6`                                           | For `OncePerDay`: the hour a new day starts.                                                                                                                                                             |
| `IntervalHours` | A number                                                      | `24`                                          | For `Interval`: the minimum hours between two successful runs.                                                                                                                                           |
| `Elevation`     | `None`, `Relaunch`, `Prompt`, `Silent`                        | `None` (absent)                               | `None`: unelevated, and a command that asks for Administrator fails at once. `Relaunch`: such a command reruns itself in an Administrator tab. `Prompt`: the task starts elevated, one Windows consent dialog. `Silent`: no dialog, through an elevated scheduled task `Set-StartupTasks` registers. `Prompt` and `Silent` are refused on a task that has the `TerminalOpen` trigger. |
| `Timeout`       | Seconds, `0` for no limit                                     | `600`                                         | How long the runner waits for the task before it moves on. The task itself is never stopped.                                                                                                              |
| `Enabled`       | `$true`, `$false`                                             | `$true`                                       | `$false` parks the task.                                                                                                                                                                                 |

```powershell
# Configuration.local.psd1 - Startup.Tasks ships empty, so nothing runs until a task is listed
Startup = @{
    Conditions = @{
        MyVpn = @{ Test = 'myvpn status *> $null; $LASTEXITCODE -eq 0'; Timeout = 120 }
    }
    Tasks      = @(
        @{ Name = "RepositoryUpdate"; Command = "Update-Repositories -All -NoClone -Quiet"; Trigger = @("SignIn", "TerminalOpen"); Frequency = "OncePerDay"; Requires = @("Network"); Window = "Hidden"; Parallel = $true }
        @{ Name = "MyTask"; Command = "Open-Workspace MyWorkspace"; Trigger = "SignIn"; Hostname = "LAPTOP-PERSONAL"; Requires = @("MyVpn") }
    )
}

# Rehearse the next sign-in on this machine: what would run, and why the rest would not
Invoke-StartupTasks -Trigger SignIn -WhatIf

# Run the sign-in tasks now, exactly as the scheduled task does
Invoke-StartupTasks -Trigger SignIn

# Run only MyTask of a newly opened terminal, if it is due, and return its result
Invoke-StartupTasks -Trigger TerminalOpen -Name MyTask -PassThru
```

**Where things show up.** The tabs of one `SignIn`, `Unlock` or `Wake` run share one Windows Terminal window (`WinuXStartup`), and so does the failure report, which is also kept as `Logs\.startup-report-<Trigger>.txt`. The runner itself has no window, so each task gets one line in its session log: finished, failed, timed out, skipped, handed off or delegated. A `TerminalOpen` run prints as it goes - the command's own output, a failure - and a silent skip moves no prompt.

**Silent tasks.** A `Silent` task is delegated only when the runner is unelevated, the task is valid, enabled and in scope: its scheduled task is looked up as `\WinuX\StartupTask-Silent-<Name>-<Trigger>`. A `-WhatIf` rehearsal shows it like any other task.

**The profile.** The startup stage `StartupTasks` queues two calls for the moment the first prompt is idle: [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck), then `Invoke-StartupTasks -Trigger TerminalOpen -RedrawPrompt`. The prompt check is registered first because a task whose command asks for Administrator privileges stops the action it runs in. Skip the stage for one shell with `$env:WINUX_STARTUP_SKIP = "StartupTasks"` ([Test-StartupStage](helper.md#test-startupstage)).

| Parameter       | Type       | Default  | Description                                                                             |
| --------------- | ---------- | -------- | --------------------------------------------------------------------------------------- |
| `-Trigger`      | `string`   | required | `SignIn`, `Unlock`, `Wake` or `TerminalOpen`. Positional.                               |
| `-Name`         | `string[]` | -        | Run only the tasks with these names.                                                    |
| `-RedrawPrompt` | `switch`   | off      | After a `TerminalOpen` run that printed something, draw the prompt again below it.      |
| `-PassThru`     | `switch`   | off      | Return one result object per task. `-WhatIf` returns them without it.                   |

**See also:** [Invoke-StartupTask](#invoke-startuptask), [Get-StartupTaskDefinitions](#get-startuptaskdefinitions), [Set-StartupTasks](bootstrap.md#set-startuptasks), [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck), [Test-StartupCondition](#test-startupcondition), [Restore-ShellPrompt](helper.md#restore-shellprompt), [Invoke-StartupTasks configuration guide](../configuration/guides/workflow/Invoke-StartupTasks.md), [Configuration Reference: Startup Tasks](../configuration/configuration-reference.md#startup-tasks)

## [Measure-WorkspaceOpen](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Measure-WorkspaceOpen.ps1)

- **Description:** The controlled experiment behind the `Open-Workspace` speed work: opens one workspace many times under alternating configuration variants and compares them. A single benchmark row cannot say whether a flag made an open faster, because the spread between two opens of the same configuration (a cold browser start against a warm one, a layout retry) is larger than any flag's effect, and comparing by hand means remembering which flag was on for which row and tearing down the same way every time. This function does the whole protocol itself. For every run it puts the variant's values into the live configuration, tears the machine down (`Kill-All -Skip Docker` by default, `-Teardown` for anything else), waits `-SettleSeconds`, opens the workspace through the real [Open-Workspace](#open-workspace) and takes the benchmark row that open appended ([Read-WorkspaceBenchmark](#read-workspacebenchmark)). Runs are **interleaved** by default - round 1 of every variant, then round 2 - so a slow hour hits every variant alike; `-Order Shuffled` randomizes each round (`-Seed` for reproducibility) and `-Order Sequential` is the order humans use and the one the experiment exists to avoid. `-WarmUp` opens (one by default) run first under the baseline and are recorded but never counted. Every configuration key the experiment touched is restored when it ends, finished or interrupted. Which variants run: without `-Variant`, the one-factor-at-a-time set over `-Setting` (all three layout flags by default) - the current configuration as `Baseline` plus one variant per setting with only that setting flipped; `-FullFactorial` runs every combination instead; `-Variant` runs exactly the hashtables given (configuration key to value, optional `Name`; any key, not only the three flags). Every open is appended to `WorkspaceOpenMeasurements.csv` beside the benchmark file ([Get-WorkspaceOpenMeasurementPath](#get-workspaceopenmeasurementpath)) with the session id, variant, round, project, the three flags in effect and the whole benchmark row - an open that produced no row is kept as `NoRow`, one that threw as `Error` - and the benchmark rows the opens append to `WorkspaceBenchmark.csv` carry `Source` `Measure-WorkspaceOpen <session>`, so [Get-WorkspaceBenchmark](#get-workspacebenchmark) leaves them out of the everyday history unless asked (`-IncludeMeasured`). The result is one summary per variant ([ConvertTo-WorkspaceOpenSummary](#convertto-workspaceopensummary)), printed and returned: measured runs, `Clean` (ended `Applied` on the first attempt), `Retries`, `NotApplied`, median/min/max total, the median total over the clean runs only, the medians of the phases the flags control (`Layout`, `FancyZones`, `Wait`, `Position+Snap`, `Verify`), and against the first variant `Effect` (seconds, negative is faster), `Spread` (the variant's own clean-run range) and a `Verdict` - `Noise` when the effect is inside the within-variant scatter, `Faster` or `Slower` otherwise - with a closing line that says how many variants are within the noise of the baseline. Medians, not averages, so one 40-second outlier does not decide the experiment; read `Retries` and `Clean` before the seconds, because a variant that wins the median by needing a retry every third run has not won. The table can be replayed any time with [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement). The workspace defaults to `Example`, which ships with WinuX (its `WorkspaceActions` entry and layout files), so a fresh install can run the experiment without defining a workspace first. Refuses a workspace whose actions include `Terminate-WindowsTerminalTabs -OnlyCurrent`/`-IncludeCurrent` (it would end the calling process and the experiment with it) and one whose `Open-Project` action has no project when `-Project` was not given (every open would stop at the project menu); a workspace that needs a project takes it positionally, like `Open-Workspace` does (`Measure-WorkspaceOpen Client MyProject`), and anything else on the command line is forwarded to `Open-Workspace` unchanged. Both checks look at the actions that will actually run here - the list goes through [Resolve-WorkspaceActions](#resolve-workspaceactions) first (with `-Project`, so `Project` scopes and `ProjectParameters` rows resolve for the measured projects), so a shell-exiting or project-less action scoped to another machine (`Machine` / `LayoutMachine`) or another project does not refuse the experiment, and a workspace whose every action is scoped elsewhere is refused instead of measured as a no-op. `-MaxMinutes` stops starting opens once the budget is spent and summarizes what ran. `-DryRun` prints the plan and changes nothing. Run it from a terminal you can leave alone: every open launches and lays out the whole workspace.
- **Parameters:** -Workspace, -Project, -ExtraArgs, -Runs, -Setting, -FullFactorial, -Variant, -WarmUp, -SettleSeconds, -Teardown, -Order, -Seed, -MaxMinutes, -DryRun, -ResultPath, -BenchmarkPath, -Configuration, -PassThru
- **Usage:** `Measure-WorkspaceOpen`, `Measure-WorkspaceOpen Client MyProject`, `Measure-WorkspaceOpen WinuX -Setting FancyZonesApplyMethod -Runs 8`, `Measure-WorkspaceOpen WinuX -FullFactorial -Runs 3 -MaxMinutes 30`, `Measure-WorkspaceOpen WinuX -DryRun`

| Parameter        | Description                                                                                                                                  |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Workspace`     | The workspace to open. Must be configured in `WorkspaceActions`. `Example`, the workspace WinuX ships, by default.                            |
| `-Project`       | Project name(s) for `Open-Workspace -Project`, positional; a workspace whose `Open-Project` action would show a menu opens these instead, and the `Project` scopes and `ProjectParameters` rows resolve for them. |
| `-ExtraArgs`     | Everything else on the command line, forwarded to `Open-Workspace` unchanged (e.g. `run`). Not varied between runs.                          |
| `-Runs`          | Measured opens per variant. `5` by default.                                                                                                  |
| `-Setting`       | Layout flags to vary when `-Variant` is not given: `FancyZonesApplyMethod`, `WorkspaceLayoutPipelining`, `WorkspaceLayoutPrepareEarly`. All three by default. |
| `-FullFactorial` | Every combination of the `-Setting` values instead of one flipped at a time.                                                                 |
| `-Variant`       | Explicit variants: one hashtable each, configuration key to value, optional `Name`.                                                          |
| `-WarmUp`        | Opens run first under the baseline and excluded from every summary. `1` by default.                                                          |
| `-SettleSeconds` | Pause between teardown and the next open. `5` by default.                                                                                    |
| `-Teardown`      | Script block run before every open. `{ Kill-All -Skip Docker }` by default.                                                                  |
| `-Order`         | `Interleaved` (default), `Shuffled` or `Sequential`.                                                                                         |
| `-Seed`          | Seed for `-Order Shuffled`.                                                                                                                  |
| `-MaxMinutes`    | Time budget for the whole experiment; once spent no further open starts and what ran is summarized. `0` (none) by default.                  |
| `-DryRun`        | Print the plan and return it; open nothing, change nothing.                                                                                  |
| `-ResultPath`    | Per-run rows file. Defaults to `WorkspaceOpenMeasurements.csv` beside the benchmark file: `Get-WorkspaceOpenMeasurementPath`, or beside `-BenchmarkPath` when given. |
| `-BenchmarkPath` | Benchmark file to read the rows from. Defaults to `Get-WorkspaceBenchmarkPath`.                                                             |
| `-Configuration` | The hashtable to modify and restore. Defaults to `$global:Configuration`.                                                                    |
| `-PassThru`      | Return one object with `Session`, `Summary` and `Runs` (every per-run row) instead of the summary alone.                                      |

```powershell
# What would run, in which order, and how many opens that is
Measure-WorkspaceOpen WinuX -DryRun

# The default experiment on the shipped Example workspace: 1 warm-up, then 5 rounds of Baseline + each flag flipped alone (21 opens)
Measure-WorkspaceOpen

# The same on your own workspace
Measure-WorkspaceOpen WinuX

# A workspace whose Open-Project action needs a project: every open gets MyProject, no menu
Measure-WorkspaceOpen Client MyProject

# Every combination, but never more than half an hour of opens
Measure-WorkspaceOpen WinuX -FullFactorial -Runs 3 -MaxMinutes 30

# One question only: does the applied-layouts.json write beat the hotkeys? 8 opens each, interleaved
Measure-WorkspaceOpen WinuX -Setting FancyZonesApplyMethod -Runs 8

# Two hand-picked configurations
Measure-WorkspaceOpen WinuX -Runs 6 -Variant @{ Name = 'Current' }, @{ Name = 'AllOff'; FancyZonesApplyMethod = 'Hotkeys'; WorkspaceLayoutPipelining = $false; WorkspaceLayoutPrepareEarly = $false }

# The table again, after the scrollback is gone
Get-WorkspaceOpenMeasurement -Formatted

# Every row of every session, for your own analysis
Read-WorkspaceOpenMeasurement | Group-Object Session, Variant
```

**See also:** [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement), [ConvertTo-WorkspaceOpenSummary](#convertto-workspaceopensummary), [Read-WorkspaceOpenMeasurement](#read-workspaceopenmeasurement), [Get-WorkspaceBenchmark](#get-workspacebenchmark), [Read-WorkspaceBenchmark](#read-workspacebenchmark), [Write-WorkspaceBenchmark](#write-workspacebenchmark), [Open-Workspace](#open-workspace), [Kill-All](system.md#kill-all), [Apply-FancyZones](window.md#apply-fancyzones), [Set-WorkspaceWindowLayout](window.md#set-workspacewindowlayout)

## [New-StartupTaskShellCommand](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/New-StartupTaskShellCommand.ps1)

- **Description:** Builds the command line a new shell runs for a startup task, or for the startup runner. Startup tasks cross process borders - the scheduled task starts the runner, the runner starts a shell per task, and an elevation starts an Administrator one - and every one of those shells gets its work as one self-contained piece of PowerShell text, built here so the three callers ([Start-StartupTaskShell](#start-startuptaskshell), [Invoke-StartupTask](#invoke-startuptask) and [Set-StartupTasks](bootstrap.md#set-startuptasks)) agree on it. The text is, in order: with `-LoadProfile`, a prelude for a shell started with `pwsh -NoProfile`, which sets `WINUX_STARTUP_SKIP` to `-SkipStage`, dot-sources the profiles PowerShell itself would have loaded and removes the variable again so shells started later are not affected - that gives the shell the configuration, the modules and the aliases without the greeting, the prompt theme and the other interactive stages; with `-TaskShell`, a marker (`$global:WinuXStartupTaskShell`) that tells `Invoke-StartupTasks -Trigger TerminalOpen` and [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck) this shell belongs to a startup task, so the tasks of a newly opened terminal do not run in it; the work itself, which is `-Command` verbatim or, with `-Arguments`, a call of `Invoke-StartupTask` with exactly those parameters, travelling as JSON inside the text so nothing depends on a variable or a configuration value of the calling shell; and with `-ExitOn`, `exit` when the task's status is one of those named - how a task's tab closes itself - or with `-ExitAlways`, `exit` whatever the status. `-Encoded` returns the text as the Base64 string `pwsh -EncodedCommand` takes. Builds text only: it starts nothing.
- **Parameters:** -Arguments, -Command, -LoadProfile, -SkipStage, -TaskShell, -ExitOn, -ExitAlways, -Encoded
- **Usage:** `New-StartupTaskShellCommand -Arguments @{ Name = "MyTask"; Command = "Open-Workspace MyWorkspace" } -TaskShell -ExitOn Succeeded`, `New-StartupTaskShellCommand -Command "Invoke-StartupTasks -Trigger SignIn" -LoadProfile -ExitAlways -Encoded`

| Parameter      | Type          | Default                  | Description                                                                                                              |
| -------------- | ------------- | ------------------------ | ------------------------------------------------------------------------------------------------------------------------ |
| `-Arguments`   | `IDictionary` | -                        | Parameters for `Invoke-StartupTask`. Values must survive JSON: strings, numbers, booleans, arrays and hashtables of those. Either this or `-Command`. |
| `-Command`     | `string`      | -                        | PowerShell text to run in place of an `Invoke-StartupTask` call.                                                         |
| `-LoadProfile` | `switch`      | off                      | Add the prelude for a shell started with `-NoProfile`.                                                                   |
| `-SkipStage`   | `string[]`    | every interactive stage  | The profile stages the prelude skips: `Schema`, `Greeting`, `PSReadLine`, `Terminal-Icons`, `PSReadLineOptions`, `OhMyPosh`, `PowerPlan`, `LogMaintenance`, `StartupTasks`. `Aliases` stays, so a task's command can use them. |
| `-TaskShell`   | `switch`      | off                      | Mark the shell as belonging to a startup task.                                                                           |
| `-ExitOn`      | `string[]`    | -                        | Statuses after which the shell exits. Only with `-Arguments`.                                                            |
| `-ExitAlways`  | `switch`      | off                      | Exit after the work whatever happened.                                                                                   |
| `-Encoded`     | `switch`      | off                      | Return the Base64 form for `pwsh -EncodedCommand`.                                                                       |

```powershell
# The text of a tab that runs MyTask and closes itself when it succeeded
New-StartupTaskShellCommand -Arguments @{ Name = "MyTask"; Command = "Open-Workspace MyWorkspace" } -TaskShell -ExitOn Succeeded

# What the sign-in scheduled task hands to pwsh
New-StartupTaskShellCommand -Command "Invoke-StartupTasks -Trigger SignIn" -LoadProfile -ExitAlways -Encoded
```

**See also:** [Start-StartupTaskShell](#start-startuptaskshell), [Invoke-StartupTask](#invoke-startuptask), [Set-StartupTasks](bootstrap.md#set-startuptasks), [Test-StartupStage](helper.md#test-startupstage)

## [Open-Project](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Open-Project.ps1)

- **Description:** Opens a development project with all its configured tools, applications and terminal tabs. Reads the project's action list from `ProjectActions` in `Configuration.psd1` and executes each action in order; with `-RunApp` it starts the project's server instead of opening terminal tabs. Omit the project name to pick from an interactive menu. Entries put inside [groups](../configuration/configuration-reference.md#menu-groups) are shown that way in the menu, and a group stands for everything in it.
- **Parameters:** -Project, -RunApp, -VSCodeWorkspace, -InSameShell
- **Usage:** `Open-Project`, `Open-Project MyProject`, `Open-Project MyProject -RunApp`
- **Projects:** MyProject, OtherProject (the entry names of the `ProjectActions` list in `Configuration.psd1`)

Each action in `ProjectActions` is a named PowerShell function (e.g. `Open-VSCode`, `Open-VisualStudio`, `Open-Browser`) whose parameters are resolved at runtime. The `{ProjectName}` placeholder in any action parameter is replaced with the actual project name at execution time. When no project name is supplied, an interactive menu lists every project in `ProjectActions`, in order; multiple projects may be selected and each is opened in sequence. The special action `Open-ProjectTerminals-Or-RunProject` is context-sensitive: with `-RunApp` it starts the server via `Run-Project`, otherwise it opens terminal tabs via `Open-ProjectTerminals`. When `-VSCodeWorkspace <name>` is set, the project's `Open-VSCode` action opens the given `.code-workspace` (via `Open-VSCodeWorkspace`) in place of the project folder. An explicitly passed `-InSameShell` overrides the configured value of the `Open-ProjectTerminals-Or-RunProject` action - `Open-Workspace`'s `-Alongside` relaunch uses this to gather the project's terminal tabs in the relaunched shell window. The function returns the list of project names that were selected (one with no `ProjectActions` entry is warned about and skipped, but still returned).

| Parameter          | Description                                                                                                                                |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------ |
| `-Project`         | One or more project names from `ProjectActions`. Omit to show the interactive selection menu.                                              |
| `-RunApp`          | Starts the project's runnable app instead of opening terminals (applies to the `Open-ProjectTerminals-Or-RunProject` action only).         |
| `-VSCodeWorkspace` | When set, the project's `Open-VSCode` action opens the given `.code-workspace` (via `Open-VSCodeWorkspace`) instead of the project folder. |
| `-InSameShell`     | When explicitly passed, overrides the configured `InSameShell` of the `Open-ProjectTerminals-Or-RunProject` action so terminal tabs open in the caller's window. |

```powershell
# Interactive project selection menu
Open-Project

# Open a project with all its configured actions
Open-Project MyProject

# Open a project and start its application server
Open-Project MyProject -RunApp
```

A project's behavior is defined by its `ProjectActions` entry in `Configuration.psd1`:

```powershell
ProjectActions = @(
    @{ MyProject = @(
            @{ Action = "Open-VisualStudio"; Parameters = @{ Solution = "MySolution" } }
            @{ Action = "Open-VSCode"; Parameters = @{ Folder = "MyRepo" } }
            @{ Action = "Open-ProjectTerminals-Or-RunProject"; Parameters = @{ Project = "{ProjectName}" } }
            @{ Action = "Open-Browser"; Parameters = @{ Groups = "GroupName" } }
        )
    }
)
```

**See also:** [Open-ProjectTerminals](#open-projectterminals), [Open-Workspace](#open-workspace)

## [Open-ProjectSwagger](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Open-ProjectSwagger.ps1)

- **Description:** Opens a project's Swagger UI tab, if it has one and it is not already open. This is the **opt-in workspace action** for per-project Swagger tabs: it resolves the project's entry in the `BrowserGroups` `Swagger` group via [Resolve-SwaggerBrowserGroup](#resolve-swaggerbrowsergroup) (which also runs the probe-driven already-open check) and hands the resolved group to `Open-Browser`. It no-ops silently when no project is supplied, when the project has no `Swagger` entry, or when the tab is already open - so a workspace can declare it unconditionally and a setup with no Swagger configuration never does anything.
- **Parameters:** -Project, -Browser
- **Usage:** `Open-ProjectSwagger -Project "MyProject"`, `Open-ProjectSwagger -Project $selectedProjects -Browser "Firefox"`

Declare it in `WorkspaceActions` **after** the workspace's `Open-Project` and `Open-Browser` actions, using the [`{SelectedProjects}`](#open-workspace) token to supply the project context:

```powershell
WorkspaceActions = @(
    @{ MyWorkspace = @(
            @{ Action = "Open-Project"; Parameters = @{ Project = "MyProject" } }
            @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI", "GitHub") } }
            @{ Action = "Open-ProjectSwagger"; Parameters = @{ Project = "{SelectedProjects}" } }
        )
    }
)
```

Swagger used to be wired into `Open-Workspace` itself, which auto-added the group to every `Open-Browser` action for every user. It is now entirely declarative: no action in a workspace means no Swagger code runs for that workspace. `-Project` is deliberately optional rather than mandatory - when `{SelectedProjects}` resolves to nothing, `Open-Workspace` drops the parameter, and this function must then no-op rather than fail the action. The end state is unchanged from the old inline behaviour: a single-URL group launches with the browser's new-window argument exactly as it did when appended to the workspace's own `Open-Browser` call.

| Parameter   | Default                    | Description                                                                                       |
| ----------- | -------------------------- | ------------------------------------------------------------------------------------------------- |
| `-Project`  | -                          | Project name(s) to open the Swagger tab for; the first non-empty element is used. Optional by design (see above). |
| `-Browser`  | `Universal.DefaultBrowser` | Browser to open the tab in.                                                                       |

```powershell
# Open one project's Swagger tab by hand (respects the already-open check)
Open-ProjectSwagger -Project "MyProject"

# Verbose diagnostic output, including the backend probe result
Set-LogLevel Verbose { Open-ProjectSwagger -Project "MyProject" }
```

**See also:** [Resolve-SwaggerBrowserGroup](#resolve-swaggerbrowsergroup), [Open-Workspace](#open-workspace), [Open-Browser](application.md#open-browser), [Test-TcpPortReachable](helper.md#test-tcpportreachable)

## [Open-ProjectTerminals](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Open-ProjectTerminals.ps1)

- **Description:** Opens project-specific Windows Terminal tabs based on `Configuration.ProjectTerminals`, with automatic tab naming (`ProjectName.PathKey`, the key as written in `Paths`, e.g. `MyProject.Api`, `WinuX.ROOT`), optional onefetch repository info, and flexible focus control. Smart idempotency checks all Windows Terminal windows: if every expected tab already exists it warns and skips (unless `-Force`), and if only some exist it opens just the missing ones in the current window. Window grouping is controlled by `-InSameShell` and `-InSameGroup`, and when `-InSameShell` is omitted the function auto-detects whether to reuse the single open window or start a new one to keep project groups separate. Tabs for the current window go to Windows Terminal window `0`, and `Open-Terminal` activates this shell's own window right before opening them, so they land in the window the command was typed in even when another terminal window came forward during the run. Entries put inside [groups](../configuration/configuration-reference.md#menu-groups) are shown that way in the menu, and a group stands for everything in it.
- **Parameters:** -Project, -InvokeOnefetch, -InSameShell, -InSameGroup, -FocusTab, -Force
- **Usage:** `Open-ProjectTerminals`, `Open-ProjectTerminals -Project "MyProject"`, `Open-ProjectTerminals -Project "MyProject", "OtherProject" -InSameShell`, `Open-ProjectTerminals -Project "MyProject" -FocusTab "origin"`, `Open-ProjectTerminals -Project "MyProject" -FocusTab "MyProject.Api"`, `Open-ProjectTerminals -Project "MyProject", "OtherProject" -InvokeOnefetch:$false`, `Open-ProjectTerminals -Project "MyProject" -Force`
- **Projects:** Defined in `Configuration.ProjectTerminals` (e.g. `MyProject`, `OtherProject`)
- **FocusTab Options:** `"origin"` returns to the original tab where the function was called (renamed to a temporary `OriginTab_<number>` marker while the tabs open, and given its own title back afterwards), `"ProjectName.PathKey"` focuses a specific project tab (e.g. `MyProject.Api`), numeric index focuses the tab at that position in the target window (e.g. `"0"` for the first tab: the first project tab in a new window, and in this shell's own window the window's first tab, where a workspace was started from). Focus applies only when the tabs share one window, and only to tabs this call opened (when every tab was already open, nothing is focused). In a new window, which holds exactly the tabs this call opens, the target's position is sent as `focus-tab -t <n>` at the end of the `wt` invocation that opens the last of them (`Open-Terminal -FocusTabIndex` or `Open-WSLTab -FocusTabIndex`), so Windows Terminal runs it after the tabs exist; when several `wt` invocations fill the window (projects grouped together, or a WSL tab beside `pwsh` tabs), a tab from an earlier one can still land late, exactly as the tab order already depends on the short settle between them. In this shell's own window the function waits (up to 3 s) until every created tab is in the tab strip and selects the target through [Select-WindowsTerminalTab](helper.md#select-windowsterminaltab), a named tab by its title and a position by its index. That window is resolved with [Resolve-HostingTerminalTab](helper.md#resolve-hostingterminaltab) before any tab opens, while this shell's tab is still the active one, and is used only when it was identified rather than guessed. A guessed window or an unreadable tab strip focuses nothing and leaves the last opened tab active: there is no separate `wt focus-tab` call or keystroke fallback, since such a call can reach Windows Terminal before the tabs it follows

Reads project definitions from `ProjectTerminals` in `Configuration.psd1`. Each project lists one or more `Paths`; every path opens in its own tab named `ProjectName.PathKey`. Regular path keys resolve through `PathTemplates` via `Resolve-ProjectPath`, while special entries cover shells and explicit locations. When `InvokeOnefetch` is on, each resolved-path tab runs [`Invoke-Onefetch`](system.md#invoke-onefetch) after `Set-Location`, so the panel obeys the same `TerminalGreeting.Onefetch` settings - `Enabled`, `Arguments`, and the silent skip for a path that is not a repository - as it does on `c`. The terminal greeting cannot cover those tabs and no configuration can make it: a tab is spawned as `pwsh -NoExit -EncodedCommand <Set-Location ...>`, and PowerShell runs the profile BEFORE the encoded command, so the greeting tests whatever directory Windows Terminal started the tab in rather than the project it is about to move to. Appending the call after `Set-Location` is the only point at which the tab is standing in the repository. The default comes from `TerminalGreeting.Onefetch.InProjectTerminals`, for people who want the panel on `c` but not in every project tab; passing `-InvokeOnefetch` explicitly wins for that call. Consecutive `pwsh` tabs of one project are queued and flushed as one batched `Open-Terminal` call - a single ordered `wt` invocation - while WSL tabs (which use a different Windows Terminal profile) flush the queue first so the on-screen tab order matches the configured order; a WSL tab written as `@{ Key = "WSL"; Path = "<path>" }` starts in the project instead of the distribution's home, by running `wsl.exe -d <distro> --cd <path>` as the tab's commandline in place of the profile's own. `wt -d` cannot do it: `-d` sets the Win32 working directory of the profile process, so a WSL path is refused outright and a Windows path would still lose to the profile's `--cd ~`. A commandline given to `new-tab` overrides the profile's commandline while every other profile setting still applies, and `wsl --cd` takes the path as WSL sees it - which is why it is written that way and passed through untranslated; without a shared project window, each tab still gets its own window GUID. Every spawn is queued while the projects are read and the queue is opened in order afterwards, because the focus rides on the last spawn into the focus window and which spawn that is is known only once every project has been read; each project's success line is printed once its tabs are opened.

| Parameter         | Default  | Description                                                                                    |
| ----------------- | -------- | ---------------------------------------------------------------------------------------------- |
| `-Project`        | -        | One or more project names from `ProjectTerminals`. Omit to show an interactive selection menu. |
| `-InvokeOnefetch` | `TerminalGreeting.Onefetch.InProjectTerminals` (ships `$true`) | Appends `Invoke-Onefetch` to each path tab's command, after the `Set-Location`, so the tab shows the repository panel. Passing it explicitly wins for that call. |
| `-InSameShell`    | `$false` | Opens tabs in the current Windows Terminal window. Auto-detected when omitted (see below).     |
| `-InSameGroup`    | `$true`  | Groups tabs from different projects into the same window.                                      |
| `-FocusTab`       | `"0"`    | Tab to focus after opening: `"origin"`, a `ProjectName.PathKey` name, or a numeric index in the target window.  |
| `-Force`          | `$false` | Bypasses idempotency checks and opens all tabs even if they already exist.                     |

Window grouping combines `-InSameShell` and `-InSameGroup`:

| InSameShell | InSameGroup | Result                                 |
| ----------- | ----------- | -------------------------------------- |
| `$true`     | `$true`     | All tabs in the current window         |
| `$true`     | `$false`    | Each project in its own new window     |
| `$false`    | `$true`     | All projects grouped in one new window |
| `$false`    | `$false`    | Every tab in its own new window        |

Special `Paths` entries:

| Type                   | Example                               | Description                                                       |
| ---------------------- | ------------------------------------- | ----------------------------------------------------------------- |
| Regular string         | `"Api"`                               | Resolves the path from `PathTemplates` via `Resolve-ProjectPath`  |
| `"DEFAULT"`            | `"DEFAULT"`                           | Plain tab at the terminal's default directory (no `Set-Location`) |
| `"WSL"`                | `"WSL"`                               | WSL tab using the configured `DefaultWSLDistribution`, at the distribution's home directory |
| WSL hashtable with Path | `@{ Key = "WSL"; Path = "/mnt/c/Users/Me/Repo" }` | The same WSL tab, started in that directory. Write the path as WSL sees it - `/mnt/c/...` for a Windows-mounted project, `/home/...` for a native clone; it is passed through untranslated |
| Hashtable with Path    | `@{ Key = "Logs"; Path = "C:\Logs" }` | Tab at an explicit custom path                                    |
| Hashtable without Path | `@{ Key = "Shell" }`                  | Plain tab with a custom name                                      |

```powershell
# Interactive project selection menu
Open-ProjectTerminals

# Open one project; here a multi-path project yields MyProject.Api and MyProject.Ui tabs
Open-ProjectTerminals -Project "MyProject"

# Open two projects, each in its own new window
Open-ProjectTerminals -Project "MyProject", "OtherProject" -InSameShell -InSameGroup:$false

# Open and return focus to the tab the function was called from
Open-ProjectTerminals -Project "MyProject" -FocusTab "origin"

# Skip the onefetch banner in each tab
Open-ProjectTerminals -Project "MyProject", "OtherProject" -InvokeOnefetch:$false

# Re-open even if the tabs already exist (bypass idempotency)
Open-ProjectTerminals -Project "MyProject" -Force
```

**See also:** [Close-ProjectTerminals](workflow.md#close-projectterminals)

## [Open-Workspace](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Open-Workspace.ps1)

- **Description:** The main entry point for starting work. Opens a predefined workspace by executing a configured sequence of actions (projects, browser tab groups, applications, and window layouts) across virtual desktops. Use `-Alongside` to spawn the workspace on new virtual desktops to the right of existing ones, letting multiple workspaces run simultaneously without interfering. An `-Alongside` invocation always runs in a completely new shell: it relaunches itself in a fresh Windows Terminal window (the calling shell gets its prompt back immediately) and, inside that window, forces `-InSameShell` on terminal-opening actions so the workspace's terminal tabs join the new window instead of spawning further windows. In alongside mode the computed desktop offset is injected into the workspace's actions so they land on the new desktops - both `Set-WorkspaceWindowLayout` and the final `Focus-VirtualDesktop` action receive `-DesktopOffset`, so the configured landing (e.g. `DesktopNumber = 1`) focuses the new workspace's own first desktop instead of the original desktop 1. Automatically reconciles the calling terminal tab via `Terminate-WindowsTerminalTabs -OnlyCurrent` (skipped when re-running from a same-workspace project tab; in alongside mode it runs inside the relaunched window and closes that window's now-redundant bootstrap tab). When the flow ends - success or failure - it releases any logically stuck keyboard modifiers via `Reset-KeyboardModifiers` (Window module), so orchestration can never leave the session with the stuck-modifier input lockup. Diagnostic output for the workspace and its actions is shown when run under `Set-LogLevel Verbose`. With `Configuration.WorkspaceBenchmark.Enabled` set (off in the base), every workspace it opens is measured: each action is timed, the layout phase clock is read back through [Get-WorkspaceLayoutTimings](window.md#get-workspacelayouttimings), [Write-WorkspaceBenchmark](#write-workspacebenchmark) appends the row to `WorkspaceBenchmark.csv`, and the end of the open shows either the workspace's recent runs as a table (`Display = "Table"`, `Last` rows, rendered through [Get-WorkspaceBenchmark](#get-workspacebenchmark) `-Formatted`), one `Timing =>` line (`"Line"`), or nothing beyond the row (`"None"`). With `Configuration.WorkspaceLayoutPrepareEarly` on (the shipped default), a workspace that has a `Set-WorkspaceWindowLayout` action gets its virtual desktops and FancyZones zone layouts prepared BEFORE the launch actions ([Set-WorkspaceWindowLayout](window.md#set-workspacewindowlayout) `-PrepareOnly`), on an idle machine rather than under the start-up load of everything the open just launched. A workspace is either a plain action list or a **templated entry** (`@{ MyProject = @{ Template = "Project"; Variables = @{...}; Overrides = @{...}; Add = @(...) } }`) that stamps out a `WorkspaceTemplates` entry under its own name ([Resolve-WorkspaceTemplate](helper.md#resolve-workspacetemplate)); templated entries are expanded at load ([Expand-WorkspaceTemplates](helper.md#expand-workspacetemplates)) and again here from their raw definition, so a command-line argument named like one of the template's variables (`Open-Workspace MyProject -Repository OtherGroup`) sets that variable for this open only and is not forwarded to the actions, while every other extra argument is forwarded as before. A templated entry with errors logs them and opens nothing. The **`{Workspace}`** token resolves to the workspace's own name in every workspace, plain ones included. The **project(s) of an open are known before anything launches**: an explicit `-Project`, else - when the workspace has an `Open-Project` action without a fixed project - the project menu `Open-Project` would show, shown up front (the choice is handed to that action, and an empty choice skips it instead of asking twice), else the fixed `Open-Project` projects. They select the actions' `Project` scopes and `ProjectParameters` rows ([Resolve-WorkspaceActions](#resolve-workspaceactions) `-Project`), are handed to `Set-WorkspaceWindowLayout` as `-Project` (the layout file's `ProjectOverrides`, the early preparation included; a configured value wins), and feed the `{SelectedProjects}` token.
- **Parameters:** -Workspace, -Project, -Alongside, -ExtraArgs (remaining arguments: -VSCodeWorkspace, -<TemplateVariable> (a templated workspace's variable, for this open only), and any -Name Value / -Switch forwarded to the actions)
- **Usage:** `Open-Workspace`, `Open-Workspace MyWorkspace`, `Open-Workspace MyWorkspace, OtherWorkspace`, `Open-Workspace MyWorkspace MyProject`, `Open-Workspace MyWorkspace -Alongside`, `Open-Workspace MyProject -Repository OtherGroup`, `w MyWorkspace -VSCodeWorkspace MyVSCodeWorkspace`, `w MyWorkspace`
- **Alias:** w

Reads the workspaces (in menu order) and each workspace's action sequence from `Configuration.WorkspaceActions`. With no argument it shows an interactive menu (multiple selections allowed). Workspaces written inside [groups](../configuration/configuration-reference.md#menu-groups) are shown inside them: Enter or Right opens a group, and a workspace is numbered by its place (`2.1`). A group stands for every workspace in it, ticked with Space or named (`Open-Workspace Work`). `Close-Workspace` and the default workspace use the workspace's own name and never the group's. The project menu shows the groups of `ProjectActions` the same way, while `-Project` takes project names only. Pressing Enter on the untouched menu opens the workspace named by `Configuration.DefaultWorkspace` (`Default` out of the box), which the prompt names explicitly. The default is only offered when it has a `WorkspaceActions` entry - set `DefaultWorkspace = ""` (or point it at a workspace with no actions) and the prompt reads `press [Enter] to cancel` instead, with Enter exiting without opening anything. The fallback covers the interactive Enter only: a mistyped `-Workspace` argument resolves to nothing and exits rather than silently opening the default. A typical workspace opens browser tab groups, the Obsidian vault, the project (Visual Studio, VS Code, terminals), DBeaver, communication apps, and finally applies the window layout. Actions can receive the workspace's project context through the **`{SelectedProjects}` token**: a configured parameter whose FULL value is the literal string `"{SelectedProjects}"` resolves at runtime to the explicit `-Project` argument, otherwise to the projects returned by this workspace's `Open-Project` action, otherwise to the projects resolved up front; when none exists the parameter is dropped so the consuming action can no-op or apply its own default. [Open-ProjectSwagger](#open-projectswagger) is the consumer that ships; declaring it after the `Open-Project` action keeps the project `Open-Project` actually returned in play. Every action that declares a **`CurrentWorkspace`** parameter receives the name of the workspace being opened (`Get-FilteredParams` drops it from the rest; a configured `Parameters` value of that name wins) - [Open-Obsidian](application.md#open-obsidian) uses it to load the same-named Obsidian workspace. An action that declares a **`Deferred`** parameter receives it the same way, and hands its slow tail back to the flow: it launches its application, queues the remainder through [Register-DeferredAction](helper.md#register-deferredaction) and returns at once. [Open-Obsidian](application.md#open-obsidian) is the one that ships - its CLI cannot answer until Obsidian has finished starting, so every opener queued behind it used to wait out that startup - and every queued tail is run by [Complete-DeferredActions](helper.md#complete-deferredactions) immediately before the `Set-WorkspaceWindowLayout` action, or when the action list ends without one. Any opener with the same shape of wait can join by declaring the switch and registering its tail; nothing in the flow names Obsidian. That point is deliberate rather than convenient: the layout holds a window stable only while its title stops changing, and loading an Obsidian workspace retitles its window. Any extra `-Name Value` / `-Switch` arguments are forwarded to the underlying actions, with the workspace configuration taking precedence. Passing `-VSCodeWorkspace <name>` (or a bare `-VSCodeWorkspace` for a selection menu, or a `DefaultVSCodeWorkspaces` config entry for the workspace) opens `<name>.code-workspace` in place of the project folder - the resolved name (precedence: command-line value, then the bare-switch menu, then the config default) is passed to the `Open-Project` action, which reroutes `Open-VSCode` to `Open-VSCodeWorkspace`. The window layout needs no coupling to this: VS Code layout entries match by process, so the workspace window lands in the VS Code slot like any other VS Code window.

### Opening several workspaces

`Open-Workspace MyProject, Server` opens both, in the order given. The comma matters: `Open-Workspace MyProject Server` opens `MyProject` for the project `Server`. Several can also be picked in the menu, where they open in the order of the menu, and a group counts as every workspace in it. A workspace named twice opens once.

- **Each gets a shell of its own.** This shell opens the first one. As soon as it is recorded, the rest is started with `-Alongside` in a new terminal window ([Start-AlongsideWorkspace](#start-alongsideworkspace)), which opens the second, and so on. The later ones therefore stand on desktops to the right, and [Close-Workspace](#close-workspace) closes each of them alone.
- **The hand-over comes before the tab closes.** When a workspace ends with `Terminate-WindowsTerminalTabs`, the next window is started first, and the tab stays open when that window does not come up within 10 seconds. The error then names the command that opens the rest. With `-IncludeCurrent` the other terminals are closed first and this tab last, so the new window survives.
- **What is skipped.** A workspace without actions for this machine leaves its place to the next one. A later one that still stands alongside from before is left as it is and named in a warning. `Return` in a workspace ends the run.
- **When something fails.** A failed layout of the first workspace reruns it together with the ones after it. A later one is retried in place, like every `-Alongside` open, and the next one opens either way.
- **What is passed on.** `-Project` and the extra arguments go to every workspace. A project picked in the menu is for the workspace it was asked for; the next one asks again in its own window.

What to expect of the later ones:

- One that ends with `Terminate-WindowsTerminalTabs -IncludeCurrent` also closes the terminals of the ones before it. Use `-OnlyCurrent` in workspaces you open together.
- Each lays out only the windows it opened, like every `-Alongside` open. An application that two of them share, and that runs only once, stays with the first.
- The view ends on the last workspace.

### How an open works

**Actions can be scoped to machines.** An entry may carry `Machine = "PC/Work"` (runs only on those detected machine types) and/or `LayoutMachine = "Laptop/Work"` (runs only when the layout set [Get-LayoutMachineType](window.md#get-layoutmachinetype) resolves is one of those - the set the layout action reads its file from, so a count-shaped opener such as `Open-Browser -Instances 2` can follow the layout even while the machine is redirected to another set through `LayoutMachineTypeOverrides`). Absent or blank keys mean every machine. An action that runs everywhere but differs per machine keeps one entry and carries the differences in `MachineParameters` / `LayoutMachineParameters` tables (`@{ "<scope>" = @{ ... } }`) merged over its `Parameters`, a `$null` removing a parameter. The list is passed through [Resolve-WorkspaceActions](#resolve-workspaceactions) once per workspace, before the early layout preparation and the action loop, so both see the same actions and the same merged parameters; a workspace whose every action is scoped to another machine is reported and skipped exactly like one with no actions - nothing runs and nothing is recorded, so `Close-Workspace` is never handed an open that produced nothing.

**Actions can be scoped to projects.** In the same way an entry may carry `Project = "MyProject/OtherProject"` (runs only when one of those projects is selected; `All` or absent means always, and with no project selected only an `All` scope runs) and a `ProjectParameters = @{ "<project scope>" = @{ ... } }` table merged over `Parameters` after the two machine tables. The tokens must be `ProjectActions` names; an unknown one is reported and never matches. Because the projects are resolved before anything launches, the scopes, the parameter rows, the layout's `ProjectOverrides` and `{SelectedProjects}` all see the same projects.

**Templated workspaces.** `@{ MyProject = @{ Template = "Project" } }` in `WorkspaceActions` stamps out `WorkspaceTemplates.Project` under the name `MyProject`, so the workspace keeps its own layout file, tracker entry, benchmark rows and Obsidian workspace. `Variables` set the template's variables for that workspace, `Overrides` (keyed by template action `Id`, else action name) merge over single template actions or drop them with `$null`, and `Add` inserts more actions (before the template's first `Set-WorkspaceWindowLayout` unless `Before` / `After` names an anchor). On the command line, `-<Variable> <value>` overrides a variable for one open and is not forwarded to any action (a debug line names the actions whose same-named parameter therefore does not receive it). A templated entry that does not expand - unknown template, variable without a value, ambiguous or unmatched override, unknown `{placeholder}`, variable cycle, bad anchor - stays in the menu, and opening it logs every error, warns `Workspace [<name>] not opened` and runs nothing. See [Add a New Workspace](../configuration/guides/workflow/add-new-workspace.md) and [Workspace Templates](../configuration/configuration-reference.md#workspace-templates).

Everything the flow spawns inherits the invoking shell's token, so running from an **elevated** shell produces elevated app windows (and, if PowerToys is not yet running, an elevated PowerToys) that a non-elevated FancyZones cannot snap. The function logs a warning when it detects an elevated shell and proceeds unchanged - prefer running workspaces from a normal shell.

**Every open records what it produced, so it can be closed again.** Before the actions run, the flow captures the window handles on screen (it already did, for the layout pass) plus the Windows Terminal tab strip via [Get-TerminalTabSnapshot](helper.md#get-terminaltabsnapshot) - tabs are not top-level windows, so a handle diff cannot see them. The matching **after** snapshot is taken during the run rather than at the end: right before the `Set-WorkspaceWindowLayout` action, which is what parks the terminal on one of the workspace's own desktops, and Windows Terminal shows no tab strip while its desktop is off screen. Reading it afterwards would cost a desktop round trip the user sees as the view jumping to the terminal and back *after* the workspace's final `Focus-VirtualDesktop` landing. When the actions finish it hands all of it to [Save-WorkspaceState](#save-workspacestate), which stores the difference as one tracker entry per workspace and is what makes [Close-Workspace](#close-workspace) possible. The record is written *before* a terminating `Terminate-WindowsTerminalTabs -OnlyCurrent`/`-IncludeCurrent` action, for the same reason the elapsed summary is: that action ends the process outright. Only a plain open claims what was already on screen (`-AdoptUnclaimed`); an `-Alongside` open never does, so it cannot take another workspace's windows. Writing the tracker is best-effort - a failure warns and the open continues.

**A plain open resets only what it owns.** Before any action runs, a plain (non-`-Alongside`) open calls [Get-WorkspaceOpenProtection](#get-workspaceopenprotection): tracked `-Alongside` workspaces that still have at least one live window are **preserved**. Their window handles are forwarded as `-ProtectedWindowHandles` to every action that declares the parameter (the same `Get-FilteredParams` mechanism as `-Alongside`), so the layout pass never moves or counts them, count-based openers such as `Open-Browser -Instances` never count them, and the desktop resize never shrinks below them; their tracker entries seed the tracker write (`Save-WorkspaceState -PreserveEntry`) and their `CurrentLayout.txt` sections survive the plain snapshot write. Rerunning `w A` with workspace B open alongside therefore resets A without destroying B. Alongside opens already add without destroying and resolve no protection of their own.

**The layout preamble runs before the launch actions.** The RPC probe, the layout file and its validation, the virtual desktop resize and the FancyZones zone layouts depend on no window existing, yet they ran inside the layout action - last, once every application had been launched and was competing for the CPU: 3.4 s on a cold 8-desktop open against 0.2 s on an idle machine, the probe runspace alone 1.7 s. When the workspace has a `Set-WorkspaceWindowLayout` action and `WorkspaceLayoutPrepareEarly` is not `$false`, the open now calls `Set-WorkspaceWindowLayout -PrepareOnly` before the first action, with the action's own parameters plus the same alongside offset, protected handles and pre-open capture the action loop threads in, so the prepared state is exactly what the action would have produced. The layout action then finds the desktop count right and the zone layouts in the file and skips both. A window-only retry is never prepared (the marker's process copy is read without consuming the mirror; the retry's point is to leave the desktops alone), and a failed preparation only warns and leaves the work to the action. The preparation is timed as `Set-WorkspaceWindowLayout -PrepareOnly` in the benchmark row's `Actions` and counted as layout time, and its phase record is folded into the layout action's record, so `Get-WorkspaceBenchmark` shows the `Desktops` and `FancyZones` seconds wherever they were spent.

Once the workspace names are resolved (including interactive menu picks), the exact invocation - resolved workspace names, `-Project`, `-Alongside`, and any extra arguments - is recorded in-process through [Set-WorkspaceRerunCommand](window.md#set-workspacereruncommand) (cleared in the `finally` block and before a terminating action exits), so a failure-path respawn via `Set-WorkspaceWindowLayout`'s escalation to `ReRun-LastCommand` reruns precisely this command instead of scraping the shared PSReadLine history. Neither that record nor the elapsed-time base is a process environment variable any more: both used to be, and every application and terminal tab the open spawned inherited them, so a later `Open-Workspace` typed into such a tab reported the time since the earlier open (597 s and 704 s showed up in the session logs) and a standalone layout escalation there would have respawned the inherited open. The one legitimate hand-over remains: the alongside bootstrap command sets `OPEN_WORKSPACE_START_UTC` for the relaunched shell so its summary includes the relaunch, and that shell consumes it at entry, before anything it spawns could inherit it. In alongside mode the desktop offset is [Get-VirtualDesktopCount](window.md#get-virtualdesktopcount) - desktops are 0-based, so the count is the first index that does not exist yet; the read goes through the Window module's seam, which reconnects a stale COM session before answering. When it throws (virtual desktop enumeration failed even after recovery), that workspace is skipped with a clear error instead of opening on top of the current one. And because a configured `Terminate-WindowsTerminalTabs` action with `-OnlyCurrent` or `-IncludeCurrent` ends the process via `[Environment]::Exit` - which skips `finally` blocks - the elapsed summary is printed and stuck keyboard modifiers are released before control passes to that action.

| Parameter          | Description                                                                                                                                                                                                                                                                         |
| ------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Workspace`       | One or more workspace names to open. Omit to show the selection menu, where Enter opens `Configuration.DefaultWorkspace` (or cancels, when no usable default is configured).                                                                                                         |
| `-Project`         | Optional project name(s) forwarded to the `Open-Project` action within the workspace. Skips the up-front project menu and selects the `Project` scopes, `ProjectParameters` rows and layout `ProjectOverrides` for these projects (several apply in the order given, the later wins). |
| `-Alongside`       | Opens the workspace on new virtual desktop(s) added to the right of existing ones, so multiple workspaces coexist. Always relaunches in a new Windows Terminal window; the workspace's terminal tabs open in that window (`-InSameShell` is forced on terminal-opening actions). Forwarded to every action that declares the parameter - see below.     |
| `-ExtraArgs`       | Every remaining argument, parsed as `-Name Value` / `-Switch` and forwarded to the actions (a configured `Parameters` value wins). Not passed by name: `-VSCodeWorkspace` and a templated workspace's `-<TemplateVariable>` arrive through it. |
| `-VSCodeWorkspace` | (Through `-ExtraArgs`.) Opens `<name>.code-workspace` (from `VSCode\Workspaces`) in place of the project folder. Pass a bare `-VSCodeWorkspace` for a selection menu; omit it to use the `DefaultVSCodeWorkspaces` config entry (if any) or normal folder behaviour. |

**Alongside is forwarded to the actions, not just to the layout.** Alongside changes *what* an action may work with, not only where its windows land: the layout pass positions solely the windows this open created and refuses every handle captured beforehand. A count-based opener therefore has to know. `Open-Workspace` sets `-Alongside` on each action's parameters and lets `Get-FilteredParams` drop it from the ones that do not declare it, so [`Open-Browser -Instances N`](../modules/application.md#open-browser) switches from "ensure N windows exist" to "open N **new** windows". Without it, a workspace such as `Example` (33 identical `Browser` layout entries) opened alongside was starved by exactly the number of browser windows that happened to be open, and got worse on every rerun.

```powershell
# Interactive workspace selection menu (Enter = Configuration.DefaultWorkspace)
Open-Workspace

# Open a specific workspace by name
Open-Workspace MyWorkspace

# Open a workspace and select the project to open within it
Open-Workspace MyWorkspace MyProject

# Templated workspace: the template variable Repository is OtherGroup for this open only
Open-Workspace MyProject -Repository OtherGroup

# Open two workspaces in order, the second on desktops to the right in its own window
Open-Workspace MyWorkspace, OtherWorkspace

# Open every workspace of the group Work
Open-Workspace Work

# Open another workspace on new desktops alongside the current one
# (relaunches in a new shell window; its terminal tabs open in that window)
Open-Workspace OtherProject -Alongside

# Open a workspace but load a .code-workspace file instead of the project folder
w MyWorkspace -VSCodeWorkspace MyVSCodeWorkspace

# Verbose diagnostic output
Set-LogLevel Verbose { w MyWorkspace }
```

**See also:** [Open-Project](workflow.md#open-project), [Close-Project](workflow.md#close-project), [Close-Workspace](#close-workspace), [Open-Browser](../modules/application.md), [Open-ProjectSwagger](#open-projectswagger), [Save-WorkspaceState](#save-workspacestate), [Start-AlongsideWorkspace](#start-alongsideworkspace), [Resolve-WorkspaceActions](#resolve-workspaceactions), [Resolve-WorkspaceTemplate](helper.md#resolve-workspacetemplate), [Merge-LayoutProjectOverrides](window.md#merge-layoutprojectoverrides)

## [Read-WorkspaceBenchmark](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Read-WorkspaceBenchmark.ps1)

- **Description:** The read side of the benchmark file, shared by [Get-WorkspaceBenchmark](#get-workspacebenchmark) and [Measure-WorkspaceOpen](#measure-workspaceopen) so the two can never disagree about a row. Reads `WorkspaceBenchmark.csv` ([Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath), or `-BenchmarkPath`) and returns every row as an object with typed numbers - the seconds columns as doubles, `Attempts` as an int, parsed culture-invariant exactly as [Write-WorkspaceBenchmark](#write-workspacebenchmark) wrote them, an unparseable cell reading as `0`, a row written before the `Source` column existed reading with an empty `Source` - sorted by `Timestamp`, with rows written within the same second kept in file order. A file that does not exist yet reads as an empty result; a file that cannot be read throws, so the caller decides how to report it. No filtering, no title, no warning: the callers add those.
- **Parameters:** -BenchmarkPath
- **Usage:** `Read-WorkspaceBenchmark | Where-Object Workspace -eq MyWorkspace | Select-Object -Last 1`, `@(Read-WorkspaceBenchmark).Count`

**See also:** [Get-WorkspaceBenchmark](#get-workspacebenchmark), [Measure-WorkspaceOpen](#measure-workspaceopen), [Write-WorkspaceBenchmark](#write-workspacebenchmark), [Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath)

## [Read-WorkspaceOpenMeasurement](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Read-WorkspaceOpenMeasurement.ps1)

- **Description:** The read side of the experiment result file, shared by [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement) and your own analysis. Reads `WorkspaceOpenMeasurements.csv` ([Get-WorkspaceOpenMeasurementPath](#get-workspaceopenmeasurementpath), or `-ResultPath`) and returns every row [Measure-WorkspaceOpen](#measure-workspaceopen) wrote as an object with typed values - the seconds columns as doubles, `Round`, `Position` and `Attempts` as ints, `Measured` as a bool, parsed culture-invariant, an unparseable cell reading as `0` (or `$false`) - sorted by `Session` then `Position`, the order the opens ran in. `-Session` keeps one or more sessions. A file that does not exist yet reads as an empty result; a file that cannot be read throws, so the caller decides how to report it.
- **Parameters:** -Session, -ResultPath
- **Usage:** `Read-WorkspaceOpenMeasurement -Session 20260907-135804 | Format-Table Variant, Round, Outcome, TotalSeconds`, `Read-WorkspaceOpenMeasurement | Group-Object Session | Select-Object Name, Count`

**See also:** [Get-WorkspaceOpenMeasurement](#get-workspaceopenmeasurement), [ConvertTo-WorkspaceOpenSummary](#convertto-workspaceopensummary), [Measure-WorkspaceOpen](#measure-workspaceopen), [Read-WorkspaceBenchmark](#read-workspacebenchmark)

## [Register-StartupTaskPromptCheck](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Register-StartupTaskPromptCheck.ps1)

- **Description:** Makes an open shell run its once-a-day startup tasks at its first prompt after the day starts. A startup task with the `TerminalOpen` trigger and `Frequency = "OncePerDay"` runs in the first shell opened each day; a shell that was already open when the day began - a terminal left open overnight, a machine woken from sleep - never opens again, and this function makes such a shell look again at its next prompt. It wraps the current global `prompt` function (the Oh My Posh prompt, or whatever the profile defined) with [Invoke-StartupTaskPromptCheck](#invoke-startuptaskpromptcheck) and records the original plus the next day boundary in `$global:WinuXStartupTaskPrompt`: the earliest moment at which one of those tasks starts a new day (its `DayStartHour`, today or tomorrow). Until then every prompt costs one time comparison; the first prompt after it runs [Invoke-StartupTasks](#invoke-startuptasks) `-Trigger TerminalOpen`, which decides for real (stamp, lock), and moves the boundary on. Does nothing when no valid, enabled task in this machine's scope ([Get-StartupTaskDefinitions](#get-startuptaskdefinitions)) has `TerminalOpen` with `OncePerDay` - every other frequency is only checked when a shell starts - and nothing in a shell that belongs to a startup task. Calling it again (`Reload-PowerShellProfile`) never wraps the prompt twice: an already wrapped prompt only gets its boundary refreshed, and a prompt the profile defined again is wrapped afresh. The profile calls it from the idle-time hook (startup stage `StartupTasks`), right before `Invoke-StartupTasks -Trigger TerminalOpen`.
- **Usage:** `Register-StartupTaskPromptCheck`

```powershell
# From now on, the first prompt after the next day starts runs the once-a-day tasks
Register-StartupTaskPromptCheck

# When will this shell look again?
$global:WinuXStartupTaskPrompt.NextCheck
```

**See also:** [Invoke-StartupTaskPromptCheck](#invoke-startuptaskpromptcheck), [Invoke-StartupTasks](#invoke-startuptasks), [Test-StartupTaskDue](#test-startuptaskdue), [Reload-PowerShellProfile](system.md#reload-powershellprofile)

## [Resolve-DockerComposeStackPath](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Resolve-DockerComposeStackPath.ps1)

- **Description:** The one place a `Configuration.DockerComposeFiles` entry becomes a file path: a rooted value is used as-is, a relative one is joined under `MachineSpecificPaths.DockerDirectory`. Returns `$null` for a name that is not a configured stack, so callers can branch without reading the map themselves, and it deliberately does not check that the file exists - [Start-Containers](#start-containers) reports a missing file per stack and [DockerWizard](#dockerwizard) turns a missing file into a failed start, and those two messages are not interchangeable.
- **Parameters:** -Name
- **Usage:** `Resolve-DockerComposeStackPath -Name "PostgreSQL"`, `Resolve-DockerComposeStackPath MyStack`

The rooted/relative split is what lets a stack live anywhere - a centralized compose file shipped in the repository's `Docker` directory, or a project's own compose file elsewhere on disk. It used to exist twice: correctly inside a private scriptblock in [Start-Containers](#start-containers), and not at all in [Resolve-ProjectDockerCompose](#resolve-projectdockercompose), which joined unconditionally and so turned every absolute entry into `<DockerDirectory>\<absolute path>`. Both callers now resolve through this function, so a stack registered by absolute path works identically whether it is started on its own or pulled in by [Run-Project](helper.md#run-project).

| Parameter | Description |
| --------- | ----------- |
| `-Name`   | Stack name to resolve - a key of `Configuration.DockerComposeFiles`. Mandatory, positional. |

```powershell
Resolve-DockerComposeStackPath -Name "PostgreSQL"   # <RepoRoot>\Docker\docker-compose.postgresql.yml
Resolve-DockerComposeStackPath MyStack              # D:\Stacks\compose.yml (absolute entry, used as-is)

$composeFile = Resolve-DockerComposeStackPath -Name $stackName
if (-not $composeFile) { Write-LogWarning "No such stack!" }
```

**See also:** [Start-Containers](#start-containers), [Resolve-ProjectDockerCompose](#resolve-projectdockercompose), [DockerWizard](#dockerwizard)

## [Resolve-ProjectDockerCompose](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Resolve-ProjectDockerCompose.ps1)

- **Description:** The single place that knows which Docker Compose source a runnable project's database containers come from. Looks up the project's `RunnableProjectMappings` entry, resolves the database provider (prompting via `Resolve-Selection` when several are configured), and decides whether Docker is required: the mapping sets `UsesDocker`, or the provider names a stack in `Configuration.DockerComposeFiles`, or the provider is Oracle (project-local compose file). Returns `$null` when the project needs no Docker, and also - after logging an error - when it has no `RunnableProjectMappings` entry, no provider is picked from the menu, or the project-local branch finds no `ProjectTerminals` `BasePath` whose `Root` resolves in `MachineSpecificPaths`.
- **Parameters:** -ProjectName, -DatabaseProvider
- **Usage:** `Resolve-ProjectDockerCompose -ProjectName "MyProject"`, `Resolve-ProjectDockerCompose -ProjectName "MyProject" -DatabaseProvider "PostgreSQL"`

Extracted from `Run-Project`, which used to inline this resolution between its project menu and its terminal-tab logic. `Run-Project` calls it behind its optional Docker step (see [Resolve-RunProjectSteps](helper.md#resolve-runprojectsteps)); `Start-Containers` does not need it - it works directly on the `DockerComposeFiles` entries. The stack path itself comes from [Resolve-DockerComposeStackPath](#resolve-dockercomposestackpath), so an absolute entry is honored here exactly as it is in `Start-Containers`.

A mapping that sets `UsesDocker` without naming a provider always takes the project-local branch: the project owns its whole stack, its compose file lives at its own root, and a same-named `DockerComposeFiles` entry (if any) exists only so `Start-Containers` can offer that stack on its own.

The result carries the resolved provider and exactly one of the two compose shapes `DockerWizard` accepts:

```powershell
[PSCustomObject]@{
    Provider           = "PostgreSQL"
    ComposeFilePath    = "<RepoRoot>\Docker\docker-compose.postgresql.yml"  # centralized compose file
    ComposeProjectPath = $null                                              # or the project root (project-local branch)
}
```

| Parameter           | Description                                                                          |
| ------------------- | -------------------------------------------------------------------------------------- |
| `-ProjectName`      | Name of the runnable project to resolve (a `RunnableProjectMappings` entry). Mandatory. |
| `-DatabaseProvider` | Optional provider to use; skips the provider menu when given.                          |

```powershell
# Resolve a project's compose source (may prompt for the provider)
Resolve-ProjectDockerCompose -ProjectName "MyProject"

# Resolve non-interactively for a known provider
Resolve-ProjectDockerCompose -ProjectName "MyProject" -DatabaseProvider "PostgreSQL"
```

**See also:** [Start-Containers](#start-containers), [DockerWizard](#dockerwizard), [Resolve-DockerComposeStackPath](#resolve-dockercomposestackpath), [Run-Project](helper.md#run-project)

## [Resolve-SwaggerBrowserGroup](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Resolve-SwaggerBrowserGroup.ps1)

- **Description:** Resolves the `Swagger` browser group for a project so it can be handed to `Open-Browser`. Maps a project name to its entry in the `BrowserGroups` `Swagger` group (case-insensitive match on the entry's `Name`) and returns that group name. By default it also checks whether the project's Swagger tab is already open and returns `$null` when it is, so callers never open a duplicate. That check is **probe-driven**: a short TCP connect to the Swagger URL's host and port ([Test-TcpPortReachable](helper.md#test-tcpportreachable)) decides its mode. Returns `$null` when the project has no `Swagger` entry, no project name is supplied, or the tab is already open. Called by [Open-ProjectSwagger](#open-projectswagger), the opt-in workspace action.
- **Parameters:** -Project, -Browser, -CachedBrowserWindows, -SkipDuplicateCheck
- **Usage:** `Resolve-SwaggerBrowserGroup -Project "MyProject"`, `Resolve-SwaggerBrowserGroup -Project $selectedProjects -Browser "Firefox"`, `Resolve-SwaggerBrowserGroup -Project "MyProject" -SkipDuplicateCheck`

The two probe outcomes:

- **Backend up** - strict title matching via `Test-BrowserGroupAlreadyOpen`, which requires a failed-load window to carry host/port evidence before it counts as this group. A stale error tab from another project therefore cannot suppress a live Swagger tab.
- **Backend down** - the strict check still runs first (it catches a stale but still-loaded "Swagger UI" tab whose backend has since died), and then **any** window matching `BrowserGroupMatching.Matching.ProblemLoadingPagePattern` counts as the tab being open. A failed load renders a generic title - Firefox's bare "Problem loading page" names no host or port - so the strict check can never claim it, and without this every re-run of the workspace stacked another error tab. With no failed-load window present the group is still returned, so a first open (including a deliberate problem-page placeholder that reserves a window-layout zone) behaves exactly as before.

`-Project` accepts an array and uses the first non-empty element. `-Browser` defaults to `Universal.DefaultBrowser`; with neither given nor configured, the already-open check and the probe are skipped and the group name is returned as-is. An entry with no `Url` is likewise returned without a check. `-CachedBrowserWindows` forwards a pre-fetched window list to both the duplicate check and the failed-load scan, so neither re-enumerates windows. `-SkipDuplicateCheck` returns the resolved group name without the already-open check **or the probe** (the pure config lookup). A Swagger lookup failure is logged and treated as "no group", so it never aborts the workspace.

| Parameter               | Default                    | Description                                                                                        |
| ----------------------- | -------------------------- | -------------------------------------------------------------------------------------------------- |
| `-Project`              | -                          | Project name to map; an array is accepted and the first non-empty element is used. Mandatory.      |
| `-Browser`              | `Universal.DefaultBrowser` | Browser used for the already-open check.                                                           |
| `-CachedBrowserWindows` | -                          | Pre-fetched window handle list reused by `Test-BrowserGroupAlreadyOpen` and the failed-load scan.  |
| `-SkipDuplicateCheck`   | `$false`                   | Returns the resolved group name without the already-open check or the backend probe (pure config lookup). |

```powershell
# Resolve a project's Swagger group (or $null if it has none / is already open)
$group = Resolve-SwaggerBrowserGroup -Project "MyProject"
if ($group) { Open-Browser $group }

# Pure config lookup, skipping the window/duplicate check
Resolve-SwaggerBrowserGroup -Project "MyProject" -SkipDuplicateCheck
```

**See also:** [Open-ProjectSwagger](#open-projectswagger), [Open-Workspace](#open-workspace), [Open-Browser](application.md#open-browser), [Test-BrowserGroupAlreadyOpen](application.md#test-browsergroupalreadyopen), [Test-TcpPortReachable](helper.md#test-tcpportreachable)

## [Resolve-TrackedWorkspaceWindow](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Resolve-TrackedWorkspaceWindow.ps1)

- **Description:** Finds the live window a workspace tracker record refers to, returning `@{ Window; Exact }` (`Exact` is `$true` for a live-handle match) or `$null`. The ladder: exact handle; then same `ProcessId` + `ProcessName` only when that process has exactly one live window (the Electron recreate case - a multi-window process gives no way to tell which window is the recorded one); then same `ProcessName` + exact `Title`. Windows Terminal records resolve by handle only, and a record naming no process is never re-resolved. Shared by [Close-Workspace](#close-workspace) and [Get-WorkspaceOpenProtection](#get-workspaceopenprotection).
- **Parameters:** -Record, -LiveWindows
- **Usage:** `Resolve-TrackedWorkspaceWindow -Record $record -LiveWindows (Get-WindowHandle)`

## [Resolve-WorkspaceActions](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Resolve-WorkspaceActions.ps1)

- **Description:** Resolves one workspace's configured `WorkspaceActions` entries for this machine and the selected project(s) - which ones run, and with which parameters - through six optional per-action keys. Two **scope** keys decide whether an action runs: `Machine = "PC/Work"` is matched against the detected machine type (`$global:MachineType`), exactly like the `TaskbarConfiguration` rows and the app CSVs' `Machine` column - for identity-shaped actions such as a Work-only `Open-Outlook`; `LayoutMachine = "Laptop/Work"` is matched against the layout set [Get-LayoutMachineType](window.md#get-layoutmachinetype) resolves (a non-empty `LayoutMachineTypeOverrides` entry, else `SmallDisplayMachineType` on a small display, else the detected type) - the set `Set-WorkspaceWindowLayout` reads the layout file from. Two **table** keys vary an action that runs everywhere: `MachineParameters = @{ "<scope>" = @{ ... } }` and `LayoutMachineParameters = @{ "<scope>" = @{ ... } }` hold, per machine scope, the parameters that differ, and every row covering this machine is deep-merged over a copy of `Parameters` - so `@{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") }; LayoutMachineParameters = @{ PC = @{ Instances = 2 } } }` opens two windows on the PC's own layout set and one everywhere else, including on the PC while it is redirected to another set. Scopes and row keys take the scope string [Test-MachineTypeScope](bootstrap.md#test-machinetypescope) understands (`All`, one type, or several separated by `/`; an array of tokens works for the scope keys); an absent or blank scope means every machine, an action runs only when both scopes match, and a parameter a row sets to `$null` is removed. Two **project** keys follow the same pattern for the project(s) the workspace is opened with (`-Project`: the command line, the up-front project menu, or the workspace's fixed `Open-Project` project - see `Open-Workspace`): `Project = "MyProject/OtherProject"` runs the action only when one of those projects is selected (`All` or absent = always; with no project selected only an `All` scope runs), and `ProjectParameters = @{ "<project scope>" = @{ ... } }` is merged over `Parameters` with the same rules as `MachineParameters`, after the two machine tables (a project is the most specific statement about an open) - the `All` row first, then, for each selected project in selection order, the other rows covering it alphabetically, so with several selected projects the later project wins. Project tokens are validated against the `ProjectActions` names; an unknown token is reported through `Write-LogError` and never matches. Entries come back in configured order, unchanged unless a table applied. Called by [Open-Workspace](#open-workspace) before anything runs and by [Measure-WorkspaceOpen](#measure-workspaceopen) before its pre-checks.
- **Parameters:** -Actions, -Workspace, -MachineType, -LayoutMachineType, -Project, -Configuration
- **Usage:** `Resolve-WorkspaceActions -Actions (Get-OrderedEntry $Configuration.WorkspaceActions 'Gaming') -Workspace 'Gaming'`, `Resolve-WorkspaceActions -Actions $actions -Workspace 'Server' -MachineType 'Laptop' -LayoutMachineType 'Laptop'`, `Resolve-WorkspaceActions -Actions $actions -Workspace 'Client' -Project 'MyProject'`

**Why two keys.** Most machine-typed things in WinuX describe the machine's identity, and `Machine` covers those. Window arrangement describes its **monitors**, which is why the layouts can be redirected to another set without changing the machine type ([Layout Set Overrides](../configuration/configuration-reference.md#layout-set-overrides)). An action that exists to produce windows for the layout - a browser opened twice so two zones can be filled - has to follow that redirect too, or the desktop running on a single screen opens two windows for a layout that wants one. `LayoutMachine` follows it; `Machine` does not. The `Machine` scope of a PC redirected to the Work layouts is still `PC`, so a Work-only `Open-Outlook` stays closed there while a `LayoutMachine = "Work"` browser opener runs.

**Varying an action instead of duplicating it.** The scope keys include or exclude a whole entry, which for an action that differs only in one parameter means writing it twice. The tables are the `MachineOverrides` idea applied to one action: `Parameters` is the default, a row is the difference for the machines its key covers. Rows are matched like scopes (`MachineParameters` against the detected type, `LayoutMachineParameters` against the layout set, with the same token rules), and every matching row is deep-merged over a **copy** of `Parameters` - nested hashtables merge key by key, everything else is replaced - in a fixed order: the `All` row first (the table's default row), then the other matching rows alphabetically, `MachineParameters` before `LayoutMachineParameters`, so a display-shaped value wins over an identity-shaped one (the layout set is the more specific statement about the machine as it is running now, and a window count has to agree with the layout file that will actually be read). A parameter a row sets to `$null` is removed, which is how a machine drops a parameter as well as changes one; an explicit `$null` would otherwise be bound by the action, and a present key would keep `Open-Workspace` from filling in a command-line value. Only top-level parameters are removed that way. The configured entry is never modified: an entry with a table comes back as a new hashtable carrying the merged `Parameters` and every other key except the tables, an entry without tables comes back as the same object. A table that is not a hashtable, or a row that is not one, is reported with the workspace, action and table named and ignored. Tables were chosen over per-parameter maps (`Instances = @{ PC = 2; Default = 1 }`) because a parameter's value can legitimately be a hashtable, so a map would need a marker to be told apart, and because one row per machine keeps everything that differs on one machine in one place.

**Tokens are validated, never guessed.** `Machine` tokens (and `MachineParameters` row keys) must exist in `ValidMachineTypes`. `LayoutMachine` tokens (and `LayoutMachineParameters` row keys) may additionally be any non-empty `LayoutMachineTypeOverrides` value or the `SmallDisplayMachineType`, because a layout set such as `Temp` is not a machine type and has no `ValidMachineTypes` entry (`Test-MachineTypeScope -AdditionalValidTypes`). A token that is neither is reported through `Write-LogError` with the workspace and action named (`WorkspaceActions.MyWorkspace [Open-Browser]`, `WorkspaceActions.MyWorkspace [Open-Browser].LayoutMachineParameters` for a row) and contributes nothing to the match, so a typo can never silently skip or keep an action or a row. A blank scope string is treated as `All` rather than reported - the key is optional. Because the scope check runs first, an action that does not run on this machine never reports table problems.

**Lazy and cheap.** `Get-LayoutMachineType` is called at most once per resolution, and only when some entry actually carries `LayoutMachine` or `LayoutMachineParameters` and `-LayoutMachineType` was not supplied; a workspace without those keys costs nothing beyond the machine-type lookup. Without the Window module the layout set falls back to the detected machine type. `ProjectActions` is read at most once, and only when some entry carries `Project` or `ProjectParameters`. When a non-empty list resolves to nothing, one warning names the machine type (and, when it was consulted, the layout set) that excluded every action (`every action is scoped to another machine or project`); `Open-Workspace` then skips the workspace like an unconfigured one instead of recording an open that produced nothing, and `Measure-WorkspaceOpen` refuses to measure it.

| Parameter            | Type     | Default                 | Description                                                                                                                                     |
| -------------------- | -------- | ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `-Actions`           | object[] | -                       | The configured entries of one workspace (`Get-OrderedEntry $Configuration.WorkspaceActions <name>`); hashtables or objects. Null or empty resolves to an empty array. |
| `-Workspace`         | string   | -                       | The workspace name, used in the debug, warning and unknown-token messages.                                                                       |
| `-MachineType`       | string   | `$global:MachineType`   | The detected machine type the `Machine` scopes and `MachineParameters` rows are matched against.                                                 |
| `-LayoutMachineType` | string   | resolved on demand      | The layout set the `LayoutMachine` scopes and `LayoutMachineParameters` rows are matched against. Omit it to have `Get-LayoutMachineType` resolve it when an entry needs it. |
| `-Project`           | string[] | -                       | The selected project(s) the `Project` scopes and `ProjectParameters` rows are matched against, in selection order. Omit it (or pass nothing) when no project is selected. |
| `-Configuration`     | hashtable | `$global:Configuration` | Where `LayoutMachineTypeOverrides` and `SmallDisplayMachineType` are read from for the extra valid tokens, and the `ProjectActions` names for the project tokens; `Measure-WorkspaceOpen` hands over its own. |

```powershell
# One workspace: one Google window everywhere, two on the PC's own layout set, Outlook only at work
$actions = @(
    @{ Action = "Open-Steam" }
    @{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") }; LayoutMachineParameters = @{ PC = @{ Instances = 2 } } }
    @{ Action = "Open-Outlook"; Machine = "Work" }
    @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "Gaming" } }
)
Resolve-WorkspaceActions -Actions $actions -Workspace "Gaming"
# On a PC whose layout set is Work: three entries - Outlook is skipped, the browser opener has no Instances

# Resolve for an explicit machine type and layout set without touching the live machine
Resolve-WorkspaceActions -Actions $actions -Workspace "Gaming" -MachineType "PC" -LayoutMachineType "PC"
# The browser opener now carries Instances = 2

# Drop a parameter on some machines and change another, in one entry
@{ Action = "Open-Project"; Parameters = @{ Project = "Client"; RunApp = $true }; MachineParameters = @{ "Laptop/Work" = @{ RunApp = $null; Project = "ClientLite" } } }

# Per project: AI everywhere, plus the project's docs group for MyProject; DBeaver only for two projects
$actions = @(
    @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI") }; ProjectParameters = @{ MyProject = @{ Groups = @("AI", "MyProjectDocs") } } }
    @{ Action = "Open-DBeaver"; Project = "MyProject/OtherProject" }
)
Resolve-WorkspaceActions -Actions $actions -Workspace "Client" -Project "MyProject"
# Open-Browser opens AI and MyProjectDocs, Open-DBeaver runs; with -Project "ThirdProject" only Open-Browser -Groups AI runs
```

**See also:** [Open-Workspace](#open-workspace), [Measure-WorkspaceOpen](#measure-workspaceopen), [Test-MachineTypeScope](bootstrap.md#test-machinetypescope), [Get-LayoutMachineType](window.md#get-layoutmachinetype), [Set-WorkspaceWindowLayout](window.md#set-workspacewindowlayout), [Workspace Actions](../configuration/configuration-reference.md#workspace-actions)

## [Save-WorkspaceState](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Save-WorkspaceState.ps1)

- **Description:** Records what an `Open-Workspace` invocation actually opened, so [Close-Workspace](#close-workspace) can close it. Called once per workspace after its actions have run; delegates the before/after diff to [Get-WorkspaceOpenDelta](#get-workspaceopendelta) and the file format to [Format-WorkspaceStateContent](#format-workspacestatecontent).
- **Parameters:** -Workspace, -ExistingWindowHandles, -ExistingTerminalTabs, -PreCapturedTerminalTabs, -DesktopOffset, -Alongside, -AdoptUnclaimed, -Append, -PreserveEntry, -ProtectedWindowHandles, -ShellWindowHandle, -PreviousEntry, -Entry, -StatePath
- **Usage:** `Save-WorkspaceState -Workspace 'Server' -ExistingWindowHandles $before -ExistingTerminalTabs $tabsBefore`, `Save-WorkspaceState -Entry $survivingEntries`

Deriving ownership from the delta rather than from `WorkspaceActions` is the whole point: a single-instance application is only ever recorded against the open that actually launched it, whereas a config-derived record would list it under every workspace that names it.

A plain open **replaces** the file - it reset the virtual desktops, so no earlier open survives it. Every `-Alongside` open **appends**, including for a name that is already tracked, because that is a genuinely separate instance with its own windows. `-Append` does the same without `-Alongside`, for a caller that records several workspaces of one plain open. `Open-Workspace a, b` does not need it: the first workspace replaces the file, and the later ones are `-Alongside` opens. A plain open that is **preserving** live alongside workspaces (see [Get-WorkspaceOpenProtection](#get-workspaceopenprotection)) seeds the replaced file with their entries via `-PreserveEntry` - the plain non-`-Append` path only, because an appending save reads the file back and it already holds them - and forwards `-ProtectedWindowHandles` to the delta so adoption can never claim a preserved workspace's windows or terminal tabs.

Writing is **best-effort**. Any failure is logged as a warning and swallowed, because a snapshot write must never fail an otherwise successful workspace open; the cost is that `Close-Workspace` reports that workspace as untracked. The state directory is created on demand.

Two parameter sets: `Record` builds an entry from a pre-open capture, `Entries` writes an explicit set - used by `Close-Workspace` to persist what remains open after a teardown, and by `Kill-All` to clear the tracker (`-Entry @()`).

| Parameter                | Type      | Description                                                                                                       |
| ------------------------ | --------- | ----------------------------------------------------------------------------------------------------------------- |
| `-Workspace`             | string    | Name of the workspace this entry belongs to. Mandatory in the `Record` set.                                         |
| `-ExistingWindowHandles` | object    | Handles that existed before the open (`HashSet[IntPtr]`, raw values, or objects exposing `.Handle`).                 |
| `-ExistingTerminalTabs`  | hashtable | The pre-open `Get-TerminalTabSnapshot` (window handle -> tab titles).                                               |
| `-PreCapturedTerminalTabs` | hashtable | The matching after snapshot, taken while the terminal was still on the visible desktop. Forwarded to `Get-WorkspaceOpenDelta`, which otherwise reads it itself and pays a desktop round trip. |
| `-DesktopOffset`         | int       | Desktop offset the open used (`0` normally, `+N` for `-Alongside`). Recorded for context.                            |
| `-Alongside`             | switch    | The open was alongside existing desktops; also switches the write from replace to append.                            |
| `-AdoptUnclaimed`        | switch    | Forwarded to `Get-WorkspaceOpenDelta`. First workspace of a plain run only.                                          |
| `-Append`                | switch    | Add to the tracker instead of replacing it, without implying `-Alongside`.                                           |
| `-PreserveEntry`         | object[]  | Preserved alongside entries to carry forward through a plain (replacing) save. Seeded ahead of the new record on the plain non-`-Append` path only. |
| `-ProtectedWindowHandles` | object   | Handles of preserved alongside workspaces, forwarded to `Get-WorkspaceOpenDelta` so adoption never claims them.       |
| `-ShellWindowHandle`     | int64     | Handle of the terminal window the open was typed in, forwarded to `Get-WorkspaceOpenDelta`. `0` when not known.       |
| `-PreviousEntry`         | object[]  | The entries this workspace had before a plain open of it, forwarded to `Get-WorkspaceOpenDelta`.                      |
| `-Entry`                 | object[]  | Write exactly these entries, replacing the file. Mandatory in the `Entries` set; pass `@()` to clear the tracker.     |
| `-StatePath`             | string    | Full path to the state file. Defaults to [Get-WorkspaceStatePath](#get-workspacestatepath).                          |

```powershell
# Record what an open produced (what Open-Workspace does internally)
Save-WorkspaceState -Workspace 'Server' -ExistingWindowHandles $before -ExistingTerminalTabs $tabsBefore -AdoptUnclaimed

# Keep only the workspaces that are still open (what a teardown does)
Save-WorkspaceState -Entry $survivingEntries

# Clear the tracker outright (what Kill-All does)
Save-WorkspaceState -Entry @()
```

**See also:** [Get-WorkspaceOpenDelta](#get-workspaceopendelta), [Get-WorkspaceState](#get-workspacestate), [Format-WorkspaceStateContent](#format-workspacestatecontent), [Close-Workspace](#close-workspace), [Kill-All](system.md#kill-all)

## [Start-AlongsideWorkspace](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Start-AlongsideWorkspace.ps1)

- **Description:** Runs `Open-Workspace -Alongside` in a new Windows Terminal window. Internal helper of [Open-Workspace](#open-workspace), for an `-Alongside` open and for the next workspaces of a list. The window gets an ID chosen here, which the new shell receives as `WT_WINDOW_ID`, so that every tab the workspace opens goes to exactly this window. The command also marks the shell (`OPEN_WORKSPACE_ALONGSIDE_SHELL`), so that it opens the workspace instead of starting yet another window, hands over the start time (`OPEN_WORKSPACE_START_UTC`) and clears an inherited `WT_PROJECT_TAB`. With `-TimeoutSeconds` it waits until the new window is there, which a caller needs when its own shell is about to end. Returns `$false` when the window did not come up in time, after an error and the command to open the workspaces by hand; otherwise `$true`. Reads no configuration.
- **Parameters:** -Workspace, -Project, -ExtraArgs, -StartUtc, -TimeoutSeconds
- **Usage:** `Start-AlongsideWorkspace -Workspace 'Server'`, `Start-AlongsideWorkspace -Workspace 'MyProject', 'MyRepo' -TimeoutSeconds 10`

| Parameter         | Description                                                                                              |
| ----------------- | -------------------------------------------------------------------------------------------------------- |
| `-Workspace`      | The workspaces to open, in order. Without any the new shell shows the menu.                              |
| `-Project`        | The projects to pass on.                                                                                 |
| `-ExtraArgs`      | The remaining arguments, as `Open-Workspace` received them.                                              |
| `-StartUtc`       | When the open began, so that the duration it reports counts from there. Defaults to now.                 |
| `-TimeoutSeconds` | Wait up to this long for the new window. `0` (the default) does not wait.                                |

**See also:** [Open-Workspace](#open-workspace), [Format-WorkspaceInvocation](#format-workspaceinvocation), [Open-Terminal](application.md#open-terminal)

## [Start-Containers](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Start-Containers.ps1)

- **Description:** Starts (or stops) the Docker Compose stacks registered in `Configuration.DockerComposeFiles`, without running any project - so tools like DBeaver can connect while the project APIs/UIs stay closed. The stacks are shared by design (every PostgreSQL project talks to the same centralized containers), so the unit of control is the compose file itself, not a project: with a single configured stack the command is a pure on/off switch and asks nothing; with several, a multi-select menu is shown. After a successful start the compose file's published host ports are printed, so the connection target is obvious. Needs `docker` on PATH: when it is missing, [Confirm-ExternalTool](application.md#confirm-externaltool) offers to install it and the command carries on after a Yes; otherwise it stops with the install command.
- **Parameters:** -Name, -Stop, -Down
- **Usage:** `Start-Containers`, `Start-Containers PostgreSQL`, `Start-Containers -Stop`, `Start-Containers -Stop -Down`

Stack values are resolved by [Resolve-DockerComposeStackPath](#resolve-dockercomposestackpath): relative to `MachineSpecificPaths.DockerDirectory`, absolute paths used as-is, so any compose file on disk can be registered (`Redis = "docker-compose.redis.yml"`, `MyStack = "D:\Stacks\compose.yml"`) - the mechanism is not database-specific. `-Stop` runs `docker compose stop` (containers kept, fast to resume); adding `-Down` runs `docker compose down` instead (containers and network removed, volumes kept). Docker Desktop itself stays running either way - that is [DockerWizard](#dockerwizard) `-Stop`'s job.

It also works as a workspace/project action, e.g. `@{ Action = "Start-Containers" }`, for workspaces that want the database up without the servers.

| Parameter | Description                                                                                              |
| --------- | ---------------------------------------------------------------------------------------------------------- |
| `-Name`   | Stack name(s) from `DockerComposeFiles`. Omit to start the single configured stack directly, or pick from the menu when several are configured. |
| `-Stop`   | Stops the selected stacks' compose services (`docker compose stop`) instead of starting them.            |
| `-Down`   | With `-Stop`, removes containers and network (`docker compose down`); volumes are kept. Implies `-Stop`. |

```powershell
# One configured stack: just starts it, no menu (menu appears only with several stacks)
Start-Containers

# Or by name
Start-Containers PostgreSQL

# Stop the containers, keep them for a fast resume
Start-Containers -Stop

# Remove the containers and network, keep the volumes (data survives)
Start-Containers -Stop -Down
```

**See also:** [DockerWizard](#dockerwizard), [Docker-Cleanup](#docker-cleanup), [Resolve-DockerComposeStackPath](#resolve-dockercomposestackpath), [Resolve-ProjectDockerCompose](#resolve-projectdockercompose), [Run-Project](helper.md#run-project)

## [Start-StartupTaskShell](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Start-StartupTaskShell.ps1)

- **Description:** Starts the shell a startup task runs in: a terminal tab, or a hidden shell. [Invoke-StartupTask](#invoke-startuptask) calls this for a task whose `Window` is `Tab` or `Hidden`; the new shell runs `Invoke-StartupTask` again with `-Arguments`, this time inline, and reports through the task's result file ([Wait-StartupTaskResult](#wait-startuptaskresult)). This function only starts the shell and never waits for it. `Tab`: [Open-Terminal](application.md#open-terminal) opens a tab in the Windows Terminal window named by `-WindowId`, so the tabs of one startup share a window, and the tab's shell loads the profile as any terminal does. When the task is over the tab closes itself according to `-KeepOpen`: `OnFailure` (default) closes it unless the task failed, was skipped or was handed off, `Never` always closes it, and `Always` leaves it. A task without a `Command` is a plain terminal: its shell is not marked as a task shell, so the tasks of a newly opened terminal run in it as in any other. `Hidden`: `pwsh` starts with no window and `-NonInteractive`, loads the profile without its interactive stages ([New-StartupTaskShellCommand](#new-startuptaskshellcommand) `-LoadProfile`) and exits when the task is over, so nothing in it can ask a question. `-Administrator` starts the shell elevated - `Open-Terminal -Administrator` for a tab, `Start-Process -Verb RunAs` for a hidden shell - which raises the Windows consent dialog unless the caller is elevated already; a declined dialog throws, and `Invoke-StartupTask` reports it as the task's failure.
- **Parameters:** -Name, -Arguments, -Window (Tab, Hidden), -KeepOpen (OnFailure, Always, Never), -Administrator, -WindowId
- **Usage:** `Start-StartupTaskShell -Name MyTask -Arguments @{ Name = "MyTask"; Command = "Open-Workspace MyWorkspace"; Window = "Current"; ResultFile = $resultFile }`, `Start-StartupTaskShell -Name MyTask -Arguments $arguments -Window Hidden`

| Parameter        | Type          | Default        | Description                                                                                                                    |
| ---------------- | ------------- | -------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `-Name`          | `string`      | required       | The task's name, for messages.                                                                                                 |
| `-Arguments`     | `IDictionary` | required       | The parameters the new shell passes to `Invoke-StartupTask`. Must hold `Window = "Current"` and the `ResultFile` the caller waits on. |
| `-Window`        | `string`      | `Tab`          | `Tab` or `Hidden`.                                                                                                             |
| `-KeepOpen`      | `string`      | `OnFailure`    | `OnFailure`, `Always` or `Never`. Only a tab can stay open.                                                                    |
| `-Administrator` | `switch`      | off            | Start the shell elevated.                                                                                                      |
| `-WindowId`      | `string`      | `WinuXStartup` | The Windows Terminal window the tab opens in.                                                                                  |

An `OnFailure` tab closes on `Succeeded`, `NotDue`, `Disabled`, `OutOfScope` and `AlreadyRunning`; any other status leaves it open so its output can be read.

**See also:** [Invoke-StartupTask](#invoke-startuptask), [Wait-StartupTaskResult](#wait-startuptaskresult), [New-StartupTaskShellCommand](#new-startuptaskshellcommand), [Open-Terminal](application.md#open-terminal)

## [Test-StartupCondition](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Test-StartupCondition.ps1)

- **Description:** Waits until a named startup condition is met, or its timeout passes, and returns whether it was met in time. A startup task lists the conditions it needs in `Requires` (the network, a VPN, a service), and each name is an entry of `Startup.Conditions`: `@{ Test; Timeout; Interval }`. `Test` is a command line, and the condition is met when its output is truthy, exactly like the condition of an `if`: `$true`, a non-empty string, a process object. A command that throws, or prints nothing, has not met it; for a program whose exit code is the answer, end the test with `$LASTEXITCODE -eq 0`. Errors the test writes are not shown, and the caller's `$LASTEXITCODE` is put back afterwards. The test runs every `Interval` seconds (default 2) until it is met or `Timeout` seconds (default 60) have passed, announcing the wait once; a `Timeout` of 0 tests once. `-NoWait` tests once whatever the timeout says - what a `TerminalOpen` run does and what `Invoke-StartupTasks -WhatIf` shows. A name with no entry, an entry without `Test` or a test that does not parse is reported and counts as not met, so a typo never lets a task run early. [Invoke-StartupTask](#invoke-startuptask) calls it for every `-Requires` name; the base configuration ships `Network` as the example condition.
- **Parameters:** -Name, -Definitions, -NoWait
- **Usage:** `Test-StartupCondition -Name Network`, `Test-StartupCondition -Name MyVpn -NoWait`

| Parameter      | Type          | Default              | Description                                                                              |
| -------------- | ------------- | -------------------- | ---------------------------------------------------------------------------------------- |
| `-Name`        | `string`      | required             | The condition's name, as written in a task's `Requires`. Positional.                     |
| `-Definitions` | `IDictionary` | `Startup.Conditions` | The conditions to look the name up in: name => `@{ Test; Timeout; Interval }`.           |
| `-NoWait`      | `switch`      | off                  | Test once and return, without waiting for the timeout.                                   |

```powershell
# Configuration.local.psd1 - a condition of your own, next to the shipped Network
Startup = @{
    Conditions = @{
        MyVpn = @{ Test = 'myvpn status *> $null; $LASTEXITCODE -eq 0'; Timeout = 120; Interval = 2 }
    }
}

# Wait up to the configured timeout for the network, and return whether it came up
Test-StartupCondition -Name Network

# Is MyVpn up right now?
Test-StartupCondition -Name MyVpn -NoWait
```

**See also:** [Invoke-StartupTask](#invoke-startuptask), [Invoke-StartupTasks](#invoke-startuptasks), [Get-StartupTaskDefinitions](#get-startuptaskdefinitions), [Test-StartupCondition configuration guide](../configuration/guides/workflow/Test-StartupCondition.md)

## [Test-StartupTaskDue](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Test-StartupTaskDue.ps1)

- **Description:** Tells whether a startup task should run now, given its frequency and its stamp file - the frequency check of [Invoke-StartupTask](#invoke-startuptask), which asks twice: at its gates, and again once it holds the task's lock, because another shell may have finished a run in between. A task writes its stamp file only after a run that succeeded, so a run that failed, was skipped for a condition or never finished is due again at the next trigger, and a missing stamp is always due. `EveryTime` (default) is always due and the stamp is not read. `OncePerBoot` is due when the stamp is older than `-BootTime`; with Windows Fast Startup a shutdown is a hibernation, so the boot time only moves on a restart. `OncePerDay` is due when the stamp is older than the start of the current day - today at `-DayStartHour`:00, or yesterday at that hour while it is still earlier than that - so work past midnight never counts as a new day. `Interval` is due when the stamp is at least `-IntervalHours` old, and an interval of 0 or less is always due.
- **Parameters:** -StampFile, -Frequency (EveryTime, OncePerBoot, OncePerDay, Interval), -DayStartHour, -IntervalHours, -Now, -BootTime
- **Usage:** `Test-StartupTaskDue -StampFile (Join-Path (Get-LogPath -Directory) ".startup-task-MyTask.stamp") -Frequency OncePerDay`, `Test-StartupTaskDue -StampFile $stamp -Frequency Interval -IntervalHours 4`

| Parameter        | Type       | Default                              | Description                                                                          |
| ---------------- | ---------- | ------------------------------------ | ------------------------------------------------------------------------------------ |
| `-StampFile`     | `string`   | required                             | Full path of the task's stamp file (`Logs\.startup-task-<Name>.stamp`).              |
| `-Frequency`     | `string`   | `EveryTime`                          | `EveryTime`, `OncePerBoot`, `OncePerDay` or `Interval`.                              |
| `-DayStartHour`  | `int`      | `6`                                  | The hour (0-23) a new day starts, for `OncePerDay`.                                  |
| `-IntervalHours` | `double`   | `24`                                 | Minimum hours between two successful runs, for `Interval`.                           |
| `-Now`           | `datetime` | the current time                     | The moment to decide for; a parameter so tests need no clock.                        |
| `-BootTime`      | `datetime` | the current time minus the uptime    | When the machine started, for `OncePerBoot`.                                         |

```powershell
# $false when MyTask already succeeded since 06:00 today (or since 06:00 yesterday, before 06:00)
Test-StartupTaskDue -StampFile (Join-Path (Get-LogPath -Directory) ".startup-task-MyTask.stamp") -Frequency OncePerDay

# $true when the last successful run is four hours old or older
Test-StartupTaskDue -StampFile $stamp -Frequency Interval -IntervalHours 4
```

**See also:** [Invoke-StartupTask](#invoke-startuptask), [Register-StartupTaskPromptCheck](#register-startuptaskpromptcheck), [Get-LogPath](logging.md#get-logpath)

## [Test-StartupTaskPending](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Test-StartupTaskPending.ps1)

- **Description:** Tells whether [Invoke-StartupTasks](#invoke-startuptasks) has anything to do for a trigger, without loading the Workflow module - the cheap question a new terminal asks before it pays for the module (whose import pulls in Helper too, measured at 1.0-1.7 s). Returns `$true` when any `Startup.Tasks` entry is not valid (Invoke-StartupTasks reports those every time it runs), or when a valid entry with that trigger is enabled, covers this machine and is due by its own `Frequency`; a `$false` means calling Invoke-StartupTasks would print nothing and start nothing. It decides with the same functions Invoke-StartupTasks uses - [Get-StartupTaskDefinitions](#get-startuptaskdefinitions) for validity and scope, [Test-StartupTaskDue](#test-startuptaskdue) on each task's stamp file in the log directory for the frequency - so the two never disagree. A shell started to run a startup task never has anything pending for `TerminalOpen`. The profile dot-sources it with the few Workflow files it needs and imports the module only on the terminal that has a task to run.
- **Parameters:** -Trigger (SignIn, Unlock, Wake, TerminalOpen), -Configuration, -Now
- **Usage:** `if (Test-StartupTaskPending -Trigger TerminalOpen) { Invoke-StartupTasks -Trigger TerminalOpen }`

**See also:** [Invoke-StartupTasks](#invoke-startuptasks), [Get-StartupTaskDefinitions](#get-startuptaskdefinitions), [Test-StartupTaskDue](#test-startuptaskdue)

## [Test-TerminalTabsAlreadyOpen](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Test-TerminalTabsAlreadyOpen.ps1)

- **Description:** Checks which expected terminal tabs are already open by reading every Windows Terminal window's tab titles via UI Automation - no focus changes, no keystrokes. When UI Automation cannot read a window's tabs, the legacy pass takes over and cycles that window with Ctrl+Tab. Returns a PSCustomObject with `AllOpen` (bool) and `FoundTabs` (array) so callers can decide whether to skip entirely or open only the missing tabs. Reports partially open projects with a list of missing tab names.
- **Parameters:** -ExpectedTabNames, -ProjectName
- **Usage:** `$result = Test-TerminalTabsAlreadyOpen -ExpectedTabNames @("MyProject.Root", "MyProject.DOCS") -ProjectName "MyProject"`

A helper used by project-launching workflows to make terminal setup idempotent. It finds all `WindowsTerminal` windows via `Get-WindowHandle` and reads each window's tab titles through UI Automation (`Get-WindowsTerminalTabTitles`) in one pass per window - no focus stealing, no Ctrl+Tab cycling - matching each title against the expected names. When UI Automation cannot read a window's tabs, the legacy fallback activates that window with `SetForegroundWindow` and walks its tabs with `Ctrl+Tab`, checking up to 20 tabs per window and stopping once it loops back to an already-seen title. It exits early once every expected tab has been found. If all tabs are present it prints a yellow "already open" notice; if only some are present it warns and lists the missing tabs. A title matches when it contains the expected name (an escaped regex match, not an exact comparison). When Windows Terminal is not running (or no windows are found), or the check throws, it safely returns `AllOpen = $false` with an empty `FoundTabs`.

| Parameter           | Description                                                                                               |
| ------------------- | --------------------------------------------------------------------------------------------------------- |
| `-ExpectedTabNames` | Array of tab names to check for (e.g. `@("MyProject.Root", "MyProject.Api", "MyProject.Ui")`). Mandatory. |
| `-ProjectName`      | Project name used in the status / warning messages. Mandatory.                                            |

Returns a `PSCustomObject` with:

- `AllOpen` (bool) - `$true` if every expected tab was found
- `FoundTabs` (array) - the tab names that were found

```powershell
# Check whether all of a project's terminal tabs are already open
$result = Test-TerminalTabsAlreadyOpen -ExpectedTabNames @("MyProject.Root", "MyProject.DOCS") -ProjectName "MyProject"

if ($result.AllOpen) {
    Write-Host "All tabs exist, skipping"
}
elseif ($result.FoundTabs.Count -gt 0) {
    # Open only the tabs that are still missing
    Write-Host "Some tabs open: $($result.FoundTabs -join ', ')"
}
```

## [Wait-StartupTaskResult](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Wait-StartupTaskResult.ps1)

- **Description:** Waits for a startup task that runs in another shell, and returns how it ended. A startup task started in its own tab or hidden shell reports through its result file (`Logs\.startup-task-<Name>.result`, JSON): [Invoke-StartupTask](#invoke-startuptask) writes a `Running` record with the shell's process id once it holds the task's lock, and the final record when the task is over. This function reads that file until one of three things happens. A final record is there: its `Status` and `Reason` are returned. The record says `Running` but the shell is gone: the task closed its own shell - a workspace that ends by closing its terminal tab does exactly that - so it counts as finished, the status is `Ended`, and with `-StampFile` the task's stamp is written, as after a success. Or `-Timeout` seconds pass: the status is `TimedOut`, nothing is stopped, and the task may still finish later and write its own stamp. A record that cannot be read yet (the file is being written) is simply read again. Returns one object with `Name`, `Status`, `Reason` and `ResultFile`. `Invoke-StartupTask` calls it for a `Tab` or `Hidden` run, and [Invoke-StartupTasks](#invoke-startuptasks) at the end of its run for every task it started with `Parallel`.
- **Parameters:** -Name, -ResultFile, -Timeout, -StampFile, -PollMilliseconds
- **Usage:** `Wait-StartupTaskResult -Name MyTask -ResultFile $resultFile -Timeout 120`

The shell counts as alive when a process with the recorded id exists and started when the record says it did (within two seconds) - the start time guards against Windows handing the id to another process.

| Parameter           | Type     | Default  | Description                                                                         |
| ------------------- | -------- | -------- | ----------------------------------------------------------------------------------- |
| `-Name`             | `string` | required | The task's name, for the returned object.                                           |
| `-ResultFile`       | `string` | required | Full path of the task's result file.                                                |
| `-Timeout`          | `double` | `600`    | Seconds to wait; `0` waits without limit.                                           |
| `-StampFile`        | `string` | -        | The task's stamp file, written when the task's shell ended without a final record.  |
| `-PollMilliseconds` | `int`    | `250`    | How often the result file is read (1-60000).                                        |

```powershell
# Wait up to two minutes for MyTask and return its final status
Wait-StartupTaskResult -Name MyTask -ResultFile (Join-Path (Get-LogPath -Directory) ".startup-task-MyTask.result") -Timeout 120
```

**See also:** [Invoke-StartupTask](#invoke-startuptask), [Invoke-StartupTasks](#invoke-startuptasks), [Start-StartupTaskShell](#start-startuptaskshell)

## [Write-WorkspaceBenchmark](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Workflow/Functions/Write-WorkspaceBenchmark.ps1)

- **Description:** Records how long one workspace open took and where the time went: appends a row to the workspace benchmark file ([Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath)) and prints a one-line `Timing [Workspace] =>` summary. [Open-Workspace](#open-workspace) calls it once per workspace, when `Configuration.WorkspaceBenchmark.Enabled` is set, with the seconds each configured action took and the phase record `Set-WorkspaceWindowLayout` published ([Get-WorkspaceLayoutTimings](window.md#get-workspacelayouttimings)). The row carries the timestamp, workspace, mode (`Plain` or `Alongside`), the `Source` (empty for an everyday open; `Measure-WorkspaceOpen` stamps its session through `Configuration.WorkspaceBenchmark.Source`), the layout outcome and attempt count, the total, the seconds spent in the launch actions (`ActionsSeconds`), in the layout action as a whole (`LayoutSeconds`), in each layout phase (`Preamble`, `Desktops`, `FancyZones`, `Wait`, `Normalize`, `Position`, `Snap`, `Verify`, `Retry`, `Save`), the remainder (`OtherSeconds`, the open's own bookkeeping) and the per-action breakdown as `Name=seconds` pairs. Numbers are written culture-invariant, so the file reads the same on a comma-decimal machine. The summary line lists the launch actions, the phases and the remainder above 0.05 s, plus `retries N` when the layout needed more than one attempt and the outcome when it is neither `Applied` nor `NoLayout`. [Open-Workspace](#open-workspace) passes `-Quiet` unless `WorkspaceBenchmark.Display` is `"Line"`. Writing is best-effort: a failure warns and never fails the open. A file from before a column existed is upgraded in place on the next write, every row kept. `-Quiet` suppresses the console line, `-PassThru` emits the row.
- **Parameters:** -Workspace, -TotalSeconds, -ActionTimings, -LayoutTimings, -Alongside, -Source, -BenchmarkPath, -Quiet, -PassThru
- **Usage:** `Write-WorkspaceBenchmark -Workspace MyWorkspace -TotalSeconds 27.5 -ActionTimings @(@{ Action = 'Open-Browser'; Seconds = 0.8 }) -LayoutTimings (Get-WorkspaceLayoutTimings)`, `Write-WorkspaceBenchmark -Workspace MyWorkspace -TotalSeconds 5.3 -Quiet -PassThru`

| Parameter        | Description                                                                                               |
| ---------------- | --------------------------------------------------------------------------------------------------------- |
| `-Workspace`     | Workspace the row describes. Mandatory.                                                                   |
| `-TotalSeconds`  | Wall-clock seconds of the whole open, as measured by the caller.                                          |
| `-ActionTimings` | Objects with `Action` and `Seconds`, one per executed action, in order. `Set-WorkspaceWindowLayout` - and its early preparation, timed by `Open-Workspace` as `Set-WorkspaceWindowLayout -PrepareOnly` - is reported as `LayoutSeconds`, every other action adds to `ActionsSeconds`. |
| `-LayoutTimings` | The record returned by `Get-WorkspaceLayoutTimings`. Omit when no layout ran; the row then reads `NoLayout` with every phase at 0. |
| `-Alongside`     | Marks the row as an alongside open.                                                                       |
| `-Source`        | Who caused the open. Empty for an everyday open; `Measure-WorkspaceOpen` passes its session tag.         |
| `-BenchmarkPath` | Write to a different file. Defaults to `Get-WorkspaceBenchmarkPath`.                                     |
| `-Quiet`         | Do not print the `Timing =>` summary line.                                                                |
| `-PassThru`      | Also return the row that was written.                                                                     |

```powershell
# What Open-Workspace does at the end of every workspace
Write-WorkspaceBenchmark -Workspace MyWorkspace -TotalSeconds 27.5 `
    -ActionTimings @(@{ Action = 'Open-Project'; Seconds = 0.4 }, @{ Action = 'Set-WorkspaceWindowLayout'; Seconds = 25.9 }) `
    -LayoutTimings (Get-WorkspaceLayoutTimings)
```

**See also:** [Get-WorkspaceBenchmark](#get-workspacebenchmark), [Get-WorkspaceBenchmarkPath](#get-workspacebenchmarkpath), [Get-WorkspaceLayoutTimings](window.md#get-workspacelayouttimings), [Open-Workspace](#open-workspace)

## Parameter Forwarding

`Open-Workspace` (and the action-driven workflows it dispatches) supports **intelligent parameter forwarding**: any extra parameters you pass on the command line beyond `Workspace` and `Project` are automatically forwarded only to the actions that actually accept them. This lets you steer individual actions ad-hoc, without editing `Configuration.psd1` or touching any function signatures.

### How it works

1. Extra parameters (beyond `Workspace` and `Project`) are captured via `ValueFromRemainingArguments`.
2. They are parsed into a hashtable supporting both `-Param Value` and `-Switch` forms (a bare switch is recorded as present without consuming a following value).
3. Before each action runs, `Get-Command` inspects that target action's declared parameters.
4. `Get-FilteredParams` keeps only the parameters the action **explicitly declares** and splats just those into the call.
5. Unknown parameters are silently filtered out: no errors are raised, and existing functions need no modification.

### Examples

```powershell
# Pass -Machine straight through to the action that declares it; others ignore it
w MyWorkspace -Machine MyMachine

# Multiple extra parameters work too (a value param and a bare switch)
w MyWorkspace -CustomParam Value -SomeSwitch
```

### Worked example

When running `w MyWorkspace -Machine MyMachine`, each action in the workspace sequence is checked independently:

- `Send-WakeOnLan` receives `-Machine MyMachine` (it declares a `$Machine` parameter).
- `Open-Browser` does NOT receive `-Machine` (filtered out, no such parameter).
- `Open-Project` does NOT receive `-Machine` (filtered out).
- `Set-WorkspaceWindowLayout` does NOT receive `-Machine` (filtered out).

Only the one action that declares `$Machine` sees the value; every other action runs exactly as configured. Because the workflow determines per-action which parameters each function can accept, you do **not** need to modify any existing functions to take advantage of forwarding.

## Configuration

### Workspace Configuration

```powershell
# Workspaces and their actions - an ordered list, one entry per workspace; the entry
# order is the menu order, and the entry names are the workspace names
WorkspaceActions = @(
    @{ MyWorkspace = @(
        @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI", "GitHub", "Seq") } }
        @{ Action = "Open-Browser"; Parameters = @{ Groups = @("Google") ; Instances = 3 } }  # Opens exactly 3 Google windows (rerun-safe)
        @{ Action = "Open-Obsidian" }
        @{ Action = "Open-Project" }
        @{ Action = "Open-DBeaver" }
        @{ Action = "Open-WhatsApp" }
        @{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ WorkspaceName = "{Workspace}" } }
    ) }
)
```

### Project Configuration

```powershell
# Path templates
Projects = @{
    MyProject = @{
        Root     = "{Dev}\MyWorkspace\MyProject"
        Solution = "{Dev}\MyWorkspace\MyProject\MyProject.sln"
        Api      = "{Dev}\MyWorkspace\MyProject\src\Api"
        WebMVC   = "{Dev}\MyWorkspace\MyProject\src\WebMVC"
        WebWasm  = "{Dev}\MyWorkspace\MyProject\src\WebWasm"
    }
}

# Terminal paths
ProjectTerminals = @(
    @{ Name = "MyProject"; BasePath = "Projects.MyProject"; Paths = @("Api", "WebMVC", "WebWasm") }
    @{ Name = "Server"; BasePath = "Projects.Server"; Paths = @("DEFAULT", "WSL") }
)

# Run commands
RunnableProjectMappings = @(
    @{ Name = "MyProject"; Commands = @("dnr", "dnr", "dnr") }
)
```

## Action Types Reference

| Action                                | Description                                                           |
| ------------------------------------- | --------------------------------------------------------------------- |
| `Open-Browser`                        | Opens browser with URL groups (supports `Instances` for multi-window) |
| `Open-Obsidian`                       | Opens Obsidian, into the same-named Obsidian workspace when one exists; `Default = $true` skips the interactive menu, `Workspace = "Name"` forces one |
| `Open-Project`                        | Opens a project (can nest)                                            |
| `Open-ProjectSwagger`                 | Opens the active project's Swagger tab (opt-in; see the note below)   |
| `Open-VSCode`                         | Opens VS Code                                                         |
| `Open-VisualStudio`                   | Opens Visual Studio                                                   |
| `Open-DBeaver`                        | Opens DBeaver                                                         |
| `Open-WhatsApp`                       | Opens WhatsApp                                                        |
| `Open-Outlook`                        | Opens Outlook                                                         |
| `Open-Discord`                        | Opens Discord                                                         |
| `Open-ProjectTerminals-Or-RunProject` | Opens terminals or runs servers                                       |
| `Start-Containers`                    | Brings up the configured Docker Compose stack(s) (no API/UI)         |
| `Set-WorkspaceWindowLayout`           | Applies window layout                                                 |
| `Terminate-WindowsTerminalTabs`       | Closes terminal tabs (e.g., `-OnlyCurrent` to close calling tab)      |
| `Return`                              | Stops action processing                                               |

> Swagger is opt-in and entirely declarative: nothing happens unless a workspace declares the [Open-ProjectSwagger](#open-projectswagger) action (place it after `Open-Project` and `Open-Browser`, with `Parameters = @{ Project = "{SelectedProjects}" }`). It used to be wired into `Open-Workspace`, which auto-added the group to every `Open-Browser` action whether or not the setup used Swagger at all.

## Parameter Substitution

Use `{ProjectName}` for dynamic values:

```powershell
ProjectActions = @(
    @{ MyProject = @(
        @{ Action = "Open-VisualStudio"; Parameters = @{ Solution = "{ProjectName}" } }
    ) }
)
# {ProjectName} replaced with "MyProject" at runtime
```

In `WorkspaceActions`, use `{SelectedProjects}` to hand an action the workspace's project context - the explicit `-Project` argument, else whatever the workspace's `Open-Project` action selected. The token must be the parameter's FULL value, and the parameter is dropped when no project resolves, so the consuming action simply no-ops:

```powershell
WorkspaceActions = @(
    @{ MyWorkspace = @(
        @{ Action = "Open-Project"; Parameters = @{ Project = "MyProject" } }
        @{ Action = "Open-ProjectSwagger"; Parameters = @{ Project = "{SelectedProjects}" } }
    ) }
)
# {SelectedProjects} replaced with the project(s) Open-Project returned
```

## Typical Workflows

### Start of Day (Work)

```powershell
w MyWorkspace MyProject run
```

1. Opens Firefox with AI/GitHub/Seq tabs
2. Opens Obsidian
3. Opens MyProject project (VS, VS Code)
4. Opens terminals and starts servers
5. Opens DBeaver
6. Opens WhatsApp
7. Applies window layout (everything positioned)

### Quick Learning Session

```powershell
w OtherProject
```

1. Opens browser with documentation/tutorials
2. Opens Obsidian for notes
3. Opens VS Code with learning project
4. Applies learning layout

### Just Open a Project

```powershell
Open-Project MyProject
```

1. Opens Visual Studio with MyProject.sln
2. Opens VS Code with MyRepo
3. Opens terminal tabs

### End of Day Cleanup

```powershell
Close-Project MyProject
# Closes all MyProject-related windows and tabs, keeping the workspace itself open

Close-Workspace
# Or one level up: pick from the workspaces currently open and close everything
# that open produced - windows, terminal tabs, and the emptied virtual desktops
```

The two are not alternatives. `Close-Project` is how you swap projects **inside** a workspace that stays open; `Close-Workspace` ends the workspace. Use `Close-Workspace -WhatIf` first if you want to see the plan.
