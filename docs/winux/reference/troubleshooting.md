# Troubleshooting

Common issues and their solutions.

## Installation Issues

### "Cannot find script" during Bootstrap

**Problem:** PowerShell can't find the bootstrap script.

**Solution:**

```powershell
# Run the documented one-liner (it fetches Install-Bootstrap.ps1 by its full path)
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; $env:WINUX_REPO_URL = 'https://github.com/IvanPavlak/WinuX.git'; irm 'https://raw.githubusercontent.com/IvanPavlak/WinuX/master/Windows/PowerShell/Modules/Bootstrap/Install-Bootstrap.ps1' | iex

# Or from a local clone (WinuX.ps1 ends with exit, so start it in its own process):
pwsh -NoProfile -ExecutionPolicy Bypass -File .\Windows\WinuX\WinuX.ps1
```

### Execution Policy Error

**Problem:** "Running scripts is disabled on this system"

**Solution:**

```powershell
# For current session only (safe)
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass

# Or permanently (run as admin)
Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
```

### Git Not Found

**Problem:** Bootstrap fails because Git isn't installed.

**Solution:**

```powershell
# Install Git first
winget install Git.Git

# Restart terminal, then run Bootstrap
Bootstrap -WithInitialSetup
```

### WinGet Not Found

**Problem:** WinGet is not available on the system.

**Solution:**

```powershell
# The installer's first stage (Windows PowerShell 5.1) needs winget to install PowerShell 7 and Git
# BEFORE Bootstrap runs; on a fresh machine wait a few minutes after the first sign-in for
# App Installer to register, or install "App Installer" from the Microsoft Store, then run again.
# Bootstrap's own Install-WinGetPackageManager only runs later, in the package phase.
winget --version
```

### WinGet Install Hangs During Unattended / VM Bootstrap

**Problem:** On a fresh machine - most often a VM or the elevated bootstrap console - `Install-WingetApps` appears to hang and installs nothing, even though `winget` is present.

**Cause:** The `msstore` source shows a hard, one-time agreement (including a geographic-region consent) the first time that source is **queried**. Only `--accept-source-agreements` clears it - `--disable-interactivity` does not suppress this legal gate. In an unattended, non-interactive console nobody can answer the prompt, so the first call that engages msstore blocks forever. The `-s winget` installs never accept the msstore agreement, and a bare `winget list` does not engage msstore on a fresh machine, so the acceptance is never recorded.

**Solution:** This is handled automatically - before installing anything, `Install-WingetApps` queries each source (`winget` and `msstore`) directly with `--accept-source-agreements`, which forces the agreement to surface and records the acceptance for every later install. If a hang persists, your WinGet predates 1.6 (which introduced `--disable-interactivity`); update **App Installer** from the Microsoft Store, then re-run:

```powershell
# One-time manual acceptance of the msstore agreement (querying the source is what triggers it)
winget search example --source msstore --accept-source-agreements --disable-interactivity
Install-WingetApps
```

### The Package Summary Says WinGet "cannot update" or "failed for" an App

**Problem:** The summary at the end of `Bootstrap`, `Install-WingetApps` or `Upgrade-All` names an app that was not updated.

**Cause and solution:** The line carries winget's own reason and code. The common ones:

| Code         | Reason                                                       | What to do                                                                                              |
| ------------ | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------- |
| `0x8a15007d` | A per-user app, refused as administrator                     | WinuX already ran it again without the privileges; it shows up only when that was refused too. Run `winget upgrade --id <app>` in a normal shell. |
| `0x8a15008e` | The new version uses another install technology (MSI to MSIX) | Uninstall the app and install it again, after checking that its settings survive. [Oh My Posh](#oh-my-posh-is-not-updated-0x8a15008e) has its own steps. |
| `0x8a150114` | The installer cannot upgrade an installed copy               | Use the app's own updater (`conda` for Miniconda, `pacman` for MSYS2), or reinstall it.                 |
| `0x8a15002b` | winget lists an update but no installer fits this machine    | WinuX already tried the English installer. Update the app from its own site.                            |
| `0x8a150014` | No such app in the catalog                                   | The ID in the app list is wrong, or the app left winget. `winget search <name>` tells.                  |

`could not be started without Administrator privileges` means the elevated shell runs under another account than the one signed in to Windows. Open the shell as the signed-in user.

### "Upgrading all WinGet / Scoop / Chocolatey Software skipped => [...] did not finish within 60 s"

**Problem:** `Upgrade-All` (or Bootstrap's `UpgradeAll` step) reports the WinGet, Scoop or Chocolatey upgrade as skipped, and that manager's bulk upgrade did not run.

**Cause:** A pin or hold call (`winget pin`, `scoop export` / `hold` / `unhold`, `choco pin`) stalled - choco has been seen to hang inside `choco pin list` with no output and no exit. [`Invoke-PackageManagerCommand`](../modules/system.md#invoke-packagemanagercommand) stops such a call after 60 seconds. Without the limit the run would wait on the manager until the session was killed. The upgrade is skipped on purpose, because it would run on pins nobody could confirm, on the same stuck manager. The other managers still upgrade.

**Solution:** Usually a one-off: run the upgrade again. If it keeps stalling, run the pin command from the message by hand to see whether the manager itself hangs. For Chocolatey, the end of `C:\ProgramData\chocolatey\logs\chocolatey.log` shows the last thing it did.

```powershell
Upgrade-All -PackageManager Chocolatey
```

### Two PowerShell 7 Installs, Or The Shell Still Reports The Old Version

**Problem:** After the PowerShell pin moved to 7.7.0.0, `$PSVersionTable.PSVersion` in a new shell still shows 7.6, or Settings > Apps lists both "PowerShell 7-x64" and "PowerShell". `winget upgrade Microsoft.PowerShell` answers `No installed package found matching input criteria`.

**Cause:** From 7.7.0 winget ships PowerShell only as an MSIX package, and an MSIX package never replaces the MSI install earlier versions used. The two live side by side, and `pwsh` (and a Windows Terminal profile running `pwsh.exe`) keeps starting the MSI, because its folder is on the machine PATH and the MSIX alias folder only on the user PATH. `winget upgrade` finds nothing to upgrade because no MSI of 7.7.0 exists.

**Solution:** Install the MSIX next to the MSI, close every PowerShell 7.6 window, uninstall "PowerShell 7-x64" in Settings > Apps, then open a new shell (its `$PSHOME` is under `WindowsApps`) and register the startup tasks again from it, elevated. To stay on the MSI instead, pin it in `WinGetApps.local.csv` with `Microsoft.PowerShell,7.6.9.0,d,n,w,All`. A brand-new machine of a fork that pins a version other than the base is the one case where the first run (which installs the base pin) and the app list disagree; uninstall the extra install the same way.

```powershell
winget install --id Microsoft.PowerShell --exact --version 7.7.0.0 --source winget
# then, in a new elevated shell of the MSIX PowerShell:
Set-StartupTasks
```

### Oh My Posh Is Not Updated (0x8a15008e)

**Problem:** The package summary says WinGet cannot update `JanDeDobbeleer.OhMyPosh`: "An upgrade is available but uses a different install technology than the current installation" (`0x8a15008e`).

**Cause:** WinGet now ships Oh My Posh only as an MSIX package and never replaces an MSI install with one. The MSI also owned the folder the theme used to be linked into (`%LOCALAPPDATA%\Programs\oh-my-posh\themes`); the MSIX package has no themes folder, so the theme now lives in `~\.config\oh-my-posh`.

**Solution:** Move once per machine, in this order, so no shell is left without a prompt. WinuX never uninstalls anything itself.

1. In an Administrator shell, make the theme link again and let WSL follow, if you use it. The key is the name of your entry under `PathTemplates.SymbolicLinks`. A theme you use straight from the MSI's `themes` folder is not a link: copy it to `~\.config\oh-my-posh` and point `Universal.OhMyPoshThemeFile` there.

    ```powershell
    SymbolicLinkMaker -Name "OhMyPosh"
    Initialize-WSLEnvironment
    Resolve-OhMyPoshTheme    # must print the new path
    ```

    A line in `~/.profile` of WSL that you changed, or that names another theme or Windows user, is not replaced. Edit its path by hand.

2. Uninstall every "Oh My Posh" in Settings > Apps, then install the package from a normal shell:

    ```powershell
    winget install --id JanDeDobbeleer.OhMyPosh --exact --source winget
    ```

3. Open a new terminal. One copy must be left, under `WindowsApps`:

    ```powershell
    Get-Command oh-my-posh -All
    ```

    A second one is an MSI install that is still there. It comes first on PATH and keeps drawing the prompt.

4. Remove `oh-my-posh\bin` from `AutoPathAdditions` if you had it there, and from your PATH. A left-over entry does no harm.

### An App Installer Window Opens At Every Prompt

**Problem:** After Oh My Posh was installed as an MSIX package, a window of App Installer opens whenever a prompt is drawn.

**Cause:** The package carries App Installer's automatic updates, and some versions of Windows and App Installer check for one each time `oh-my-posh` starts.

**Solution:** Turn those checks off for the package, as its documentation says. WinGet, and with it `Upgrade-All`, still updates it.

```powershell
Remove-AppxPackageAutoUpdateSettings -PackageFamilyName (Get-AppxPackage -Name ohmyposh.cli).PackageFamilyName
```

### Right Click Still Opens The Windows 11 Menu After Win11Debloat's Classic Menu Option

**Problem:** The classic context menu option was applied (Win11Debloat's "Use classic Windows 10 context menu style", or the registry override it writes), Explorer was restarted, and right click still opens the shortened Windows 11 menu.

**Cause:** That option overrides one COM class, `{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}`. Newer Windows 11 builds draw a redesigned menu from a second class, `{51668040-5e31-4023-bbe3-149163bd80f1}`, which the option leaves alone, so the override no longer has an effect on its own.

**Solution:** [Enable-ClassicContextMenu](../modules/system.md#enable-classiccontextmenu) overrides every class the build registers and restarts Explorer. Run it once, or turn the Bootstrap step on:

```powershell
Enable-ClassicContextMenu

# Or as a Bootstrap step, in Configuration.local.psd1:
# BootstrapConfig = @{ Steps = @{ ClassicContextMenu = $true } }
```

### "Win11Debloat settings saved outside the repo were kept at: [...]"

**Problem:** `Start-Win11Debloat` warns that settings were kept in `LastUsedSettings.unlinked.<timestamp>.json`, and the choices of the last interactive Win11Debloat run are not offered under `Use saved settings`.

**Cause:** A Win11Debloat run saved its settings while `%LOCALAPPDATA%\Win11Debloat\LastUsedSettings.json` was a real file instead of the link to the repository's `Windows\Win11Debloat\LastUsedSettings.json` - a run started outside `Start-Win11Debloat`, or one from before the link pointed there. The repository file already had settings, so it stayed the source of truth and [Sync-Win11DebloatSettings](../modules/application.md#sync-win11debloatsettings) set the other file aside instead of overwriting either.

**Solution:** Compare the file the warning names with the repository file and copy what you want to keep into the repository file, then delete the set-aside one. From then on every run reads and writes the repository file through the link.

```powershell
code --diff (Get-ChildItem (Join-Path $env:LOCALAPPDATA "Win11Debloat") -Filter "LastUsedSettings.unlinked.*.json" | Select-Object -Last 1).FullName (Join-Path $global:MachineSpecificPaths.Projects.Self.Root "Windows\Win11Debloat\LastUsedSettings.json")
```

### A Personal Step Runs As Administrator, Hangs On A Hidden Question, Or Is Missing From The Bootstrap Log

**Symptom:** a `BootstrapConfig.PersonalSteps` `Command` entry without `Elevation = "Administrator"` still runs elevated, seems to hang without a message, or prints something the Bootstrap log file does not show.

**Cause:** `Bootstrap` itself runs as Administrator, and every personal step runs inside it, so the `Elevation` marker only says which entries need the rights; it does not take them away from the others. A `Command` entry's output is shown line by line so that the log has it, which hides a question until its line ends. With `Interactive = $true` the program has the console itself, and the log has none of its output.

**Solution:** run a step that must not run elevated on its own from a normal terminal, or as a [startup task](../configuration/configuration-reference.md#startup-tasks) without `Elevation`. Set `Interactive = $true` on an entry whose program asks something, and leave the key out for one whose output you want in the log. A function of your own gets a program's output into the log with [Invoke-LoggedCommand](../modules/logging.md#invoke-loggedcommand).

## Configuration Issues

### Machine Type Not Detected

**Problem:** `$MachineType` is empty or wrong.

**Solution:**

1. Check hostname mapping in `Configuration.psd1`:

```powershell
HostnameToMachineType = @{
    "YourHostname" = "PC"  # Add your mapping
}
```

2. Verify hostname:

```powershell
hostname
```

3. Set hostname if needed:

```powershell
Rename-Machine -Override   # prompts for the new name; requires restart
```

### Path Not Expanding

**Problem:** Paths show `{Dev}` instead of actual path.

**Solution:**

1. Check `BasePaths` has your machine type:

```powershell
BasePaths = @{
    PC = @{ Dev = "C:\Users\You\Development\GitHub"; User = "C:\Users\You" }
    # Add your machine type if missing
}
```

2. Reload profile:

```powershell
Reload-PowerShellProfile
```

### Invalid Configuration Syntax

**Problem:** PowerShell errors when loading profile.

**Solution:**

```powershell
# Run Pester tests to validate
Run-Tests

# Common issues:
# - Missing closing brace }
# - Missing comma between array items
# - Invalid escape sequences
```

### UAC Prompt Still Appears With `AutoElevate = $true`

**Problem:** `AutoElevate = $true` is set in `Configuration.local.psd1`, yet running an admin-only function (for example `Install-WingetApps`) from a non-elevated shell still shows the Windows "Do you want to allow this app to make changes to your device?" dialog.

**Why it happened:** This is by design. `AutoElevate` removes only the WinuX question "Do you want to open the Administrator PowerShell and rerun the command?". The relaunch itself starts Windows Terminal elevated, and Windows always asks for consent before a non-elevated process may start an elevated one. PowerShell cannot answer or suppress that dialog; the only ways around it lower the security of the whole machine, so WinuX does not use them.

**Solution:** Nothing to fix. Confirm the dialog and the command reruns in the elevated tab from the same directory. If the WinuX question still appears as well, the key did not land: reload and check it.

```powershell
Reload-PowerShellProfile
$global:Configuration.AutoElevate   # should print True
```

A call that passes `-AutoElevate:$false` explicitly keeps the question even when the key is `$true`.

### A Templated Workspace Opens Nothing

**Problem:** The profile prints `WorkspaceActions.MyRepo - unknown template [Rpeo] (WorkspaceTemplates defines: Project) - the workspace opens nothing until this is fixed` (or `... variable [Repository] is used but has no value ...`, `... unknown placeholder {Repo} in [Open-Browser] ...`, `... Overrides [Open-Browser] matches several actions of template [...]`, `... variable [X] references itself ...`, `... Add [...] After [...] matches no action of the workspace`), and `Open-Workspace MyRepo` ends with `Workspace [MyRepo] not opened - its template entry has N error(s)`.

**Why it happens:** A templated `WorkspaceActions` entry (`@{ MyRepo = @{ Template = "..." } }`) is expanded once at load by `Expand-WorkspaceTemplates`. An entry that cannot be expanded resolves to no actions on purpose: a typo must never reach an action as literal text, and half a workspace is worse than none. The entry stays in the menu so the error is repeated every time it is opened.

**Solution:** Fix what the message names - the template name (`WorkspaceTemplates` keys), a variable without a value (set it in the entry's `Variables` or on the command line), an unknown `{placeholder}` (declare it in the template's `Variables`; `Workspace`, `SelectedProjects`, `ProjectName`, `Dev`, `User`, `MachineType`, `RepoRoot` and `AppData` are reserved and cannot be variables), an ambiguous override or anchor (give the template actions an `Id` and use it), or a cycle between variable defaults. Reload, then check:

```powershell
Reload-PowerShellProfile
$global:Configuration.WorkspaceTemplateErrors
Test-ConfigurationSchema
```

See [Workspace Templates](../configuration/configuration-reference.md#workspace-templates).

### "Unknown project [...] (not a ProjectActions name)"

**Problem:** Opening a workspace logs `WorkspaceActions.Client [Open-DBeaver].Project - unknown project [MyProjct] (not a ProjectActions name) - ignored` (or the same for a `ProjectParameters` row), and the action never runs, or the row is never applied, for any project.

**Why it happens:** `Project` scopes and `ProjectParameters` row keys are validated against the `ProjectActions` names. An unknown token is reported and never matches, so a typo cannot silently run or skip an action. Every row key is checked on every open, whether or not that project is selected.

**Solution:** Use the names exactly as `Get-OrderedNames $global:Configuration.ProjectActions` lists them (case does not matter), or add the project to `ProjectActions`. With no project selected at all, only actions scoped `All` (or unscoped) run - pass the project on the command line (`Open-Workspace MyWorkspace MyProject`) or pick it in the project menu shown before anything launches.

### A Changed Logging Setting Has No Effect

**Problem:** You changed a `Logging` key (colors, `FileLogging`, `Maintenance` or its `Retention` limits) in `Configuration.local.psd1`, ran `Reload-PowerShellProfile`, and the log output or the log folder still behaves as before.

**Why it happens:** `$global:LoggingState` is built once per shell by `Initialize-LoggingState`, and a profile reload does not rebuild it.

**Solution:** Open a new shell, or run `Initialize-LoggingState -Force` in the current one.

## Symbolic Link Issues

### WinuX Replaced My PowerShell Profile Or FancyZones Settings

**Problem:** A file you already had - typically your PowerShell 7 profile
(`Documents\PowerShell\Microsoft.PowerShell_profile.ps1`) or your PowerToys FancyZones
settings - was replaced by a symlink into the repository during Bootstrap. The base
configuration ships those links active, so a first run on a machine that was already set up
hits them.

**Solution:** Nothing was thrown away. The original was copied aside before the link replaced
it. Look under the repository root:

```powershell
# Everything ever replaced, newest last
Get-ChildItem "$env:USERPROFILE\Development\GitHub\WinuX\Backups\Windows\SymbolicLinks" -Recurse -File

# Just the PowerShell profile entry
Get-ChildItem "$env:USERPROFILE\Development\GitHub\WinuX\Backups\Windows\SymbolicLinks\PowerShell.Profile" -Recurse
```

Backups are filed as `Backups\Windows\SymbolicLinks\<entry key>\<yyyy-MM-dd_HH-mm-ss>\<file>` -
one folder per link entry, one timestamped folder per replacement (see [Backups](backups.md) for
the full policy). To restore one, delete the symlink and copy the backup back:

```powershell
Remove-Item $PROFILE -Force
Copy-Item "<backup folder>\Microsoft.PowerShell_profile.ps1" $PROFILE
```

To keep your own profile permanently, drop the `PowerShell.Profile` entry from the
`SymbolicLinks` section in `Configuration.local.psd1` - but note that link is what loads WinuX
into every new shell, so removing it makes the install session-only. The usual answer is to move
your own customizations into the repository's profile instead.

> [!NOTE]
> An existing **symlink** is replaced without a backup (it has no content of its own), and if a
> backup cannot be written the link is skipped and your file is left untouched.

### "A required privilege is not held"

**Problem:** Can't create symbolic links.

**Solution:**

```powershell
# Enable Developer Mode
Enable-DeveloperMode

# Or manually: Settings → Privacy & security → For developers → Developer Mode
```

### Symlink Points to Wrong Target

**Problem:** Symlink exists but points to old location.

**Solution:**

```powershell
# Remove and recreate
Remove-Item "C:\Path\To\Symlink" -Force
SymbolicLinkMaker
```

### WSL Symlink Fails

**Problem:** WSL symlinks not created.

**Solution:**

1. Ensure WSL is installed:

```powershell
wsl --list
```

2. Check target exists in WinuX:

```powershell
Test-Path "WinuX\LazyGit\config.yml"
```

3. Create target path in WSL:

```bash
wsl mkdir -p /home/you/.config/lazygit
```

4. "could not translate the backup folder" (before 3.28.0), or a shell error such as `unexpected EOF while looking for matching` followed by "target does not exist" for a target that is there (before 3.28.1, when the repository or link path holds a quote, `&`, `;` or `$`): the path reached the distribution's shell. Update WinuX and run `SymbolicLinkMaker -Scope WSL` again.

### SSH In WSL Says "Bad owner or permissions"

**Problem:** `ssh` inside WSL stops with `Bad owner or permissions on /home/you/.ssh/config`.

**Why it happens:** `~/.ssh/config` is a symbolic link to a file under `/mnt/c`. Windows files show up there with mode `777`, and ssh refuses a config others can write to.

**Solution:** Remove the WSL entry for `.ssh/config` from `SymbolicLinks`, then let `Configure-WSLSSH` copy the Windows `.ssh` folder with the right permissions. A `~/.ssh` that holds files Windows does not have is kept as `~/.ssh.backup-<timestamp>`:

```powershell
Configure-WSLSSH
```

### A Key Or Known Host Is Missing In WSL After Bootstrap

**Problem:** A key, or a host you had already accepted, is gone from `~/.ssh` in WSL.

**Why it happens:** `Configure-WSLSSH` makes `~/.ssh` in WSL a copy of the Windows `.ssh` directory. What existed only in WSL is in `~/.ssh.backup-<timestamp>`, next to it. Versions before 3.28.2 deleted it.

**Solution:** Copy the file from the backup to the Windows `.ssh` directory and run `Configure-WSLSSH` again, so every later run keeps it:

```bash
ls -A ~/.ssh.backup-*
cp ~/.ssh.backup-<timestamp>/<key> /mnt/c/Users/<You>/.ssh/
```

## AI Artifacts Issues

### "Configuration uses N deprecated key(s)" At Profile Load Or Bootstrap

**Problem:** Every new shell, and the start of every `Bootstrap`, prints a warning such as `Configuration uses 2 deprecated key(s) (see CHANGELOG.md, ### Deprecated)`, followed by one line per key, such as `Section.OldKey is deprecated since <version> and removed in <next MAJOR> - use Section.NewKey`.

**Why it happens:** `Test-ConfigurationSchema` reports every configuration key or `BootstrapConfig.Steps` name your configuration still uses that a WinuX release has deprecated. The old shape keeps working - it is read and mapped onto its replacement - until the next MAJOR release removes it, and the warning is how a fork finds out before that merge breaks anything. It is never an error.

**Solution:** Move each value to the replacement the line names, in `Configuration.local.psd1`, then reload the profile; the warning disappears once nothing deprecated is left. The [Deprecated Keys](../configuration/configuration-reference.md#deprecated-keys) section lists every entry, and the release's `### Deprecated` entry in the changelog shows the migration.

### Claude Code Ignores The Managed Settings On Windows

**Problem:** `C:\ProgramData\ClaudeCode\managed-settings.json` exists (a 1.5 CoreAiRules `ClaudeManagedSettings` symbolic link entry linked it), yet Claude Code applies none of its permission rules, hooks or attribution settings on Windows.

**Why it happens:** Claude Code reads managed settings on Windows from `C:\Program Files\ClaudeCode\managed-settings.json` and no longer reads the legacy `C:\ProgramData\ClaudeCode` path ([managed settings](https://code.claude.com/docs/en/managed-settings)).

**Solution:** Keep the file as the `managed-settings.json` variant of your rules item (`AI\Rules\own\<Name>\managed-settings.json`), name the item with `AiArtifacts.Use.Rules`, put `claude-code` in `AiArtifacts.Deploy`, and run `Deploy-AiArtifacts -Kind Rules` as administrator. It writes an administrator-owned copy to `C:\Program Files\ClaudeCode\managed-settings.json` (and `/etc/claude-code/managed-settings.json` in WSL). Remove the old `ClaudeManagedSettings` entry and the stale link under `C:\ProgramData\ClaudeCode` by hand. Confirm with `/status` in a new Claude Code session, which lists the managed settings source.

### The Global CLAUDE.md Shows A Path Instead Of The Rules

**Problem:** A new Claude Code session reports its user instructions as one short line such as `Rules/own/CoreAiRules/RULES.md` instead of the rules text.

**Why it happens:** `~\.claude\CLAUDE.md` links to a file in the repository that is itself a git symbolic link. With `core.symlinks` false (the Git for Windows default without Developer Mode), git checks a symbolic link out as a small text file holding the link's target, so the app reads that path as the instructions.

**Solution:** Link the apps straight at the rules item: run `Deploy-AiArtifacts -Kind Rules`, which points `CLAUDE.md`, `AGENTS.md`, `GEMINI.md` and `copilot-instructions.md` at `AI\Rules\<source>\<Name>\RULES.md`, a real file. Check with `(Get-Item "$env:USERPROFILE\.claude\CLAUDE.md").LinkTarget`, then start a new session.

### Claude Code Refuses To Start After A Deploy ("organization" Or "login" Error)

**Problem:** After `Deploy-AiArtifacts` with an [AI profile](../ai/profiles.md), `claude` exits at startup saying the login or organization is not allowed, or a session that used an API key is refused.

**Why it happens:** The managed settings copy now pins the profile's Plan with `forceLoginOrgUUID`, and Claude Code refuses a credential of any other organization, and every `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` or `apiKeyHelper` session, once a managed `forceLoginOrgUUID` or `forceLoginMethod` is set. Either the machine is logged in to another Plan, the profile's `Plan.OrgUuid` is wrong, or the host resolved to another profile.

**Solution:** Run `Test-AiProfile`: it prints the profile and how it was picked, the expected and the logged-in Plan, the pin and every pay-per-use credential. Log in to the expected Plan (`claude`, `/logout`, `/login`), remove the credential it names, or fix `AiProfiles` and run `Deploy-AiArtifacts -Kind Rules` again. `WINUX_AI_PROFILE` overrides the hostname map for a quick check of another profile in one shell; `Switch-AiProfile <Name>` moves the whole machine to it, and a profile line that says `picked by switched` on a machine that should follow its hostname is undone with `Switch-AiProfile -Reset`.

### Work In A Repository Is Refused With "AI profile guard"

**Problem:** A prompt or a tool call is blocked with `AI profile guard: <host/owner/name> belongs to the <Profile> AI profile, and this machine runs <Profile>`.

**Why it happens:** With an AI profile active, the managed settings copy wires `ai-ownership-guard.sh` into `UserPromptSubmit` and `PreToolUse`. It reads the repository's `origin` remote and `ai-profile.conf` next to the managed settings: a `shared` pattern allows every profile, an `owns` pattern names the owner, anything else belongs to `default-owner`. The repository matched another profile's `Owns` (or nothing, with another profile as the default owner).

**Solution:** Work on it from a machine of its owner, or classify it: add its pattern to `AiProfiles.Shared` or to this profile's `Owns`, then run `Deploy-AiArtifacts -Kind Rules` so `ai-profile.conf` is rewritten. Verdicts are cached per session (under `${TMPDIR:-/tmp}/ai-ownership-guard/` of the bash that runs the hook), so start a new session after the change. A folder outside any repository, or a repository without `origin`, is always allowed.

### A Command Or Edit Is Denied With "AI repository policy"

**Problem:** A Bash or PowerShell call, or an Edit or Write, is denied with `AI repository policy (<host/owner/name>, <level>): ...`, or a prompt is blocked with `AI repository policy: ... is blocked` or `unattended runs ...`.

**Why it happens:** With an AI profile active, `ai-repository-policy.sh` applies the trust level of the repository the session works in, read from the `policy`, `autonomous` and `default-policy` lines of `ai-profile.conf` (the last matching line wins). Every level denies default-branch pushes (`refs/heads/master` and a push naming no branch after a `cd` or `git -C` included), pushes of every branch, force pushes (at `autonomous` only `git push --force-with-lease --force-if-includes origin <branch>` passes, for a named non-default branch; the deny reason says which part failed), branch deletion, remote, upstream or git configuration changes, merges, ref updates and file commits through `gh api`, `gh repo sync`/`edit`/`rename`/`delete`/`archive`, `gh alias set`, and a `gh pr merge` that names another repository than the folder's (`-R`, `--repo`, a URL, `GH_REPO`, a `cd`; run it in that repository's folder instead); `branch` also denies `gh pr merge`, `draft` denies `gh pr ready` and a pull request without `--draft`, `edit` denies every shell call and any edit inside `.git`, `readonly` denies every shell call and file edit, and `blocked` (refused by the ownership guard) denies everything. At `autonomous` a merge needs every CI check passed: "no checks reported" counts as not green unless the repository is in `MergeWithoutChecks`. An unattended run (`AI_UNATTENDED` set) is refused when the profile has `Unattended = $false` or the repository is at `draft`, `edit` or `readonly`.

**Solution:** Run `Test-AiProfile` to see the level of each configured pattern and the default. Change `Policies`, `DefaultPolicy` or `MergeWithoutChecks` of the profile, then run `Deploy-AiArtifacts -Kind Rules` so `ai-profile.conf` is rewritten, and start a new session (levels are cached per session under `${TMPDIR:-/tmp}/ai-repository-policy/`). A commit message or pull request body that mentions git commands is not matched when it is given to `-m`, `--title` or `--body` with whitespace in it, or through a heredoc fed to `cat`; a command wrapped in `bash -c "..."` still is, on purpose.

### Deploy-AiArtifacts Seems To Stop After "AI profile"

**Problem:** On a machine's first deploy with a manifest source, `Deploy-AiArtifacts` prints the artifacts root, the harnesses and the AI profile, then a series of `Fetching manifest ref => [...]` lines that take a while each.

**Why it happens:** Before it plans, the deploy fetches every pinned ref its rows need into `%LOCALAPPDATA%\WinuX\ai-manifests\` ([Sync-AiManifestCache](../modules/ai.md#sync-aimanifestcache)). Only the pinned commit is fetched, never the history, but a large upstream is still tens of megabytes. A clone that is in the cache is never fetched again, so later deploys skip this.

**Solution:** Let it finish; each line is one upstream. To fetch ahead of a deploy, run `Update-AiArtifacts`. A stopped run leaves at most a `<ref>.partial` folder, which the next run removes and fetches again.

### "Has A Plan That Cannot Be Used" And The Managed Settings Are Not Deployed

**Problem:** `Deploy-AiArtifacts` warns `AiProfiles.Profiles.<Profile>.Plan has an OrgUuid that is not a UUID` and `... the managed settings were not rendered, so the deployed copy keeps its pin`, and `Test-AiProfile` reports a mismatch.

**Why it happens:** The profile's `Plan` is configured but its `OrgUuid` is not a UUID (a character missing or extra, a stray space). A managed settings copy without `forceLoginOrgUUID` would let any Plan sign in, so the deploy fails closed: it writes nothing and the copy already in `C:\Program Files\ClaudeCode\` keeps the last good pin.

**Solution:** Fix the `OrgUuid` in `Configuration.local.psd1` (the logged-in one is in `Test-AiProfile`'s `Logged-in Plan` line) and run `Deploy-AiArtifacts -Kind Rules` again as administrator. To test the pin on purpose, use a valid UUID of another organization instead: Claude Code then refuses to start.

### A Manifest Item Is Missing After A Deploy

**Problem:** A skill a manifest source lists does not appear in `List-AiArtifacts`, and `Deploy-AiArtifacts` warns `... is not in the manifest cache yet` or names a manifest line.

**Why it happens:** Each pinned ref is cloned into `%LOCALAPPDATA%\WinuX\ai-manifests\<owner>\<repo>\<ref>\` the first time a row needs it; a clone that failed (no network, a private repository without a signed-in `git`, a ref that is not a commit of that repository) leaves the row out. A row whose scope names another AI profile is skipped on purpose, and a row that breaks the format is reported with its line number and skipped.

**Solution:** Run `Update-AiArtifacts`: it clones every missing ref and prints why one fails. For a private source, make sure `git clone <source>` works in the same shell. Check the row's `scope` against `(Resolve-AiProfile).Name`. A broken clone never looks complete (it is made in `<ref>.partial`), so a re-run retries it.

## AI Mods Issues

### A Mod Does Not Appear In Claude Code

**Problem:** `Deploy-AiArtifacts` ran, but a new Claude Code session shows no band, pane or status entry from the mod.

**Solution:**

1. Confirm the link and the settings key, and that the CLI accepts the mod:

```powershell
Get-ChildItem "$env:USERPROFILE\.claude\mods" | Select-Object Name, LinkTarget
(Get-Content "$env:USERPROFILE\.claude\settings.json" -Raw | ConvertFrom-Json).env.CLAUDE_CODE_PLUGIN_DIRS
claude plugin validate "$env:USERPROFILE\.claude\mods\my-mod"
```

2. Claude Code reads `CLAUDE_CODE_PLUGIN_DIRS` when a session starts, so close and reopen the session (and restart the desktop app for the Code tab).
3. If the key is missing although `Deploy-AiArtifacts` set it, something rewrote `settings.json` without it (a manual edit or another tool). Re-run `Deploy-AiArtifacts -Kind Mods`; its `claude-plugin-dirs` hook only ever rewrites that one key.

### A Marketplace Plugin Is Installed But Draws Nothing

**Problem:** `claude plugin install <plugin>@<marketplace>` reports the plugin installed and enabled (and `Deploy-AiMarketplaces` reports it already installed), yet a new Claude Code session, in the terminal or the desktop app's Code tab, shows no band, pane or status entry from it.

**Solution:** Claude Code 2.1.286 (the `winget` CLI and the copy the desktop app bundles under `%APPDATA%\Claude\claude-code\<version>`) loads hooks modules only when `CLAUDE_CODE_ENABLE_FUNCTION_HOOKS` is `1`, and reads that variable from the `env` block of `~\.claude\settings.json`. A plugin cannot set it for itself: none of its code runs until it is on. The install succeeds because the files are cached and the plugin is enabled; it just has no runtime to run in.

1. Confirm the version and the variable:

```powershell
claude --version
(Get-Content "$env:USERPROFILE\.claude\settings.json" -Raw | ConvertFrom-Json).env
```

2. Name the variable under the marketplace's `Env` in `Configuration.local.psd1` and re-run `Deploy-AiMarketplaces` (or Bootstrap with `Steps.AiMarketplaces` on). The WSL settings file receives it in the same run.

```powershell
Marketplaces = @{
    "my-marketplace" = @{
        Repository = "MyOrg/MyMarketplace"
        Plugins    = @("my-plugin")
        Env        = @{ CLAUDE_CODE_ENABLE_FUNCTION_HOOKS = "1" }
    }
}
```

3. Start a new session, or run `/reload-plugins` in an open one. Claude Code 2.1.287 and later ignore the variable, so the entry can go once every copy on the machine is that new.

A plugin that loads but ignores one of its options has the same shape of cause one level down: `PluginConfigs` values keep their type, so a boolean option set as the string `"true"` is dropped by the plugin as invalid. Write it as `$true`.

### A Marketplace Plugin Ignores Its Options

**Problem:** The options under `pluginConfigs.<plugin>@<marketplace>` in `~\.claude\settings.json` are set (and `Deploy-AiMarketplaces` reports them up to date), yet the plugin draws with its defaults. `Deploy-AiMarketplaces` may also warn that the plugin "is installed from its marketplace and also loaded from" a folder.

**Solution:** A folder that holds the same plugin is listed in `env.CLAUDE_CODE_PLUGIN_DIRS`, usually a development clone added by hand. Claude Code then loads the plugin twice, and the folder copy reads its options from `pluginConfigs.<plugin>`, not `<plugin>@<marketplace>`. Remove that entry from the `env` block (Windows and, inside WSL, `/home/<user>/.claude/settings.json`), start a new session, and load the clone only for development with `claude --plugin-dir <clone>`.

### "Claude Code CLI (claude) not found on PATH" Or "claude plugin validate failed"

**Problem:** `Deploy-AiArtifacts` warns that mods are deployed but cannot be used yet.

**Solution:** The links and the settings key are already in place - the warning is about the CLI only. Install the Claude Code CLI (`winget install Anthropic.ClaudeCode`, or `brew install --cask claude-code` on macOS) or update it: an older CLI that predates the mod API rejects a mod it cannot load. When the CLI is current and validation still fails, run `claude plugin validate <mod folder>` to see what the engine refuses, and fix the mod upstream.

### The WSL Settings Were Not Updated

**Problem:** `Deploy-AiArtifacts` warns that the `\wsl.localhost\<distro>` share is not reachable.

**Solution:** The WSL links were created; only the WSL user's `~/.claude/settings.json` was skipped. Start the distribution once (`wsl -d Ubuntu`) so the share comes up, confirm `Test-Path \wsl.localhost\Ubuntu\home\you` is true, and re-run `Deploy-AiArtifacts -Kind Mods`.

### settings.json Could Not Be Parsed

**Problem:** `Deploy-AiArtifacts` (or `Set-ClaudeSettingsEnv`) reports that `settings.json` could not be parsed and left it untouched.

**Solution:** The file is not valid JSON - usually a trailing comma or a comment added by hand. Fix it (Claude Code itself refuses an invalid settings file too), then re-run `Deploy-AiArtifacts -Kind Mods`. The function never overwrites a file it cannot read, so nothing was lost.

## AI MCP Server Issues

### An MCP Server Is Listed but Its Tools Are Missing

**Problem:** `Deploy-AiMcpServers` reports the server added or already configured and `claude mcp list` lists it, yet a new Claude Code or Codex session has none of its tools, or the list says the server needs authentication.

**Solution:** The configuration carries the server, not its credentials. A server that signs in with OAuth needs the sign-in once per machine and app, because the tokens stay in the machine's credential store: run `/mcp` in Claude Code and pick the server, and `codex mcp login <name>` for Codex (inside WSL, once more for the WSL user). A server with `BearerTokenEnvVar` needs that variable set in the environment the app starts from: set it as a user environment variable, then open a new terminal (or restart the desktop app). Claude Code warns about an unset variable and sends the `${VAR}` text unexpanded, so the server rejects the request. A stdio server started through `npx` on native Windows that fails to connect: run its `Command` and `Args` by hand in a new terminal to see the error (an old Node, a package that needs a newer one), and check `claude mcp get <name>`; if it only starts as `cmd /c npx ...`, define that server with `Command = "cmd"` and `Args = @("/c", "npx", ...)` and scope a separate WSL entry, since `cmd` does not exist inside WSL.

### An MCP Server Disappeared After A Deploy

**Problem:** A server that used to be in `claude mcp list` or `config.toml` is gone after `Deploy-AiMcpServers`, which reported `Removed ... (no longer listed)`.

**Why it happens:** The machine's [AI profile](../ai/profiles.md) does not list it in `McpServers`, and WinuX had registered it (it is recorded in `%LOCALAPPDATA%\WinuX\ai-mcp-servers.state`, or the app carried it exactly as `AiMcpServers.Servers` defines it). Only such a server is removed; one added by hand with another definition never is.

**Solution:** Add the server to the profile's `McpServers` (or leave `McpServers` out for all of them) and deploy again. To keep a server of your own outside WinuX's control, register it under another name than the `Servers` entries.

### A Codex MCP Server Lost an Option Added by Hand

**Problem:** A line added by hand to the `[mcp_servers.<name>]` table of `~\.codex\config.toml` (`enabled_tools`, `startup_timeout_sec`, a subtable) is gone after `Deploy-AiMcpServers` runs.

**Solution:** The table of a server under `AiMcpServers.Servers` belongs to the repository: when it differs from the definition, the whole table and its subtables are replaced. Comments in that stretch, and every other table of the file, are kept. Either manage that server by hand (take it out of `AiMcpServers.Servers`; servers are never removed, so its table stays), or keep options of your own on servers WinuX does not manage.

## Application Launch Issues

### "WhatsApp is already running!" With No WhatsApp Window

**Problem:** `Open-WhatsApp` (directly, or as a workspace action) reports `WhatsApp is already running!` and opens nothing, even though no WhatsApp window is on screen. It happens intermittently - sometimes the same workspace opens WhatsApp fine.

**Why it happens:** When a WhatsApp notification arrives while the app is closed, Windows COM-activates a background push notification host: `WhatsApp.Root.exe -RegisterForBGTaskServer /nowindow /pushnotification -Embedding`. That host owns no visible window, but it runs under the same `WhatsApp.Root` process name the UI does, so a process-name-only check treats it as a running app. It is intermittent because the host only exists once Windows has activated it, and `Kill-All` only clears it until the next notification.

**Solution:** This is handled - `Open-WhatsApp` passes `-RequireMainWindow` to `Start-Application`, so only a process owning a visible main window counts as running. To inspect the state yourself:

```powershell
# A background-only host shows MainWindowHandle 0; a real UI shows a non-zero handle
Get-Process WhatsApp.Root | Select-Object Id, MainWindowHandle, MainWindowTitle

# Confirm it is the push notification host
Get-CimInstance Win32_Process -Filter "Name = 'WhatsApp.Root.exe'" | Select-Object CommandLine
```

The same `-RequireMainWindow` switch applies to any app that keeps a windowless helper alive under its own process name.

### Workspace Open Stops After The Last Opener, Waiting On The Obsidian Workspace Load

**Problem:** A workspace with `Open-Obsidian` prints every opener's line (the last one is often `Firefox opened!`) and then sits there. The window layout never starts. The session log's last line is `[Invoke-ObsidianCli] ... obsidian vault=<Vault> workspace:load name=<Name>`, and an `Obsidian.com ... workspace:load` process is still running.

**Why it happens:** The deferred workspace load is one `Obsidian.com` call, and the CLI waits for the running Obsidian to answer. Obsidian normally answers within 0.1 - 1 s, or within a few seconds while it is still booting during a busy workspace open. Very rarely it never answers.

**Solution:** This is handled. Every CLI call has a timeout (`Invoke-ObsidianCli -TimeoutSeconds`, default 5 s - a running Obsidian answers in under 1 s). After that the call is killed, the vault's workspace list is checked in case the load landed anyway, and otherwise `Obsidian workspace [Name] not loaded => CLI call timed out ...` is reported and the workspace open carries on. Obsidian usually still applies a load it has received once it catches up; if it does not, run `Open-Obsidian -Workspace <Name>`. On an older checkout, stopping the stuck process unblocks the open:

```powershell
Get-CimInstance Win32_Process -Filter "Name = 'Obsidian.com'" | ForEach-Object { Stop-Process -Id $_.ProcessId }
```

### "VS Code is running - close it so profile [Name] can be registered"

**Problem:** `Deploy-VSCodeProfiles` (or the `VSCodeProfiles` Bootstrap step) skips a profile with this error, and the profile's files and extensions are not deployed.

**Why it happens:** A profile other than `Default` that VS Code does not know yet has to be added to VS Code's own profile list (`User\globalStorage\storage.json`). VS Code keeps that list in memory and writes it back while it runs, so an edit made then would be lost. The `Default` profile and profiles VS Code already knows never need this.

**Solution:** Close every VS Code window and run `Deploy-VSCodeProfiles` again. Registration happens once; later runs find the profile and deploy with VS Code open. The list is backed up under `Backups\Windows\VSCodeProfiles\` before it is rewritten.

### Removing A Local VS Code Extension Deleted Its Folder In The Repository

**Problem:** After uninstalling one of your own extensions (from `VSCodeProfiles.Extensions`) in VS Code's Extensions view or with `code --uninstall-extension`, its folder in the repository is empty or gone.

**Why it happens:** `Install-VSCodeLocalExtensions` installs a local extension as a symbolic link in `%USERPROFILE%\.vscode\extensions`. Uninstalling deletes the extension's folder, and through the link that is the repository copy. `Deploy-VSCodeProfiles` never installs or prunes a local extension for this reason, but VS Code itself does not know the folder is a link.

**Solution:** Restore the folder from git (`git restore -- VSCode/Extensions/<Folder>`). To retire a local extension, delete only its link (`Remove-Item "$env:USERPROFILE\.vscode\extensions\<publisher>.<name>-<version>"`, without `-Recurse`) and then its folder in the repository. To hide one for a while, disable it in VS Code instead.

### A Local VS Code Theme Does Not Show Up In The Color Theme Picker

**Problem:** `Install-VSCodeLocalExtensions` (or `Deploy-VSCodeProfiles`) reported the link, but the theme is not listed under `Preferences: Color Theme`.

**Why it happens:** VS Code scans its extensions folder at startup, so a window that was already open does not see the new link. A `package.json` without `publisher`, `name` or `version` is skipped with a warning, and a theme `label` the profile's `workbench.colorTheme` does not match exactly falls back to the default theme.

**Solution:** Run `Developer: Reload Window` (or restart VS Code). Check `Get-VSCodeLocalExtensions -Root (Resolve-VSCodeProfilesConfig).Extensions` lists the extension, and that `workbench.colorTheme` matches a `label` under `contributes.themes` in its `package.json`.

### A VS Code Extension Keeps Coming Back Or Disappearing After Deploy-VSCodeProfiles

**Problem:** An extension removed from `extensions.txt` reappears, or one `Deploy-VSCodeProfiles` installed vanishes on another machine.

**Why it happens:** VS Code's Settings Sync also carries extensions. With `VSCodeProfiles.SettingsSync = $true`, the deployed extensions are synced like any other, so Sync can bring back one the list no longer names, or remove one when another machine uninstalls it.

**Solution:** Choose one source. Either set `VSCodeProfiles.SettingsSync = $false` (extensions then install with `--do-not-sync`, which keeps them on this machine only) and turn Sync off in VS Code, or keep Sync and remove the extension in VS Code as well as from `extensions.txt`. `Deploy-VSCodeProfiles -Prune` uninstalls everything the list does not name.

### A Project Is Skipped As "Already Open" Because A Similarly Named One Is Open

**Problem:** `Open-VSCode` (directly, or as a workspace action) prints `VSCode with project [MyApp] is already open!` and opens nothing, while the only VS Code window shows a different folder whose name contains `MyApp`, such as `myapp-ui`. A project with a backend folder `MyApp` and a frontend folder `myapp-ui` never got its backend window once the frontend window was open. `Open-VisualStudio` did the same for a solution whose name contained the requested one (`MySolution` vs `MySolution.Tests`).

**Why it happened:** `Test-ProjectAlreadyOpen` looked for the project name anywhere in the window titles, so `MyApp` matched `Program.cs - myapp-ui - Visual Studio Code`.

**Solution:** Fixed. The project name must now be a whole ` - ` separated title segment (case-insensitive), as described in [Test-WindowTitleCandidates](../modules/helper.md#test-windowtitlecandidates). The check relies on VS Code's default window title: if you set `window.title` without `${rootName}`, or a `window.titleSeparator` other than ` - `, an open folder is no longer detected and `Open-VSCode` launches it again.

### Close-Project Closes Another Project's Window

**Problem:** `Close-Project MyProject` also closes a VS Code or Visual Studio window that belongs to something else, such as the `myapp-ui` window when the project's folder is `MyApp`, or the `MySolution.Tests` solution when the project's solution is `MySolution`.

**Why it happened:** `Close-Project` matched its title candidates (the configured name, the resolved path, its leaf name and that name without extension) anywhere in the window titles, so `MyApp` matched `Program.cs - myapp-ui - Visual Studio Code`.

**Solution:** Fixed. A window is closed only when a candidate is a whole ` - ` separated segment of its title, the same rule `Open-VSCode` uses to detect an open folder (see [Test-WindowTitleCandidates](../modules/helper.md#test-windowtitlecandidates)). Two limits remain. A folder name with a dot (`My.App`) also yields the candidate `My`, which still closes a window whose folder is exactly `My`. A custom VS Code `window.title` that shows neither the folder name nor its full path as a segment of its own leaves the project's own window open.

### Close-Project Closes The Calling Tab And Leaves The Project Tabs Open

**Problem:** `Close-Project MyProject` (or a workspace that closes a project's tabs) closes the terminal tab it was typed in, while the `MyProject.*` tabs stay open. Afterwards the keyboard misbehaves until Ctrl is pressed and released: letters trigger shortcuts, clicks select instead of placing the cursor.

**Why it happened:** Two steps typed Ctrl+W without making sure it would reach the intended window, and in Windows Terminal Ctrl+W closes the active tab. `Close-ProjectTerminals` walked the tabs with Ctrl+Tab and sent Ctrl+W when the window title matched a project tab; the title lags the tab switch, so it could still show a project tab's title while the calling tab was already active. The browser step (`Close-BrowserTabsByPattern`) activated the browser without checking it worked and read a matching title from another browser window of the same process (even one it had just closed), so its Ctrl+W went to the terminal still in front. Either way the shell running the command was closed, so the remaining tabs were never reached - and it was closed in the middle of sending Ctrl+W, after Ctrl went down and before it was released, which left Ctrl logically held. If the log of the run ends on a `Closing tab =>` line, this is what happened.

**Solution:** Fixed in 0.1.94. `Close-ProjectTerminals` reads every terminal window's tabs through UI Automation and closes each project tab through its own close button: no focus change, no keystrokes, and the tab the command runs in is never closed. `Close-BrowserTabsByPattern` verifies the browser window is in the foreground right before every keystroke and leaves that window alone when it is not, and reads the title from the window it is working on. `Close-Project` then returns focus to its own terminal window and releases any held modifier (`Reset-KeyboardModifiers`). If the keyboard is stuck from an older run, press and release Ctrl, Shift, Alt and Win once, or run `Reset-KeyboardModifiers`.

### A Workspace Ends On The Last Project Tab Instead Of The Tab It Was Started From

**Problem:** After a workspace that opens project terminals, the active tab is the last project tab created (e.g. `MyProject.Worker`) instead of the first tab, where the workspace was started.

**Why it happened:** `Open-ProjectTerminals` applied `-FocusTab` (default `"0"`, the first tab) with a separate `wt focus-tab` call. Each `wt` call reaches Windows Terminal on its own, so the focus call could arrive before the new-tab calls queued ahead of it, and the last tab to be created became the active one.

**Solution:** Fixed in 0.1.94. When the tabs open in the shell's own window, `Open-ProjectTerminals` waits until every created tab is in the tab strip and then selects the requested tab through UI Automation (`Select-WindowsTerminalTab`).

### Project Tabs In A New Window End On The Last Tab

**Problem:** `Open-ProjectTerminals` opens its tabs in a new window (because the current window already holds another project's tabs, or `-InSameShell:$false`) and the last tab is active instead of the first one, or the one `-FocusTab` names.

**Why it happened:** For a new window, and as the fallback when the tab strip could not be read, the focus was a separate `wt focus-tab` call. It reached Windows Terminal before the new-tab call had built the tabs, and each new tab then activated itself.

**Solution:** Fixed. In a new window the position of the tab to focus is sent as `focus-tab -t <n>` at the end of the same `wt` invocation that opens the tabs (`Open-Terminal -FocusTabIndex`), so it runs after they exist. There is no separate `wt focus-tab` call any more: in the shell's own window, a window that cannot be identified or a tab strip that cannot be read now leaves the last opened tab active (a debug line says so) instead of racing the tabs.

### Project Tabs Open In The Other Terminal Window

**Problem:** With two Windows Terminal windows open, `Open-ProjectTerminals MyProject -InSameShell` (or a workspace that opens project tabs in the current window) opens the tabs in the other window instead of the one the command was typed in. The command still reports `Project [MyProject] terminals opened!`.

**Why it happened:** A shell cannot tell Windows Terminal which window it runs in: Windows Terminal does not give a shell its window ID, so "this window" is sent as `wt -w 0`, and Windows Terminal resolves window `0` to the window it saw activated most recently. Anything that brings the other window forward while the command runs sends the tabs there. The already-open check is one such thing: it reads each terminal window's tabs through UI Automation, and when a window's tab strip cannot be read it brings that window to the foreground and cycles its tabs with Ctrl+Tab, which leaves the last window it checked in front. The function that identifies the shell's own window could not help either: current Windows Terminal versions host every window in one process, and it told windows apart by process ID, so it always answered with the first one.

**Solution:** Fixed in 1.0.2. `Resolve-HostingTerminalTab` now tells this shell's window apart from the other windows of the same process, by the project tab title or by briefly writing a marker into the shell's title. `Open-Terminal` brings that window to the foreground right before it opens tabs in window `0`, so the window the command was typed in is the most recently activated one when Windows Terminal resolves it. If the tabs still land elsewhere, check the verbose log for `Could not tell which terminal window hosts this shell`:

```powershell
Set-LogLevel Verbose { Open-ProjectTerminals MyProject -InSameShell }
```

That line means neither the project tab title nor the title probe identified the window, so it was left alone rather than guessed. It happens in a tab opened with a fixed title (a project tab) when another window's active tab has the same title.

### Close-Workspace Stops Halfway And Leaves Its Terminal Tabs Open

**Problem:** `Close-Workspace`, typed in the terminal window of a workspace that was opened with `-Alongside`, closes the workspace's applications and the tab it was typed in, then stops. The workspace's other terminal tabs and its virtual desktop stay, and the workspace is still listed as open. The last line of the session log is `Closing terminal tab => [HostingTab_<guid>]`.

**Why it happened:** With more than one terminal window open, a shell finds its own window by giving its tab a marker title for a moment (`Resolve-HostingTerminalTab`). Windows Terminal shows a title change up to about 200 ms late, so the tab strip still held the marker when `Close-Workspace` read it. It did not recognise its own tab, closed it, and ended itself with it.

**Solution:** Fixed in 3.35.1: the marker is gone from the tab strip before the function returns. Run `Close-Workspace` again from another terminal to close what an interrupted run left behind.

### The Workspace Tab Stays Open After [Closing current terminal tab]

**Problem:** A workspace whose last action is `Terminate-WindowsTerminalTabs -OnlyCurrent` prints `[Closing current terminal tab]` and nothing else. The Windows Terminal tab stays open with that output, there is no `[process exited with code ...]` line, and it happens on some runs and not others.

**Why it happens:** The shell did exit. Windows Terminal closes a tab only when every process attached to the tab's console has disconnected, not when the shell ends, and it prints the "process exited" line only then. An application started from that shell with a plain `Start-Process -NoNewWindow` inherits the console (Electron applications also attach to the console of the process that launched them) and keeps the tab alive for as long as it runs. `Open-VSCode` and `Open-VSCodeWorkspace` used to launch `code` that way, so a run that cold-started VS Code left the tab open until VS Code was closed. A run that found VS Code already running was not affected: `code -n` then hands the folder to the running instance and exits.

**Solution:** Fixed in 1.4.0: VS Code is started through `Start-VSCodeDetached`, which creates `Code.exe` through WMI (`Start-ProcessDetached`), whose parent has no console. If a tab still stays open, something else launched from that shell is holding the console. From another tab, confirm the shell is gone - `Get-Process -Id <pid>` with the pid from the session log's file name, `Logs\Session_<date>_<time>_<pid>.log` - then look at what that run started: closing that application closes the tab. A fork launcher that starts an Electron application with `Start-Process -NoNewWindow` should launch through `Start-ProcessDetached` instead.

## Window Layout Issues

### Windows Not Positioning

**Problem:** `Set-WorkspaceWindowLayout` doesn't move windows.

**Solutions:**

1. Check process name is correct:

```powershell
Get-ActiveWindowInfo  # Focus the window, see actual process name
```

2. Check window title pattern:

```powershell
# Use wildcards for flexibility
WindowTitle = "*Visual Studio Code"  # Ends with
WindowTitle = "*Mozilla Firefox*"    # Contains
```

3. Ensure window is open before applying layout:

```powershell
# Layout actions should come last in workspace actions
```

4. Run with verbose/debug output:

```powershell
Set-LogLevel Verbose { Set-WorkspaceWindowLayout -WorkspaceName "MyOrg" }
```

### "The RPC server is unavailable. (0x800706BA)" During Workspace Setup

**Problem:** Virtual desktop operations (`Ensure-VirtualDesktops`, `Remove-VirtualDesktops`, `Switch-Desktop`) fail with `The RPC server is unavailable. (0x800706BA)` - typically after Explorer restarted earlier in the session (taskbar configuration, icon-cache rebuild, theme changes), and re-importing the `VirtualDesktop` module doesn't help.

**Why it happens:** The `VirtualDesktop` module creates its COM connections to Explorer once per PowerShell process (in a compiled static constructor) and caches them. When Explorer restarts, those cached connections are permanently severed for that session; because the compiled assembly stays loaded, `Remove-Module` + `Import-Module` never re-creates them.

**Solution:** This now self-heals. Workspace commands probe the session's live COM state before desktop work and reconnect it in place (`Reset-VirtualDesktopState` rebuilds the cached COM proxies via `Reset-VirtualDesktopComProxy`); `Restart-Explorer` reconnects proactively after restarting the shell. If a session still reports RPC errors, reconnect manually:

```powershell
# Reconnect this session's VirtualDesktop COM state in place
Reset-VirtualDesktopState

# Inspect the live state directly
Test-VirtualDesktopComHealth
```

Opening a new shell also works (a fresh process builds fresh COM connections), but is no longer necessary.

### Every Window Move Fails With "Desktop number N is out of range. Available desktops: 0-0"

**Problem:** A workspace open - often `Kill-All ...; w MyWorkspace` typed as one line - prints `Move-WindowToVirtualDesktop: Desktop number 1 is out of range. Available desktops: 0-0` (from `Set-WindowLayouts.ps1` and `Snap-AllWindows.ps1`) for every window the layout puts on desktop 2 or higher, `Snap-AllWindows` reports each of them as `left desktop N during the pass and could not be brought back`, and the in-process retry fails the same way. Desktops 2 and 3 were never created. The run ends with `Window-only retry mode active: keeping current virtual desktops and FancyZones state.`, and the next open of the workspace does the same.

**Why it happened:** The open was a window-only retry without knowing it. When a workspace open exhausts its in-process retry it arms a window-only retry marker and respawns the shell; the marker reaches the new shell through a User-scope mirror that lives 10 minutes and is consumed by the next open of ANY workspace (see [Get-WorkspaceRerunMirror](../modules/window.md#get-workspacererunmirror)). When the respawned command never ran - the tab was closed, or interrupted - the marker waited for whichever open came next: here a different workspace, typed after a `Kill-All` that had collapsed the virtual desktops to one. A window-only retry exists to leave the desktops alone, so the open kept that single desktop under a three-desktop layout, every move to desktop 2 or 3 was out of range, and the failure armed the marker again - each following open started from the same single desktop. In the session log (`Modules/Logging/Logs/Session_*.log`) the condition shows as `Window-only retry - the layout is not prepared ahead of the launch actions` right under the `Opening MyWorkspace Workspace` title.

**Solution:** Fixed. A window-only retry now creates the desktops the layout still needs when fewer exist, and never removes any, so a stale marker costs at most one skipped window wait (the in-process retry covers that). A pending marker can also be inspected and cleared by hand:

```powershell
# The mirror a respawned shell reads ("1|<unix-timestamp>" while pending, empty otherwise)
[Environment]::GetEnvironmentVariable('WORKSPACE_WINDOW_ONLY_RETRY', 'User')

# Clear it, and the process copy of the shell you are typing in
Set-WorkspaceRerunMirror -Name 'WORKSPACE_WINDOW_ONLY_RETRY' -Value $null
$env:WORKSPACE_WINDOW_ONLY_RETRY = $null
```

### Windows Land On The Wrong Monitor After Reset-Windows

**Problem:** `Reset-Windows` consolidates onto the configured monitor, but a handful of windows end up centered on a different monitor. The verbose log shows every window moved successfully (`monitor moved [35]`), yet `Center-Windows` then reports target zones on the other monitor.

**Why it happens:** Collapsing the virtual desktops makes Windows migrate the windows off the removed desktops onto the surviving one. FancyZones reacts to those arrivals by restoring each window to its remembered zone from `app-zone-history.json` - and that record includes a monitor. Running the move pass WITHOUT the desktop collapse does not reproduce it; adding the collapse does.

Which monitor FancyZones picks is unreliable when two displays are the same model: identical panels report the same EDID code and can report the same serial number, so `applied-layouts.json` accumulates several device identities for the same physical monitor. `Get-DuplicateMonitorEdid` detects the EDID collision (`Apply-FancyZones` uses it to stop false "already applied" skips), but the zone history has no such guard.

**Solution:** This now self-corrects. `Reset-Windows` passes its configured monitor to `Center-Windows`, which runs last, so any window pulled onto another monitor mid-run is brought back to the intended one. `Move-Windows` also verifies each placement with `Wait-WindowRect` and re-applies it once, and reports windows that would not stay put instead of counting them as moved. `Center-Windows` then re-checks every window after a settle delay and re-centers any that FancyZones moved after their placement - see [A Window Is Reported Centered But Ends Up Elsewhere](#a-window-is-reported-centered-but-ends-up-elsewhere).

To confirm what happened on a specific run:

```powershell
# Per-window trace plus moved / skipped / monitor-failed counts
Set-LogLevel Verbose { Reset-Windows }

# Re-assert the target monitor on its own
Center-Windows -Monitor 2
```

If windows still drift, the FancyZones re-apply behaviors are the trigger - `fancyzones_displayOrWorkAreaChange_moveWindows` and `fancyzones_zoneSetChange_moveWindows` in `FancyZones/settings.json`. Turning them off stops the drift at the source, but they are load-bearing for workspace layouts, so prefer the self-correcting path above.

### A Window Is Reported Centered But Ends Up Elsewhere

**Problem:** After `Reset-Windows` or `Center-Windows`, one or two windows are not centered - typically Electron apps such as Obsidian or VS Code - although the verbose log shows `✓ Window positioned` and `✓ Centered` for every window.

**Why it happens:** Each placement is checked with `Wait-WindowRect`, and that check passes on its first read: `SetWindowPos` on another process's window returns only after that window has handled the move, so the rectangle read straight afterwards matches. Something then moves the window again a few hundred milliseconds later - FancyZones restoring a remembered zone for a window that just arrived on the collapsed desktop, or the app re-applying its own saved bounds after being restored and resized. The check had already passed, nothing looked at the window again, and the summary counted it as centered.

**Solution:** This now self-corrects. After the pass, `Center-Windows` runs up to three convergence rounds: each waits 250 ms, re-enumerates the windows fresh, and compares every window with the bounds it was centered on. A window that moved is re-centered (at most twice), and one that still is not on its bounds in the final round is listed as not centered in normal mode instead of counted. To see what moved it:

```powershell
# Look for "moved to (x, y) [WxH] after round N - re-centering" and "Re-centered"
Set-LogLevel Verbose { Reset-Windows }
```

The observed rectangle tells you who moved the window: a rectangle that matches a FancyZones zone is a zone restore (see [Windows Land On The Wrong Monitor After Reset-Windows](#windows-land-on-the-wrong-monitor-after-reset-windows) for the settings involved), while the app's last size and position is the app restoring its own bounds. A window that keeps moving back through every round is reported, and `Center-Windows` run on its own a moment later usually places it for good.

### Fullscreen Windows Jumbled Or On The Wrong Monitor

**Problem:** Layout entries with `Zone = "Fullscreen"`, or the `Fullscreen` workspace itself, leave windows jumbled: thrown to the other monitor, stuck at ~90% of the zone size, or (after `Reset-Windows` then `w Fullscreen`) fullscreened on a monitor the window was not sitting on.

**Why it happened:** Fullscreen is a single-zone FancyZones layout (`Zero`), and the snap primitive was a synthesized `Win+Up` - a **relative** move. With only one zone per monitor there is no neighbouring zone to resolve to, so with `fancyzones_moveWindowAcrossMonitors` enabled FancyZones threw an already-recognised window to the *other* monitor's zone, and on a single monitor the key no-op'd until every retry and the shift-drag fallback were burned. One exhausted window also aborted the whole snap pass, stranding every later desktop at the pre-snap inset size. The wrong-monitor-after-`Reset-Windows` variant has a different trigger: applying the zone grids (`Apply-FancyZones`) can make FancyZones relocate remembered windows across monitors from `app-zone-history.json` *before* placement runs, so the pass fullscreened the window wherever the history had dragged it.

**Solution:** This now self-corrects. 0.1.44 replaced the ambiguous `Win+Up` with direct placement (`Invoke-SingleZoneWindowPlacement` via `SetWindowPos`) verified by `Wait-WindowRect`; 0.1.49 refined the workspace flow to `Invoke-SingleZoneWindowSnap`, which makes `Win+Up` deterministic again by clearing the stale FancyZones assignment that caused the ambiguity in the first place (see the next two sections), so those windows are also registered as zoned. The `Fullscreen` workspace resolves each window's monitor from a snapshot taken *before* the zone grids are applied, so a window is fullscreened wherever it sat when the workspace was invoked, and the snap pass records failures and continues instead of aborting on the first stubborn window. The `Fullscreen` simple layout still places directly (its windows sit on invisible desktops FancyZones' own paths cannot reach), so those windows are not registered in FancyZones' zone history; manual `Win+Arrow` on them still works because `fancyzones_moveWindowsBasedOnPosition` resolves zones from position, not history.

```powershell
# Per-window trace: look for "direct single-zone placement (verified at zone position)"
Set-LogLevel Verbose { Set-WorkspaceWindowLayout -WorkspaceName Fullscreen }
```

### Fullscreen Window Slightly Smaller Than Its Zone

**Problem:** A window with `Zone = "Fullscreen"` (or every window in the `Fullscreen` workspace) ends the pass *almost* right: correct monitor, correct desktop, but a thin strip of desktop shows down its left, right and bottom edges, and it looks a few pixels smaller than the neighbouring windows that snapped normally. Pressing `Win+Arrow` on it afterwards visibly finishes the job. The run reports a clean pass with every window verified.

**Why it happened:** Placing a window directly (the 0.1.44 fix above) put the window's **frame** rectangle at the zone rectangle. `SetWindowPos` and `GetWindowRect` both work on the frame, which extends past the window you see by the DWM invisible resize border - about 7px on the left, right and bottom at 100% scaling. FancyZones sizes a snapped window against the **visible** frame instead, so a keyboard-snapped window's `GetWindowRect` deliberately overhangs its zone by that border while the window itself sits flush. Directly placed windows got no such compensation and were inset by the border instead. Nothing caught it because the geometry checks are looser than the error: `Wait-WindowRect` allows 20px and the final workspace verification allows 50px, both deliberately, so applications that enforce their own size constraints do not false-fail.

**Solution:** This now self-corrects. The workspace flow snaps single-zone windows through FancyZones again (`Invoke-SingleZoneWindowSnap` - see the next section), which produces FancyZones' own compensated geometry by construction, and verification compares the frame rect a snap actually produces: the zone grown by `Get-WindowFrameMargin` (`DWMWA_EXTENDED_FRAME_BOUNDS` against `GetWindowRect`) - on a 3440x1440 work area, the fullscreen zone `(3, 3) 3434x1434` lands at `(-4, 3) 3448x1441`, exactly where a manual `Win+Up` puts the same window. Where direct placement still runs (the `Fullscreen` simple layout), `Invoke-SingleZoneWindowPlacement` grows its target by the same margins, so its geometry matches too. Borderless and console windows measure zero margins and use the zone rectangle unchanged; an unreadable measurement falls back to zero margins, which is simply the previous behaviour. **The native layer is compiled once per PowerShell session and cannot be recompiled in place**, so a session started before this release keeps the old geometry until you open a new one.

```powershell
# Per-window trace: look for "Frame compensation for [...]" before each placement
Set-LogLevel Verbose { Set-WorkspaceWindowLayout -WorkspaceName Fullscreen }
```

### Fullscreen Window Not Registered With FancyZones

**Problem:** A fullscreen window opened by a workspace looks perfectly placed, but FancyZones does not treat it as zoned: it is skipped when FancyZones relocates windows on a zone-set or display/resolution change, and it has no entry behind "move newly created windows to their last known zone". A window you snapped by hand with `Win+Arrow` does not have the problem.

**Why it happened:** Between 0.1.44 and 0.1.48, single-zone windows were placed with a plain `SetWindowPos`. That reproduces a snap's geometry but never tells FancyZones anything: FancyZones only registers a window it moved through its own paths - a `Win+Arrow`, a shift-drag, or its own relocation - stamping it with the `FancyZones_zones` window property and writing `app-zone-history.json`. Direct placement sets neither. And the reason 0.1.44 stopped using `Win+Up` was itself a registration effect: the marker survives every programmatic move, so a window `Reset-Windows` had gathered was still assigned to its old zone, and FancyZones' position-based `Win+Arrow` excludes assigned zones - on a one-zone grid that leaves nothing to move to, so the key no-op'd (one monitor) or threw the window to the other monitor's zone (`moveWindowAcrossMonitors`).

**Solution:** This now self-corrects in the workspace flow. `Invoke-SingleZoneWindowSnap` clears a stale assignment (`Clear-FancyZonesWindowAssignment`) so `Win+Up` resolves deterministically into the single zone, centers the window in the zone at double the shared inset so the position-based move has one clearly-containing zone to pick, sends `Win+Up`, and falls back to shift-drag (FancyZones' real drag path, which registers just as well). The `Fullscreen` simple layout deliberately keeps direct placement: its windows sit on invisible desktops, and registering requires FancyZones' own keyboard or drag path, which only works on the visible desktop.

One caveat is FancyZones' own and no snap method avoids it: `app-zone-history.json` has no per-window identity, so several windows of one process spread across several desktops contend for a single entry and only one of those desktops keeps FancyZones' tracking once a desktop switch rebuilds the work area. The snap itself is correct on every desktop - see [Changing The FancyZones Layout Re-Tiles Some Desktops But Not Others](#changing-the-fancyzones-layout-re-tiles-some-desktops-but-not-others) below.

```powershell
# Per-window trace: "Snapped [...] => Win+Up (registered, verified at zone position)"
Set-LogLevel Verbose { w <workspace> }
```

### Changing The FancyZones Layout Re-Tiles Some Desktops But Not Others

**Problem:** After a workspace open, the FancyZones layout hotkey (`Win+Ctrl+Alt+<n>`) re-tiles the windows on one desktop as expected, while on another the zone grid changes but the windows do not move at all. The desktops that work usually hold a window of an application that appears only ONCE in the workspace (VS Code); the ones that do not hold windows of an application that appears on several desktops (Firefox).

**Why it happens:** FancyZones relocates only the windows it currently tracks in that work area's live window-to-zone map, and it rebuilds that map from `app-zone-history.json` every time a desktop switch recreates the work area. That store has no per-window identity: it is keyed by **app path** plus monitor plus virtual desktop and holds exactly one zone entry per key, and every virtual-desktop sync re-stamps the whole file onto whichever desktop is current at that moment. A workspace open creates and destroys desktops, so the sync fires repeatedly and keeps moving which single desktop owns a given application's row. Eight Firefox windows spread over seven desktops therefore contend for one row: at most one of those desktops re-seeds and the rest are left untracked. Nothing else about those windows is wrong - they are placed flush in their zone and still carry the `FancyZones_zones` assignment marker, so the workspace's `(registered, verified at zone position)` report is accurate. The tracking is lost afterwards, at the work-area rebuild, which is why no amount of care in the snap prevents it.

**Solution:** None from this side; it is FancyZones' own per-application bookkeeping. Re-running the workspace open puts everything back, and a manual `Win+Arrow` on an affected window once the desktops have settled rewrites the row for that desktop (taking it from whichever desktop held it before). Confirm the diagnosis in FancyZones' own log under `%LOCALAPPDATA%\Microsoft\PowerToys\FancyZones\Logs`: a desktop that re-seeds logs the lookup AND a hit, a desktop that does not logs only the lookup.

```text
# Re-seeded - this desktop follows a layout change
Get Code.exe zone history on work area: <device>_<desktop-guid>
App zone history found on the work area <device>_<desktop-guid>
Add app zone history, device: <device>_<desktop-guid>, layout: {...}

# Not re-seeded - this desktop ignores a layout change
Get firefox.exe zone history on work area: <device>_<desktop-guid>
Get firefox.exe zone history on work area: <device>_<desktop-guid>
```

The `registry:` list in FancyZones' `Synced virtual desktops` lines is in desktop order, which is how a GUID above maps back to a desktop number.

### Windows Left On Other Desktops After Reset-Windows

**Problem:** `Reset-Windows` reports a clean pass, but a window is still sitting on another virtual desktop. The left-behind window is typically one of several from the same process - one Firefox window while its siblings moved, or one Windows Terminal window.

**Why it happens:** The upstream `Move-Window` cmdlet (MScholtes VirtualDesktop) has a silent fallback: when the requested window's view cannot be moved, it moves the process's MAIN window instead - a different window of the same process - and does not throw. Multi-window processes are therefore the usual victims. `Move-WindowToVirtualDesktop` verifies each move and returns `$false` when the window did not land, but that result used to be swallowed: the cmdlet's own output (the Desktop object) leaked into the function's pipeline output, and a two-element array is truthy in PowerShell, so `Move-Windows` counted the failure as moved and never retried.

**Solution:** This now self-corrects. The leaked output is discarded, so failed moves engage the retry ladder in `Move-Windows` (and `Set-WindowLayouts` / `Snap-AllWindows`), and after the move pass up to three convergence rounds re-enumerate the windows fresh, re-check every one against the target desktop, retry each straggler at most twice, and report anything they cannot recover as a failure instead of a clean pass. Re-enumerating (rather than re-checking the list the first pass saw) also catches a window that had no title while it loaded, which the first enumeration skips entirely. `Center-Windows`, the last step of the reset, verifies every placement with `Wait-WindowRect` too, runs the same kind of convergence rounds for window positions, and lists the windows it could not center in normal mode:

```powershell
# Per-window trace: look for "Convergence round N", "Recovered" (a round fixed it)
# or "could not be brought to Virtual Desktop" (reported failure)
Set-LogLevel Verbose { Reset-Windows }
```

If a window is still reported after every round, it is one the desktop manager refuses to move for this shell (typically an elevated process - run the reset from an elevated terminal, or close that window by hand).

### The Left (Or Right) Half Of The Desktop Ignores The Mouse While A Workspace Is Open

**Problem:** With a workspace open, desktop icons under one half of the primary monitor cannot be clicked, dragged or right-clicked, on every virtual desktop, even ones that show no window there. `Win+D` makes the desktop clickable again, and so does opening any window (File Explorer) over that area. The dead area is exactly the zone the layout assigns to WhatsApp - a `Left` zone gives a dead left half.

**Why it happens:** The Store WhatsApp (`WhatsApp.Root`) renders in a WebView2 child process (`msedgewebview2`), and that process keeps an unowned top-level helper window (class `Chrome_WidgetWin_1`, title `WhatsApp`) sized to WhatsApp's client area. The helper is a layered window with alpha 0 (invisible), `WS_EX_TOOLWINDOW` (no taskbar button) and `WS_EX_NOACTIVATE`, but it lacks `WS_EX_TRANSPARENT`, so it still receives mouse hit-tests. It belongs to no virtual desktop: `Get-DesktopFromWindow` cannot resolve it and DWM never cloaks it, so Windows draws it on every desktop. While WhatsApp sits on the desktop you are looking at, its own window covers the same area and the helper is harmless. The moment the layout moves the WhatsApp main window to its desktop (`Move-WindowToVirtualDesktop` moves only the WinUI top-level handle), the invisible helper stays behind on every other desktop and swallows every click in that zone. The module never sees it either: `GetAllWindows` skips tool windows without `WS_EX_APPWINDOW`, so no layout, snap or reset pass touches it. `Win+D` works because it minimizes every window, the helper included.

**Solution:** None in WinuX yet - this is WhatsApp's WebView2 host, not the layout code. Confirm it is this window before suspecting the layout:

```powershell
# Expect one invisible Chrome_WidgetWin_1 window titled "WhatsApp" from msedgewebview2 whose parent is WhatsApp.Root
Get-Process msedgewebview2 | Where-Object { (Get-Process -Id $_.Parent.Id -ErrorAction SilentlyContinue).ProcessName -eq 'WhatsApp.Root' } | Select-Object Id, MainWindowHandle

# The desktop where WhatsApp actually lives is unaffected; closing WhatsApp clears every desktop
Get-Process WhatsApp.Root | Stop-Process
```

Workarounds: switch to the WhatsApp desktop and press `Win+D` there when you need the icons, or open WhatsApp Web through the browser (a browser group holding `https://web.whatsapp.com/`) instead of the Store app for workspaces where the desktop must stay clickable. A proper fix would move the helper window along with its parent (the same desktop move, applied to the same-titled top-level windows of child `msedgewebview2` processes) if the desktop manager accepts them.

### Kill-All Leaves A Window Or Process Behind

**Problem:** `Kill-All` prints its success line, but an application is still open afterwards. It happens to the same app on some runs and not on others, or always to a particular kind of window: an undocked DevTools or Picture-in-Picture window, an installed web app, a Store (UWP) app.

**Why it happened:** Three gaps in the discovery, none of them reported. (1) `Terminate-AllProcessesWithVisibleWindows` selected processes by `MainWindowTitle`, and .NET's main window is the first visible unowned window of the process in z-order, titled or not: a process whose untitled helper window happened to sit on top reported an empty title and was skipped, and because z-order follows focus history the same app was seen on one run and missed on the next. Packaged apps were missed the same way, their frames belonging to `ApplicationFrameHost`. (2) `Terminate-AllBrowserProcesses` posted `WM_CLOSE` only to browser windows whose title matched the brand regex ("Mozilla Firefox", "Google Chrome"), so every browser window without the suffix stayed open, and the browser process itself is deliberately never force-killed. (3) Nothing verified anything: `WM_CLOSE` is asynchronous and `Stop-Process -Force` returns before the process is gone, so a dialog that swallowed the close ("close all tabs?", unsaved changes) or an access-denied kill on an elevated app went unnoticed.

**Solution:** Discovery is now window-side (`Get-VisibleWindowProcess` groups every visible titled window by owning process), every visible window of a targeted browser process is closed, both steps wait for their work to land and retry or report, and `Kill-All` ends with a survivor audit (`Report-KillAllSurvivors`) that names every window still open and turns the closing line into a warning:

```powershell
# Ends on "Kill All finished successfully!" only when nothing survived;
# otherwise lists each surviving window as "title (process, PID n)"
Kill-All

# Preview what a run would consider, without killing anything
Get-VisibleWindowProcess | Format-Table ProcessName, Id, MainWindowTitle
```

A browser window named by the audit is holding a dialog that wants an answer; answer it and run `Kill-All` again. An elevated app (Task Manager, an installer) cannot be killed from a non-elevated shell - close it by hand or run the cleanup elevated. When such an app is hidden in the tray, the `Terminating All Named Processes` step names it and the closing line counts it as still running.

### FancyZones Not Running

**Problem:** Zone snapping doesn't work.

**Solution:**

```powershell
Start-FancyZones

# Stronger recovery path (recommended for stubborn snap failures)
Start-FancyZones -ForceRestart -MaxWaitSeconds 20

# Or restart PowerToys
Stop-Process -Name "PowerToys" -Force
Start-Process "C:\Program Files\PowerToys\PowerToys.exe"
```

`Set-WorkspaceWindowLayout` performs this forced restart path automatically before every retry, and follows it with `Apply-FancyZones -Force`.

A forced restart is quick when PowerToys is healthy: `PowerToys.exe` has no main window to close, so `Stop-PowerToysCompletely` skips its graceful wait and the kills land in well under a second, and FancyZones is back and verified about 1 to 1.5 s after the relaunch (the PID-stability sampling of a young process is most of that). Under `Set-LogLevel Verbose` the restart prints `PowerToys has no main window to close - skipping the graceful wait` and `FancyZones started and passed readiness checks (PID: n, ready after Nms)`. A restart that takes several seconds is PowerToys itself starting slowly (disk, antivirus, a settings migration after an update), not the flow waiting.

**Why both steps:** a restart alone does not fix a wrong layout. FancyZones reloads `applied-layouts.json` on startup but does not re-assert the live zone grid, and that same file is what the idempotency check reads - so an ordinary re-apply reports "Already Applied" for every monitor and sends nothing. If the live grid is stale or was never applied (FancyZones was down, crash-looping, or missed the hotkey), every retry snaps into the same wrong grid and cannot converge. `-Force` skips the check and re-sends the shortcuts.

To reset the zone grid by hand after FancyZones has been misbehaving:

```powershell
Start-FancyZones -ForceRestart -MaxWaitSeconds 20
$config = Import-PowerShellDataFile -Path "<layout>.psd1"
Apply-FancyZones -MonitorConfig $config.Monitors -Force
```

### FancyZones Snap Fails After Editing custom-layouts.json

**Problem:** `Snap-AllWindows` fails to verify snap positions or snaps windows to wrong zones after editing layouts in `custom-layouts.json`.

**Solution:** Run the configuration validator to find drift between the FancyZones files and `Configuration.psd1`:

```powershell
Test-FancyZonesConfiguration
```

It reports unknown layouts, `ZoneNameMappings` indices out of range, `LayoutNumbers` names that no longer exist, `layout-hotkeys.json` uuid mismatches (which make `Apply-FancyZones` apply the WRONG layout), and grid percentage axes that do not sum to exactly 10000. `Set-WorkspaceWindowLayout` runs the same validation automatically at the start of every workspace open.

**Why spacing is not the culprit anymore:** any `spacing` value and any zone definition (grid or canvas) is supported. FancyZones insets edges that touch the work-area border by the full spacing value, and interior edges by `Floor(spacing/2)` per zone; a zone spanning multiple cells absorbs the spacing between them. `Get-FancyZoneCoordinates` replicates this exactly, so the computed rectangles match what FancyZones snaps to regardless of spacing. If verification still fails, the mismatch is configuration drift - which is what `Test-FancyZonesConfiguration` pinpoints.

If a workspace layout reruns after a snap failure, the recovery path now resizes only the failed window handle before retrying. Other open windows are left untouched.

### Alongside Workspace Opens With Windows Missing Or In The Wrong Zones

**Problem:** `w <workspace> -Alongside` fills only some of the layout's zones, and the arrangement looks progressively more scrambled each time it is rerun. A normal (non-alongside) open of the same workspace is fine.

**Solution:** Update to a build where `Open-Workspace` forwards `-Alongside` to the workspace's actions. Then confirm the shortfall is gone - a starved pass now says so explicitly:

```powershell
Set-LogLevel Verbose { w <workspace> -Alongside }
```

Look for `Layout short by N window(s) - placed X of Y entries!`. If it still appears, the workspace genuinely does not open enough windows for its layout: compare the layout's entry count against what its `Open-*` actions launch.

**Why:** An alongside open may only position the windows it created - every window captured before it belongs to whichever workspace is already running and is deliberately refused. A count-based opener such as `Open-Browser -Instances 33` used to read that as "ensure 33 exist", so with Chrome already open it launched fewer than 33 (or none) and the layout was handed too few usable windows. The pass then reported success anyway (alongside skipped verification entirely), `CurrentLayout.txt` recorded the partial arrangement as the truth, and the next open pinned windows to those wrong zones - which is why it compounded rather than merely repeating.

Three changes fix it: `-Alongside` is forwarded to every action that declares it (so `-Instances N` opens N **new** windows), alongside verification is scoped rather than skipped (only the entries this pass placed, matched only against this open's windows), and a genuine shortfall is reported once with both counts instead of a verbose-only per-entry line.

### Plain Workspace Open Reports The Terminal As "Window not found" While An Alongside Workspace Is Tracked

**Problem:** A plain `w <workspace>` places every window except Windows Terminal, reporting `Layout short by 1 window(s)` and `[WindowsTerminal] ... Actual => Window not found` on every retry, although the terminal is plainly open. The session log shows `Preserving live alongside workspace(s) => [<other>]` near the top.

**Solution:** Update to a build where tracker records are resolved by [Resolve-TrackedWorkspaceWindow](../modules/workflow.md#resolve-trackedworkspacewindow). On an older build, reopening the alongside workspace (`w <other> -Alongside`) rewrites its record with a live handle.

**Why:** The alongside workspace's terminal window had since closed, but its tracker record survived because another of its windows was still alive. Every Windows Terminal window lives in one process under a generic title (`PowerShell`), so re-resolving that dead record by process id or title landed on the one terminal left - the plain session's own - and marked it protected. The plain layout never claims a protected window, so it reported the terminal as missing. Terminal records now resolve by handle only, and the process-id step applies only to a process with a single live window.

### A Many-Window Browser Workspace Doubles Up The First Desktops And Starves The Last Ones On Its First Pass

**Problem:** A workspace whose layout repeats the `Browser` entry across many desktops (the shipped `Example` with 33 Chrome windows, say) reports `Layout short by N window(s) - placed X of Y entries!` with `Y` larger than the layout, then a verification block listing every window of the last desktops as `Window not found` or `On desktop <earlier one>`, and only the in-process retry ends with `Workspace layout applied successfully!`. The open takes two to three times as long as a clean one. The browser launched exactly as many windows as the layout has zones.

**Solution:** Update to 0.1.57 or later. The verbose run shows the fix in effect:

```powershell
Set-LogLevel Verbose { w <workspace> }
```

Before it, the tail after the wait printed one `Catch-all entry [...] has a window that appeared after its desktop's pass - placing it in the tail` line per entry the early desktops had already placed, and `finishing the remaining [N]` named more entries than were left. After it, the line reads `... unplaced window(s), all owed to the N entries the tail still places - its placed entries stay skipped`, and the remaining count equals the entries the per-desktop passes did not place.

**Why:** While the later desktops' windows were still loading, `Set-WorkspaceWindowLayout` decided which already-placed entries to run again in the tail with the rule "a catch-all entry re-runs when any unplaced window of its process exists" - written for the second VS Code window of a two-project open. Every browser entry shares one process key, so that rule re-queued every entry the early desktops had placed. They ran first in the tail, claimed the later desktops' windows (a second copy in every zone), and the last entries found nothing. The rule now compares counts - a placed entry re-runs only when the unplaced windows outnumber the entries the tail still has to place, and only as many placed entries as there are surplus windows re-run - and `Set-WindowLayouts`' duplicate-key claim prefers a candidate already on the entry's desktop, so the early move's assignment survives the tail.

### Workspace Rerun Fails With `Cannot convert value "1|<timestamp>" to type "System.Int32"`

**Problem:** A workspace open fails verification, escalates to a fresh shell as announced (`Rerunning workspace setup in a fresh shell ... (attempt 1/2)`), and the respawned run then aborts the moment it needs the rerun counter - twice, because the `catch` block reads the same counter:

```text
=> Error applying workspace layout: Cannot convert value "1|1788349256" to type "System.Int32". Error: "The input string '1|1788349256' was not in a correct format."
=>    Stack trace => at Set-WorkspaceWindowLayout, ...\Modules\Window\Functions\Set-WorkspaceWindowLayout.ps1: line 1334
=> Error executing action [Set-WorkspaceWindowLayout] for workspace [MyWorkspace]: Cannot convert value "1|1788349256" to type "System.Int32". ...
```

The same respawned run also never behaves as a window-only retry - no forced FancyZones re-apply, and no `Window-Only Retry Mode` line under `Set-LogLevel Verbose` - even though the run that escalated announced one.

**Why it happened:** The rerun state (`WORKSPACE_RERUN_COUNT`, `WORKSPACE_WINDOW_ONLY_RETRY` and the two informational marker variables) is written twice: plain into the process environment, and stamped as `value|unix-timestamp` into the User-scope environment - the mirror that outlives the respawn (see `Get-WorkspaceRerunMirror`). Windows Terminal generates a new environment block for every session it starts (its `reloadEnvironmentVariables` setting, on by default), built from the registry rather than inherited from the shell that ran `wt`, so the respawned shell's process copy of each variable **is** the stamped mirror value. `Set-WorkspaceWindowLayout` preferred the process copy whenever one existed and read it as plain: `[int]"1|1788349256"` threw, and `"1|..." -eq '1'` was false, so the window-only marker was ignored. The count mirror had already been consumed on the way to the error, so nothing was left behind afterwards - the rerun chain simply ended with the layout unverified.

**Solution:** This now self-corrects (0.1.51): a process copy carrying the stamp is skipped and the mirror is used instead, so the counter counts, the two-rerun cap holds across respawns, and the respawned run really is a window-only retry. The shell a rerun respawns into is a fresh session and loads the fix automatically; only the shell you are typing in keeps the old code until you restart it. Nothing needs cleaning up after an interrupted rerun chain - a stale mirror ages out after 10 minutes and is consumed on the next open regardless - but both copies can be inspected, and the mirror cleared, by hand:

```powershell
# What this shell inherited (stamped) versus what the mirror currently holds
$env:WORKSPACE_RERUN_COUNT
[Environment]::GetEnvironmentVariable('WORKSPACE_RERUN_COUNT', 'User')

# Clear a mirror by hand (one User-scope broadcast each)
Set-WorkspaceRerunMirror -Name 'WORKSPACE_RERUN_COUNT' -Value $null
Set-WorkspaceRerunMirror -Name 'WORKSPACE_WINDOW_ONLY_RETRY' -Value $null
```

### Every Workspace Open Switches Through All Desktops To Apply FancyZones

**Problem:** A plain rerun of a workspace that is already laid out still cycles through every virtual desktop before the windows are waited for - `Switching to Desktop [1]`, `[2]`, `[3]`, `Switching back to desktop [1]` in the session log, roughly 0.6 s per desktop - although `applied-layouts.json` already holds the right layout for every one of them and `Apply-FancyZones` documents an idempotency skip for exactly that case.

**Why it happened:** `Apply-FancyZones` compares its target against the applied-layouts state under an instance-qualified key, `EDID|INSTANCE:{DesktopGUID}`, so two identical monitors can be told apart. The instance came from `GetMonitorDeviceInfo` in `WindowNative.cs`, which called `EnumDisplayDevices` without `EDD_GET_DEVICE_INTERFACE_NAME` and therefore received the device-class form of the ID - `MONITOR\DELA1A8\{4d36e96e-e325-11ce-bfc1-08002be10318}\0004` - whose braced segment is the monitor device CLASS GUID, identical for every monitor on every machine. FancyZones derives `monitor-instance` from the interface-name form - `\\?\DISPLAY#DELA1A8#4&1cfdc60e&0&UID8262#{...}` - so the key the check built could never match the key the file held, and every desktop fell through to a hotkey re-send.

**Solution:** Fixed in 0.1.52: the enumeration now asks for the interface name and takes the same two segments FancyZones does. Cold opens, where every desktop is new and nothing can be "already applied", no longer switch either: the layouts are written into `applied-layouts.json` and proved with one probe shortcut (see "Zone Layouts Reach FancyZones Through applied-layouts.json, Not Through Shortcuts" below), so `Switching to Desktop [n]` before the wait phase now means a desktop fell back to the shortcut pass. The native type is compiled once per process, so the fix takes effect in a new shell, not in one that already loaded the Window module. To confirm, open a workspace twice in a row under `Set-LogLevel Verbose { w MyWorkspace }` - the second run logs `all layouts already applied, skipping switch` per desktop and no `Switching to Desktop` lines - or, with `WorkspaceBenchmark.Enabled` set, compare the `FancyZonesSeconds` column of two consecutive runs:

```powershell
Get-WorkspaceBenchmark -Workspace MyWorkspace -Last 5 -Formatted
```

### Measuring Where A Workspace Open Spends Its Time

**Problem:** A workspace open feels slow, or a change was made to speed it up, and the only number available is the `Workspace(s) opened in N seconds` line.

**Solution:** Opt in to the workspace benchmark in `Configuration.local.psd1`:

```powershell
WorkspaceBenchmark = @{
    Enabled = $true
}
```

Every open then appends a row to `WorkspaceBenchmark.csv` next to the session logs (launch actions, then each layout phase - `Preamble`, `Desktops`, `FancyZones`, `Wait`, `Normalize`, `Position`, `Snap`, `Verify`, `Retry`, `Save` - plus the attempt count and outcome) and ends with the workspace's recent runs as a table, the same view `Get-WorkspaceBenchmark -Workspace <name> -Formatted` prints. `Display = "Line"` prints one `Timing [Workspace] => actions 0.8s | fancyzones 3.8s | wait 15.1s | ...` line instead, `"None"` only records. Compare runs with `Get-WorkspaceBenchmark`; read `Attempts` and `Outcome` before the seconds, because a faster run that needed a retry is not faster:

```powershell
Get-WorkspaceBenchmark -Workspace MyWorkspace -Formatted
Get-WorkspaceBenchmark -Summary -Formatted
```

`wait` is application start-up (VS Code, Claude Desktop, browser pages resolving their titles) plus a one-second stability floor per window and cannot be reduced from this side; `fancyzones` and `snap` scale with the number of virtual desktops, because each desktop switch costs roughly 0.5 to 0.8 s.

### Deciding Whether A Layout Flag Actually Makes Opens Faster

**Problem:** A few opens with `FancyZonesApplyMethod = "Hotkeys"`, `WorkspaceLayoutPipelining = $false` or `WorkspaceLayoutPrepareEarly = $false` looked faster than a few opens without, but the benchmark rows do not record which flags were on, the runs were not torn down the same way, and `WaitSeconds` swings from 0.1 s (warm) to 19 s (cold) between opens of the very same configuration - more than any flag can move.

**Solution:** Let `Measure-WorkspaceOpen` run the experiment. It tears down (`Kill-All -Skip Docker`), settles, puts one variant's values into the live configuration, opens through the real `Open-Workspace`, collects the row, and repeats in interleaved rounds so a slow hour hits every variant alike; warm-ups are discarded, every flag in effect is stamped on every row, and the configuration is restored at the end. The summary is per variant, by median, with `Clean` and `Retries` to read first:

```powershell
Measure-WorkspaceOpen -DryRun                                          # the plan for the shipped Example workspace, nothing runs
Measure-WorkspaceOpen WinuX                                            # your workspace: Baseline + each flag flipped alone, 5 rounds
Measure-WorkspaceOpen MyWorkspace MyProject -MaxMinutes 20        # a workspace that needs a project, with a time budget
Measure-WorkspaceOpen WinuX -Setting FancyZonesApplyMethod -Runs 8     # one flag, File against Hotkeys
Get-WorkspaceOpenMeasurement -Formatted                                # the table again, after the scrollback is gone
```

Judge each flag by the phase it controls (`MedianFancyZones` for the apply method, `MedianWait` and `MedianPositionSnap` for pipelining, `MedianTotal` for the early preparation) and only then by the total; the `Verdict` column says `Noise` when the difference is smaller than the spread between opens of the same configuration. Run it from a terminal you can leave alone. The experiment's opens are tagged in `WorkspaceBenchmark.csv` and `Get-WorkspaceBenchmark` leaves them out of the everyday history unless asked (`-IncludeMeasured`).

### Layout File Not Found

**Problem:** "Cannot find layout file" error.

**Solution:**

1. Check file exists for your machine type:

```
Modules/Window/Layouts/PC/WorkspaceName_PC.psd1
```

2. Check machine type:

```powershell
$MachineType  # Should match folder name
```

### Zone Layouts Reach FancyZones Through applied-layouts.json, Not Through Shortcuts

**Problem:** A workspace open applies its zone layouts without visiting the desktops, or the verbose log shows `Writing FancyZones layouts for [n] desktop(s) into applied-layouts.json...` followed by `using the shortcut pass`, and you want to know which path ran and why.

**How it works:** `Apply-FancyZones` writes the entries for every desktop of the workspace straight into FancyZones' `applied-layouts.json` (`Write-AppliedFancyZonesLayouts`); FancyZones watches that file and reloads it. One probe shortcut on the current desktop then makes FancyZones save its in-memory layout map back to the file, and `Test-AppliedFancyZonesLayouts` checks that every written entry survived - that is the proof the reload happened. Desktops that verify are done; any other desktop goes through the desktop-switching shortcut pass, which is why a partial fallback shows up as `[n] left to the shortcut pass` under `Set-LogLevel Verbose`.

**Reasons a desktop falls back:**

- `applied-layouts.json has no device entry for the attached monitor(s) yet` - FancyZones has never written an entry for that monitor (fresh PowerToys install, monitor attached for the first time). The shortcut pass runs once; FancyZones writes the entry as it applies the layout, and the next open uses the file.
- `FancyZones did not rewrite applied-layouts.json after the probe shortcut` - the probe shortcut was not processed (FancyZones still starting, hotkey hooks not live yet). The shortcut pass runs and the snap verification decides the outcome as before.
- `Duplicate` in the verification - FancyZones added its own entry next to the written one, meaning the cloned device block (serial number, monitor number) no longer matches its live work area. The shortcut pass repairs the file; the next open clones the fresh block.

**Confirming with FancyZones' own log** (`%LOCALAPPDATA%\Microsoft\PowerToys\FancyZones\Logs\<version>\log_<date>.log`): after a file-mode open every workspace desktop has an `Initialize layout on <monitor>_..._{desktop GUID}` line and no `Clone layout from` or `Set default layout on` line for that GUID. Either of the latter means FancyZones did not have the entry when it switched there.

**Forcing the old behaviour:** `FancyZonesApplyMethod = "Hotkeys"` in `Configuration.local.psd1` (the base ships `"File"`), then `Reload-PowerShellProfile`. Use it when a PowerToys update changes the file schema or the file watcher, and report the version so the writer can be adjusted.

### Two Identical Monitors Show The Same Zone Grid

**Problem:** With two monitors of the same model, a workspace that opened fine before a reboot no longer does: both monitors show the same FancyZones layout, and windows meant for the other grid cannot be snapped. Opening it again, restarting PowerToys and applying the layout by hand all end the same way.

**Why it happened:** Windows can give the monitors their display numbers the other way round after a boot. FancyZones accepts an entry of `applied-layouts.json` for a monitor when either the instance path or the display number fits, so an entry saved for one monitor then answers for both. Restarting FancyZones reloads the same entry.

**Solution:** Fixed. Every layout apply first corrects the entries of monitors of the same model ([Repair-FancyZonesMonitorIdentity](../modules/window.md#repair-fancyzonesmonitoridentity)), so opening the workspace once is enough. Under `Set-LogLevel Verbose` it logs `Tied FancyZones' entries for monitors of the same model to their own monitor`. That line also shows on the first apply after every FancyZones start, which fills in the serial numbers the correction leaves empty. Layout files and the configuration need no change.

### A Window That Will Not Snap Resets FancyZones Mid-Pass

**Problem:** Under `Set-LogLevel Verbose { w MyWorkspace }` the snap pass prints `Snap exhausted for [Title]...` and `Resetting FancyZones (snap exhausted for [Title])...`, followed by the PowerToys restart lines and `Writing FancyZones layouts for [n] desktop(s)`, then three more attempts on that window - all before the next window is snapped.

**Why it happened:** A window that failed keyboard AND shift-drag snapping three times is not a stubborn window; it is the signal that the zone grid it was snapped against is wrong (FancyZones wedged or holding a stale grid). The pass used to record the window, carry on snapping the rest against that same grid, and leave the recovery to `Set-WorkspaceWindowLayout`'s retry, which paid a full position-snap-verify cycle afterwards. It now resets FancyZones right there (`Snap-AllWindows -ZoneReset`, the same force-restart plus forced zone re-apply the retry uses) and gives that same window its whole attempt budget again.

**Solution:** Nothing to do when the second round verifies - that is the recovery working, at a cost of about 2.5 s. When the window fails the second round too, its failure record reads `after 6 attempts (unverified position, zone grid reset once)` and the open stops: it prints `Stopped: [Title] did not snap although FancyZones was reset!`, releases the keyboard and mouse, and neither retries nor reruns in a fresh shell. An open resets for a snap once; a later window that exhausts its attempts stops it straight away. The windows after it may be positioned but not snapped - open the workspace again once the cause is gone. A layout that produces this on every open has a zone or layout definition FancyZones cannot reproduce for that window - check its entry against `Visualize-Layouts` and `Test-FancyZonesConfiguration`.

### Desktops Are Positioned And Snapped Before The Wait Phase Ends

**Problem:** Under `Set-LogLevel Verbose` a workspace open shows `Desktop [2] is ready while the rest still load - positioning and snapping it now`, `[Setting Custom Window Layouts]` and `[Snapping Windows to FancyZones]` lines while `Waiting for:` lines are still being printed for other windows, and the benchmark's `WaitSeconds` is lower than before while `PositionSeconds` and `SnapSeconds` are unchanged.

**Why it happened:** This is per-desktop pipelining (`WorkspaceLayoutPipelining`, on by default). The wait ends when the slowest window of the whole workspace has been stable for a second, and every position and snap second used to be paid after that although the other desktops' windows had been stable for seconds. `Wait-ForWorkspaceWindows` now reports each desktop whose windows are all stable while others still load, and `Set-WorkspaceWindowLayout` positions and snaps that desktop right then, restricted to exactly the windows the wait confirmed for it. The tail after the wait finishes only the desktops that were not ready, verification stays global, and the in-process retry runs the full layout as before.

**Solution:** Nothing to do - it saves roughly the position and snap time of every desktop but the slowest one on cold opens. To compare the two orders, or if a layout misbehaves only with pipelining on, set `WorkspaceLayoutPipelining = $false` in `Configuration.local.psd1`, reload, and open the workspace again; `Get-WorkspaceBenchmark -Workspace MyWorkspace -Formatted` shows both runs side by side.

### Desktops And Zone Layouts Are Prepared Before The Applications Launch

**Problem:** A workspace open prints `Preparing MyWorkspace Workspace Layout` and the virtual desktop and FancyZones lines before the first application is launched, and the layout action afterwards reports `Virtual desktop count already matches` and `Already Applied` for every desktop. The benchmark row lists `Set-WorkspaceWindowLayout -PrepareOnly` in its `Actions`.

**Why it happened:** This is the early layout preparation (`WorkspaceLayoutPrepareEarly`, on by default). The layout preamble - RPC probe, layout file, validation, desktop resize, zone layouts - depends on no window, yet it used to run inside the layout action, after every application had been launched and while all of them were starting: 3.4 s on a cold 8-desktop open against 0.2 s on an idle machine. `Open-Workspace` now runs it first, as `Set-WorkspaceWindowLayout -PrepareOnly`, with the same parameters the layout action gets; the action then finds that work done. Its seconds are still booked under the `Desktops` and `FancyZones` phases of the row (the preparation's phase record is folded into the layout action's) and it counts as layout time, not as a launch action.

**Solution:** Nothing to do. A window-only retry is never prepared, and if the preparation fails the action does the work as before, so the open cannot end up without desktops or zone layouts. To compare, or if a workspace misbehaves only with the preparation on, set `WorkspaceLayoutPrepareEarly = $false` in `Configuration.local.psd1`, reload and open the workspace again.

### The Wait Phase Ends Sooner For Windows That Were Already Open, Or Abandons An Entry Another Workspace's Window Matches

**Problem:** Under `Set-LogLevel Verbose` the wait phase logs `stable on first sight (pre-existing window, 1s credited)` for some windows and completes without the usual `stabilizing: 1.0s remaining` lines for them; on an alongside open an entry logs `Abandoning wait for [...] - only windows of another workspace match after 10s` and the layout reports it `Not Found`.

**Why it happened:** Two trims to the wait, neither of which changes the stability rules. A window that existed before the open has nothing to stabilize, so on a plain open it counts as stable the first time an entry matches it; on an alongside open, and for protected windows on a plain open, it never matches an entry at all - the layout pass may not use it, and waiting a second for it only to refuse it hid a real shortfall behind a `found` entry. Such an entry is abandoned after the process-absent grace period (10 s) rather than the 60 s timeout, and the layout gives it one search instead of its 1.5 s not-found ladder. Windows the launch actions created earn the floor as before.

**Solution:** Nothing to do. The abandoned alongside entry is the shortfall the layout would have reported anyway (`Layout short by N window(s)`), now visible in the wait too; fix it by opening enough new windows for the alongside workspace (`Open-Browser -Alongside` opens N new ones). `MinimumStableDurationSeconds` is unchanged at 1 s for every window that appeared during the open.

### VS Code (Or Another Freshly Launched Application) Ends Up On The Wrong Virtual Desktop

**Problem:** After a workspace open the VS Code window is at its full zone size but on a desktop the layout does not assign it to; the open reported success, and the session log shows `Process fingerprint changed for [... - Visual Studio Code] (expected PID: N, current PID: 0)` followed by `Skipping ... - stale window handle could not be refreshed`.

**Why it happened:** VS Code's first window is replaced about 2 to 3 s after launch - same handle value, same title, same size, but owned by the main process instead of the launcher - and a window created at that moment appears on whatever virtual desktop is active, which during a per-desktop snap pass is not desktop 1. Three things had to line up for the open to still report success: the wait handed the window over before the replacement (a first cut of the 0.1.52 wait trims credited a freshly launched window the time it had been visible before the wait started, which put a 2-second-old VS Code over the 1 s floor), the snap pass refused the replaced window because its process id no longer matched the tracked one, and verification accepted the lone window at the zone bounds VS Code itself restores without looking at its desktop.

**Solution:** Fixed in 0.1.52 on all three counts: only windows that pre-existed the open skip the stability floor, `Resolve-PositionedWindowHandle` accepts the sole window that still carries the tracked title and process name when the tracked process is gone (so the snap pass moves and snaps it), and `Confirm-WorkspaceWindowPositions` fails an entry whose window sits on another desktop (`On desktop 4`, expected 3), which makes the in-process retry move it. A window already on the wrong desktop from an earlier open is put right by the next `w <Workspace>`.

### A Workspace Open Regularly Needs Two Attempts With Pipelining On

**Problem:** `Attempts 2` on most opens of a many-desktop workspace, the first verification failing with `on virtual desktop 4, expected 3` for a window a per-desktop pass had already snapped on desktop 3, and `No windows found after 3 attempts` inside several per-desktop passes under `Set-LogLevel Verbose`.

**Why it happened:** The wait matched entries by process OR title, so a browser entry whose title pattern contained `\bSEUP\b` matched the `seup-ui - Visual Studio Code` window, and the early move carried that window to the browser's desktop after VS Code's own desktop had been positioned and snapped; the new desktop check then failed the entry and the retry moved it back. Separately, a desktop was handed over as soon as its entries were stable on SOME window of their process (a `Slack` entry on a `Problem loading page` window), so its pass searched for a window that was not there yet and paid the 0.5 s + 1 s not-found ladder for it, inside the wait, per such entry.

**Solution:** Fixed in 0.1.52. An entry with a process pattern only ever matches windows of that process; the early move never touches a window a per-desktop pass already placed; a titled entry counts towards its desktop's hand-over only on a window whose title matches; and a per-desktop pass searches each entry once, leaving a miss to the pass after the wait. A catch-all entry (process, no title) whose process gained a window after its desktop's pass is run again in the tail, so both VS Code windows of a two-project open land in the zone.

### Workspace Open Reports Hundreds Of Seconds, Or A Layout Retry Reopens The Whole Workspace

**Problem:** `Workspace(s) opened in 597.1 seconds!` for an open that visibly took 20; or a standalone `Set-WorkspaceWindowLayout` in a project tab escalates and a fresh shell suddenly runs a complete `Open-Workspace` nobody typed.

**Why it happened:** `Open-Workspace` kept its start time and its resolved invocation in process environment variables (`OPEN_WORKSPACE_START_UTC`, `WORKSPACE_RERUN_COMMAND`) for the whole open. Every application and terminal tab the open spawned inherited them - Windows Terminal hands the `wt.exe` caller's environment to command-line-created panes - so a later open typed into one of those tabs measured from the earlier open's start, and a layout escalation there handed the inherited command to `ReRun-LastCommand`.

**Solution:** Fixed in 0.1.52. The start time is a local of the invocation, and the rerun command is Window-module state (`Set-WorkspaceRerunCommand` / `Get-WorkspaceRerunCommand`) that a child process cannot inherit. The only hand-over left is the alongside bootstrap, which sets `OPEN_WORKSPACE_START_UTC` for the relaunched shell so its summary includes the relaunch; that shell consumes it at entry. A shell started before the fix may still carry the old variables; `Remove-Item Env:OPEN_WORKSPACE_START_UTC, Env:WORKSPACE_RERUN_COMMAND -ErrorAction SilentlyContinue` clears them, and any new tab is clean.

### "ProjectOverrides [...]" Errors When A Layout Is Applied

**Problem:** `Client_PC.psd1 => ProjectOverrides [MyProject] - unknown project [...]`, `... entry [Code - ...] needs DesktopNumber and a Monitor label`, or `... zone [Right] does not exist in layout [Zero] (Monitor [Primary] desktop 2; zones: Full, Fullscreen)`, and the workspace opens with its base layout instead of the project's variant. `Validate-Layout` reports the same errors.

**Why it happens:** Every `ProjectOverrides` block of the layout file is validated on every open, selected or not, and a block with errors is not applied. A variant replaces whole desktop-and-monitor pairs, so each of its entries needs `DesktopNumber` and `Monitor`, and its `Zone` must exist in the zone layout that pair ends up with - the variant's `Monitors` over the base.

**Solution:** Use `ProjectActions` names in the key; give every override entry its `DesktopNumber` and `Monitor`; and when the variant uses zones the base layout of that desktop does not have, change the zone layout in the variant (`Monitors = @{ Primary = @{ VirtualDesktopLayouts = @{ 2 = "One" } } }`). Check without opening anything:

```powershell
(Merge-LayoutProjectOverrides -Config (Import-PowerShellDataFile <path-to-layout>.psd1) -Project MyProject).Errors
Visualize-Layouts -Layout Client_PC    # one "PROJECT VARIANT [MyProject]" drawing per variant
```

A variant cannot clear a desktop and monitor without replacing it; leave the pair out of the variant to keep the base entries.

### Two VS Code Windows Of One Workspace Land In The Same Zone, Or The Catch-All Leaves A Window Behind

**Problem:** A layout splits two VS Code folders across zones (`WindowTitle = "MyProject"` on the left, `WindowTitle = "MyProjectApi"` on the right, or a titled entry next to an untitled `Code` catch-all), and both windows end up in one zone, or the catch-all reports `Not Found` while a VS Code window sits unplaced.

**Why it happens:** A titled entry matches by title pattern, and a bare `MyProject` also matches the `MyProjectApi` window (and any file tab named `MyProject`). Every window is claimed by exactly one entry, and the untitled catch-all only takes windows no titled entry's title matches - so a too-loose title on one entry hands it its sibling's window, or keeps the catch-all away from a window it should take.

**Solution:** Anchor every VS Code title on the folder name as VS Code ends its caption - `<folder> - Visual Studio Code$` (`MyProject - Visual Studio Code$`, `MyProjectApi - Visual Studio Code$`) - so each pattern matches exactly one window. Several entries in one zone stack in file order, last on top. A single untitled `Code` entry is still the simplest choice when all VS Code windows belong in one zone. See [Several Windows of One Process](../configuration/guides/window/configure-window-layout.md#several-windows-of-one-process).

### Add-WindowLayout Wrote A Test Layout On A Different Machine Type

**Problem:** `Add-WindowLayout` without `-MachineType` created `<Workspace>_Test.psd1` although the shell runs on another machine type.

**Why it happens:** The default machine type is read from a configuration key that does not exist, so it always falls back to `Test`; the detected type lives in `$global:MachineType`, which the function does not consult.

**Solution:** Pass `-MachineType` explicitly (`Add-WindowLayout MyWorkspace -MachineType $global:MachineType`), or rename the generated file.

## fastfetch Logo Issues

Setting `Universal.FastFetchImageLogo` makes fastfetch render that image instead of the text logo,
in the two terminals that can display one - WezTerm and Windows Terminal. Every other host keeps the
text logo declared in the fastfetch configuration. The feature is gated twice: the
`PathTemplates.SymbolicLinks.PowerShell.AllHostsProfile` link has to exist, and the configuration
key has to be set. See [`Get-FastfetchLogoArgument`](../modules/system.md#get-fastfetchlogoargument)
and its [configuration guide](../configuration/guides/system/Get-FastfetchLogoArgument.md).

### Logo Is A Block Of Slashes Instead Of An Image

**Problem:** The logo renders as colored `/////` blocks, and `fastfetch --show-errors` prints
`Logo: getCharacterPixelDimensions() failed`.

This is fastfetch calling its own image path rather than going through the override. fastfetch
cannot measure a character cell in pixels on Windows - its `getCharacterPixelDimensions()` calls
`GetCurrentConsoleFontEx()`, which only works for ConHost - so `--logo-type sixel`, `chafa`,
`kitty` and `iterm` all fail under Windows Terminal and fall back to that placeholder.

**Solution:**

1. Confirm the override is loaded. The global function must exist, and it must be a `Function`, not
   the `Application`:

```powershell
(Get-Command fastfetch).CommandType   # Function
```

2. If it is `Application`, the all-hosts profile did not load. Check the symlink exists and points
   into the repository:

```powershell
Get-Item $PROFILE.CurrentUserAllHosts -Force | Select-Object Target
```

3. Recreate it if missing, then open a new tab. Requires an elevated shell:

```powershell
SymbolicLinkMaker -Name "PowerShell"
```

4. Never set `type` to `sixel` or `chafa` in the fastfetch configuration file. The config keeps the
   TEXT logo on purpose; the image is applied by command-line arguments, which is what makes the
   fallback in other hosts work.

### Image Logo Missing, Text Logo Shown Instead

**Problem:** The panel renders with the text logo in a terminal you expected an image in.

**Solution:** This is the designed fallback and it never reports an error. Turn on verbose logging
to see which check declined:

```powershell
Set-LogLevel Verbose { c }
```

The reasons, all of them deliberate:

| Debug line | Meaning |
| ---------- | ------- |
| `Universal.FastFetchImageLogo is not set` | The feature is off. This is the base configuration's state; set the key in `Configuration.local.psd1`. |
| `output redirected` | Output is being captured, not displayed. |
| `terminal has no supported image protocol` | Not WezTerm, and `$env:WT_SESSION` is unset - VS Code, ConHost, SSH, CI. |
| `terminal did not report its cell size` | The terminal ignored `CSI 16 t`. Windows Terminal answers only from 1.22.2362.0; check `(Get-AppxPackage Microsoft.WindowsTerminal*).Version`. |
| `discarded N queued keystroke(s) typed before the terminal was ready` | Informational. Characters typed into the tab before the shell was ready were dropped so they could not corrupt the cell-size reply; the image still renders. |
| `sixel encoding unavailable` | ImageMagick is not on PATH and the sixel cache is cold. Install it with `winget install ImageMagick.ImageMagick`. |
| `logo image not found` | The configured path does not exist. |

Note that [`Invoke-Fastfetch`](../modules/system.md#invoke-fastfetch) measures the
panel by running the fastfetch binary directly, bypassing the wrapper - so the text logo appearing
in a captured measurement is correct and expected, not the bug it looks like.

### Typing Into A Loading Tab Showed The Text Logo And Printed `[6;20;10t`

**Problem:** A new Windows Terminal tab (Win+<number> on the pinned taskbar entry) was typed into
before fastfetch had rendered. The panel came up with the text logo instead of the image, and the
prompt showed the tail of what was typed followed by garbage - `hub[6;20;10t` after typing `github`.

Windows Terminal accepts keystrokes long before the profile runs, so they were queued in the console
input buffer ahead of the terminal's `CSI 6 ; height ; width t` reply to the cell-size query. The
read used to stop at the first `t` it saw - the one in `git` - so the measurement failed and the
text logo was used, and the real reply was left in the buffer for PSReadLine to print as text.

**Solution:** Fixed in 0.1.53. [`Get-TerminalCellSize`](../modules/system.md#get-terminalcellsize)
now drains the queued input before it queries and reads until the complete report has arrived, so a
typed-ahead word can neither end the read early nor be mistaken for the reply. The characters typed
while the tab was loading are discarded - a debug line records how many - and typing resumes at the
prompt. Open a new tab to pick the fix up; the tab you typed the garbage into keeps the old code.

### Image Logo Overlaps The Info Panel

**Problem:** The image spills into the module list, or leaves a large gap before it.

The image is encoded to fit a block of character cells measured from the text logo it replaces, so
the two occupy identical space. A mismatch means the encoded size no longer matches the cell size in
use - most often a stale sixel cache after a font change that did not alter the reported cell size.

**Solution:**

1. Clear the cache and let the next call re-encode:

```powershell
Remove-Item "$env:LOCALAPPDATA\WinuX\SixelCache" -Recurse
```

2. Reset the font to the profile default, which is the size the block is judged against:

```
Ctrl+0
```

3. A wide, short text logo (a banner rather than a square block) gives the image a wide, short box
   to fit inside, so the image comes out small. Pass `-CellWidth` / `-CellHeight` explicitly, or
   point `-ReferenceLogoPath` at a logo with the proportions you want.

### Sixel Artifacts Or A Cleared Image After Resizing

**Problem:** The image vanishes, smears, or leaves fragments after resizing the window, scrolling
back, or switching tabs.

Windows Terminal's sixel implementation is young and does not always survive reflow. Nothing in
this repository can fix it.

**Solution:** Redraw the panel with `c`. WezTerm's inline-image path does not have this problem, so
prefer WezTerm if it bothers you.

### The Panel Is Cut Off, Or The Font Ends Up Tiny, After `c`

**Problem:** On a small display `c` leaves the panel wider or taller than the window, or shrinks the
font further than seems necessary.

`c` ([`Show-TerminalGreeting`](../modules/system.md#show-terminalgreeting), through [`Invoke-Fastfetch`](../modules/system.md#invoke-fastfetch)) resets the font
to the profile default, then presses `Ctrl+Minus` one step at a time - re-reading the window after
each - until the panel fits, `TerminalGreeting.Fastfetch.AutoFit.MaxShrinkSteps` steps (ships 10) have been taken, or
the terminal stops shrinking. It cannot shrink past Windows Terminal's minimum font, and it never
resizes the window itself.

**Solution:**

1. See what it measured and decided:

```powershell
Set-LogLevel Verbose { Show-TerminalGreeting }
```

The debug line names the panel size in cells, the window at the default font, the steps taken out of
the cap, the final window and whether the panel fits. A panel that `still overflows` after the full
cap - or after the terminal stopped shrinking - is wider or taller than the terminal can accommodate
at any font it will shrink to.

2. Make the panel smaller, which is the real fix: shorten the `custom` border rows in your fastfetch
   configuration, or use a narrower text logo (the image logo takes its cell block from the text
   logo, so it follows). Raising `TerminalGreeting.Fastfetch.AutoFit.MaxShrinkSteps` in `Configuration.local.psd1` (or
   `-MaxShrinkSteps` for one call) only helps while the terminal can still shrink.

```powershell
Show-TerminalGreeting -MaxShrinkSteps 20
```

   If the font shrinks further than you like, lower the cap instead - `MaxShrinkSteps = 0` resets to
   the default and never shrinks, and `AutoFit.Enabled = $false` skips the fit entirely.
   `Resolve-TerminalGreetingSettings` shows what `c` runs with and warns about a value out of range.

3. If the font shrinks when the panel looks like it should fit, check the `Ctrl+0` and `Ctrl+Minus`
   bindings still exist in Windows Terminal (they are defaults, but a custom `actions` list can drop
   them) - with either missing, the keystroke changes nothing and the loop stops after the first
   unchanged read.

## Browser Issues

### URLs Not Opening

**Problem:** `Open-Browser` does nothing.

**Solutions:**

1. Check browser is installed:

```powershell
Get-Command firefox -ErrorAction SilentlyContinue
```

2. Check browser groups exist. An invalid group name is reported and opens nothing, so a workspace action naming only invalid groups leaves its layout a window short:

```powershell
$Configuration.BrowserGroups
```

3. Try with explicit browser:

```powershell
Open-Browser AI -Browser Chrome
```

### Duplicate Group Names

**Problem:** Wrong URL opens.

**Solution:**
All names must be unique across all groups:

```powershell
# Bad - "Profile" used twice
@{ Personal = @( @{ Name = "Profile"; Url = "..." } )}
@{ Work = @( @{ Name = "Profile"; Url = "..." } )}

# Good - Unique names
@{ Personal = @( @{ Name = "PersonalProfile"; Url = "..." } )}
@{ Work = @( @{ Name = "WorkProfile"; Url = "..." } )}
```

### A Browser Group Is "Already Opened" But The Layout Reports "Window not found"

**Problem:** `Open-Browser` reports `[GroupName] is already opened!` and opens nothing, yet the workspace layout lists a browser entry under `Layout verification failed` whose `Actual` line reads `Window not found`.

**Why it happened:** By default a browser window is recognised by its title, and a window title shows only the active tab. The group was taken as open because some window's active tab matched one of its URL keywords - an unrelated page that happens to share a keyword, or a window that holds only part of the group. The layout entry's `WindowTitle` then matched no window, because the tab it names sits behind another tab or is not open at all.

**Solution:** Make the browser tab-aware in `Configuration.local.psd1`:

```powershell
Universal = @{
    Browsers = @{
        Firefox = @{ TabAware = $true }
    }
}
```

`Open-Browser` then reads every tab of the browser's windows ([Repair-BrowserGroupTab](../modules/application.md#repair-browsergrouptab)): a partial group gets its missing tabs opened in its own window, its tabs are put first in config order and its first tab is made active. The layout selects the tab a browser entry names ([Sync-BrowserLayoutTab](../modules/window.md#sync-browserlayouttab)) and reports `No tab matching [...] in any [...] window` when no tab anywhere matches, or `Tab matching [...] is open only in a [...] window that serves another entry` when the tab sits in a window that already shows another entry's tab: open it in a window of its own. A repository URL on a host listed in `BrowserGroupMatching.TabAware.RepositoryHosts` (GitHub ships there) matches only a tab whose title holds its `owner/repo`, and an owner or profile URL (`https://github.com/MyOrg`) only the owner's own page, so a group holding the owner page no longer reads as open because a repository tab of the same owner is open.

A page whose title does not resemble its URL (a local dev server titled after the app, or an owner page whose display name differs from the login, say) is not matched to its URL. Which tab the workspace layout makes active is set by the layout entry's `WindowTitle`, not by `BrowserGroups`.

See the [Open-Browser configuration guide](../configuration/guides/application/Open-Browser.md) and [Tab-Aware Browser Groups](../configuration/configuration-reference.md#tab-aware-browser-groups).

### A Tab-Aware Group Of Two URLs On One Site Keeps Opening Its Second Tab

**Problem:** A group holding two URLs of the same site (two accounts of one mail service, say) gets its second tab opened again on every `Open-Browser` run, although that tab is already open.

**Why it happened:** Both URLs share their keywords, and a tab whose page moved on (an opened message instead of the inbox) no longer matches either, so the second URL found no tab of its own and was reported missing.

**Solution:** Fixed. When another URL of the same host matched in the group's window and the window still holds a tab no URL was matched to, the URL is reported as unconfirmed instead of missing ([Get-BrowserTabRepairPlan](../modules/application.md#get-browsertabrepairplan)): nothing is opened, and `Open-Browser` prints a warning naming it. A tab that was really closed is still reopened once no unrecognized tab is left. Which of those tabs a workspace layout makes active is set by the layout entry's `WindowTitle`:

```powershell
@{ ProcessName = "firefox"; WindowTitle = "(.*Gmail.*|.*Inbox.*)"; Zone = "Left" }
```

## Git Issues

### Authentication Failed

**Problem:** `Update-Repositories` fails with auth error.

**Solution:**

```powershell
# Configure credential manager
git config --global credential.helper manager

# Or re-authenticate
gh auth login
```

### Repository Not Found

**Problem:** "Repository not found" error.

**Solution:**

1. Check URL is correct in `Universal.GitHub`:

```powershell
Private = @{
    WinuX = "/YourUsername/WinuX.git"  # Check username
}
```

2. For private repos, ensure you have access.

### The Default Branch Was Not Updated

**Problem:** `RepositoryUpdate.IncludeDefaultBranch` is on (or `-IncludeDefaultBranch` was passed), but `master` is still behind origin.

**Cause and solution**, by what the run reported for the default branch:

- **"has local commits origin does not" / "left untouched"** - the local default branch diverged. Git refuses anything but a fast-forward, on purpose, so nothing of yours is overwritten. Check it out and reconcile it by hand (`git switch master`, then rebase, merge or reset as appropriate).
- **"could not be fetched"** - offline, origin has no branch of that name, or the branch is checked out in another worktree (git refuses to fetch into a branch any worktree has checked out). Update it from that worktree.
- **"could not be determined" / "default branch unknown"** - the repository has no `origin/HEAD`, `RepositoryUpdate.DefaultBranch` is empty, and asking origin (`git remote set-head origin --auto`, which the update runs once on its own) failed too - usually because origin was unreachable. The next run asks again; or set the name in configuration.
- **"no local master"** - the default branch was never checked out in this clone. It is skipped, never created.
- **Only one branch is named** - the default branch is the checked-out branch, so the normal pull covered it.

### The Repository Update Runs In The Middle Of The Day

**Problem:** The automatic repository update starts in a terminal you open mid-morning, although it already ran when you started work.

**Cause:** The `RepositoryUpdate` startup task has `Frequency = "Interval"`: the next run is due `IntervalHours` after the last one, so with 24 hours a run at 10:15 yesterday makes the first shell after 10:15 today run it again, and the time drifts with every run.

**Solution:** Use `Frequency = "OncePerDay"` on the task - it runs once per day, at the first shell after its `DayStartHour` (default 6), or at the first prompt of a shell already open then. Then reload. `(Get-StartupTaskDefinitions -Name RepositoryUpdate).Parameters` shows the frequency in effect.

### No Prompt After The Startup Repository Update

**Problem:** A new shell prints the repository summary and then shows no prompt; pressing Enter brings it back.

**Cause:** The update runs after the prompt is already drawn, so its output pushes the prompt away while PSReadLine keeps waiting for input. The profile's `StartupTasks` stage (named `RepositoryUpdate` before 2.12.0) calls `Invoke-StartupTasks -Trigger TerminalOpen -RedrawPrompt`, which draws the prompt again when a task printed something; a profile from before that switch existed does not.

**Solution:** Update the profile (the stage must pass `-RedrawPrompt`), then open a new tab.

### Update-Repositories Asks For Administrator

**Problem:** `Update-Repositories` prompts to reopen an Administrator PowerShell.

**Cause:** One of the selected repositories is missing locally (or `-Archive` was given), and cloning takes ownership of the new folder, which needs Administrator. Updating repositories that already exist never asks.

**Solution:** Accept the prompt to clone, or pass `-NoClone` to update only what is already on disk and list the missing ones as skipped.

### Update-Repositories Left A Repository Alone Or Kept A Stash

**Problem:** A repository's summary line (or the normal-mode log) says it touched nothing, or that local changes are kept in a stash.

**Cause:** `Update-Repository` never risks local work. When an update could lose or misplace something, it refuses and says why. In every case below, nothing in the repository was changed, or your changes are in a named stash.

- **"operation in progress, nothing touched"** - a merge, rebase, cherry-pick, revert or bisect is in progress, or there are unresolved conflicts. Finish or abort it yourself (`git merge --continue`, `git rebase --abort`, `git bisect reset`, ...), then update again.
- **"not the top of a git repository, nothing touched"** - the configured `LocalPath` is a plain folder, or a folder inside another repository. Fix the path in `RepositoryGroups` / the machine-specific paths. The enclosing repository is deliberately never touched.
- **"detached HEAD, nothing to pull"** - a tag or a commit is checked out (often a bisect or a release check). Switch back to a branch when you are done; the update never moves a detached HEAD.
- **"could not fast-forward, nothing changed"** - either the branch has local commits that origin does not (rebase or merge them yourself), or the fast-forward would overwrite an ignored local file at a path upstream now tracks. In the second case, `git status --ignored` shows the file. Move it aside, update, and put your version back if you still need it.
- **"local changes could not be restored cleanly and are kept in stash [name]"** - an upstream change overlaps your local edit. The working tree holds conflict markers, and the stash still holds your original changes. Resolve the markers, or reset the files and `git stash apply` the named stash. Until then, the next update reports the repository as busy and leaves it alone.
- **"its stash was taken by another git command"** - another git command applied or dropped the update's stash while it ran. Check `git status` and `git stash list`; the changes are wherever that command put them.

### A Repository's Tracked Git Hook Does Not Run

**Problem:** A repository tracks its hooks in a folder (for example `.githooks/pre-commit`), but a commit in its clone runs none of them.

**Cause:** Git does not share hooks through a clone: they run only when `core.hooksPath` names the folder in that clone's own configuration. `Update-Repositories` and `Initialize-Repository` write it, but only for a repository whose `RepositoryGroups` entry carries `Hooks = "<folder>"`, and only when the folder exists in the working tree.

**Solution:** Run `Get-RepositoryHooks`; it lists every marked repository with the value found in its clone.

- **The repository is not listed** - its entry has no `Hooks` key. Add `Hooks = ".githooks"` to it in `Configuration.local.psd1`, reload, and run `Update-Repositories <name>`. A repository is never marked automatically, whatever folders it holds.
- **`NotSet` or `Different`** - run `Update-Repositories <name>`; it writes the configured folder.
- **`MissingFolder`**, or the update line ends with **"hooks folder [...] missing"** - the configured folder is not in the working tree: a typo in the key, or a checked-out branch that does not have it. Nothing is written until it exists, and it is never created.
- **"hooks folder [...] is not a folder inside the repository"** - the key is an absolute path, starts with `~` or has a `..` segment. Write the folder relative to the repository root.
- **"hooks path [...] was set by hand, left alone"** - the `Hooks` key was removed, but the clone's value is no longer the one the update wrote, so it was not taken back. Unset it yourself if you want it gone: `git -C <path> config --local --unset core.hooksPath`.
- **`Active`, and the hook still does not run** - the hook file itself is at fault. Git for Windows runs hooks through its own shell, so the file needs a first line such as `#!/bin/sh` and a name git knows (`pre-commit`, not `pre-commit.sh`); a tool the hook calls must be on the `PATH` that shell sees. `git commit --no-verify` and a `core.hooksPath` in the global configuration both bypass it.

## Startup Tasks

Startup tasks are the commands a machine runs on its own at sign-in, unlock, wake or when a terminal opens (`Startup.Tasks`, see [Invoke-StartupTasks](../configuration/guides/workflow/Invoke-StartupTasks.md)). Three read-only commands answer most questions before anything below is needed:

```powershell
# Is the task valid, and does it apply to this machine?
Get-StartupTaskDefinitions | Format-Table Name, Trigger, InScope, Valid
(Get-StartupTaskDefinitions | Where-Object { -not $_.Valid }).Errors

# What would the trigger do right now? (WouldRun, NotDue, OutOfScope, Disabled)
Invoke-StartupTasks -Trigger SignIn -WhatIf | Format-Table Name, Status, Reason

# Does Windows know to call the runner? (Registered, Missing, Stale)
Set-StartupTasks -List | Format-Table TaskName, Trigger, RunLevel, State
```

The runner of a sign-in, unlock or wake has no window; what it did is in its own session log:

```powershell
Get-ChildItem (Get-LogPath -Directory) -Filter "Session_*.log" | Sort-Object LastWriteTime -Descending | Select-Object -First 5 | Select-String "Startup task"
```

### A Startup Task Never Runs At Sign-In

**Problem:** A task with the `SignIn` trigger (or `Unlock`, or `Wake`) is configured and `Invoke-StartupTasks -Trigger SignIn -WhatIf` reports it as `WouldRun`, but nothing happens when you sign in. A task with the `TerminalOpen` trigger works.

**Cause:** The scheduled task that makes Windows call the runner was never registered. Writing a task into `Startup.Tasks` registers nothing: only `Set-StartupTasks` does (by hand, or as the Bootstrap step `StartupTasks`), and it is needed whenever the first task of one of those three triggers is added on a machine. `TerminalOpen` needs no registration, which is why it works without.

**Solution:** Check, then register. Registering needs Administrator privileges.

```powershell
Set-StartupTasks -List    # StartupTasks-SignIn with State = Missing
Set-StartupTasks
```

If the scheduled task is `Registered` and the task still does not run, the `-WhatIf` line says why (`OutOfScope`: `Machine` or `Hostname` does not cover this machine; `NotDue`: its `Frequency` says it already ran; `Disabled`), and a task that is not valid is named with its errors in the failure report tab and the runner's session log.

### Startup Tasks Stopped Running After A PowerShell Update Or Install

**Problem:** Sign-in, unlock or wake tasks ran before and now nothing happens, right after PowerShell was updated, installed from winget, or the MSI was uninstalled. Or `Set-StartupTasks -List` shows a task as `Outdated`.

**Cause:** Each scheduled task stores the full path of the `pwsh.exe` it starts. From PowerShell 7.7.0 winget installs PowerShell as an MSIX package, next to an existing MSI install rather than in its place, and an MSIX package lives in a versioned `C:\Program Files\WindowsApps\Microsoft.PowerShell_<version>_x64__8wekyb3d8bbwe` folder that the next update removes. Tasks registered before WinuX resolved a stable path from such a shell, or tasks still pointing at an MSI that has since been uninstalled, start a `pwsh.exe` that no longer exists. While both installs are present, `pwsh` on PATH and the Windows Terminal profile still start the MSI, because the MSI folder is on the machine PATH and the MSIX alias folder only on the user PATH.

**Solution:** Open a shell of the PowerShell the tasks should use (check `$PSHOME`) and register again; `Set-StartupTasks` now stores the MSI's fixed path or the MSIX package's version-free alias ([Get-PwshPath](../modules/helper.md#get-pwshpath)). To settle on one install, uninstall the other one first.

```powershell
$PSHOME                   # C:\Program Files\PowerShell\7 (MSI) or ...\WindowsApps\Microsoft.PowerShell_... (MSIX)
Set-StartupTasks -List    # Outdated = built for another pwsh.exe
Set-StartupTasks
```

### A Silent Task Is Reported As Delegated, Or Its Elevated Task Is Missing

**Problem:** After a sign-in the log says `Startup task [MyTask] delegated (SignIn) - Runs from its own elevated scheduled task`, or the failure report lists `[MyTask] Failed - Its elevated scheduled task is missing - run Set-StartupTasks`. Or you changed the task's command and the old one still runs.

**Cause:** A task with `Elevation = "Silent"` is not run by the runner. It has a scheduled task of its own per trigger (`StartupTask-Silent-<Name>-<Trigger>`) that runs with the highest privileges, and its command, its options and the conditions it requires are copied into that scheduled task when `Set-StartupTasks` runs. `Delegated` is therefore the normal, healthy status. `missing` means the task was added, renamed or given a new trigger since the last registration. And an edit never reaches the frozen copy on its own - by design, so that editing the configuration cannot change what runs as Administrator without an elevated step.

**Solution:** Run `Set-StartupTasks` again after every change to a `Silent` task or to a condition it requires. `Set-StartupTasks -List` shows the task with `RunLevel = Highest`; `Registered` there means the scheduled task exists, not that its copy is current.

### "Startup task [...] needs Administrator privileges"

**Problem:** A task fails with `Startup task [MyTask] needs Administrator privileges - set Elevation = "Relaunch", "Prompt" or "Silent" on the task`. When it was a task of a newly opened terminal, the tasks written after it did not run in that terminal either.

**Cause:** The task's command called something that needs Administrator privileges. At a prompt `Test-AdminPrivileges` would ask whether to rerun elevated; inside a startup task nobody is there to answer, so without an `Elevation` on the task it stops at once instead. Stopping means what it always means for `Test-AdminPrivileges`: the pipeline it was called from ends. A task in its own tab or hidden shell takes only that shell with it. A task with the `TerminalOpen` trigger runs inline, in the terminal's own startup action, so the rest of that terminal's startup tasks end with it - they wrote no stamp and are due again in the next terminal.

**Solution:** Say on the task how it gets its privileges:

```powershell
@{ Name = "MyTask"; Command = "Install-MyTool"; Trigger = "SignIn"; Elevation = "Prompt" }
```

`"Relaunch"` lets the command rerun itself in an Administrator tab and is the only value a `TerminalOpen` task accepts; `"Prompt"` starts the task elevated with one Windows consent dialog; `"Silent"` shows no dialog and is a standing way to run that command as Administrator, so use it deliberately. For a `TerminalOpen` task, the better fix is usually a command that does not need Administrator at all (`Update-Repositories -NoClone` never asks), or moving the task to `SignIn`. Until it is fixed, write such a task last, so it cannot take the others with it.

### A Startup Task Runs Again At Every Trigger

**Problem:** A task with `Frequency = "OncePerDay"` (or `"OncePerBoot"`, or `"Interval"`) runs at every sign-in, every unlock or in every new terminal.

**Cause:** The frequency is measured from the task's stamp file (`Logs\.startup-task-<Name>.stamp`), and the stamp is written only after a run that succeeded. A task that failed (its command threw), was skipped because a condition was not met in time, or was stopped before it finished wrote none, so it is due again at the next trigger - that is the retry, and it is on purpose. A task with no `Frequency` at all is `"EveryTime"`.

**Solution:** Find out why the run does not succeed, then fix that. The session log has one line per task and run; running the task in your own shell shows the error directly.

```powershell
Get-ChildItem (Get-LogPath -Directory) -Filter "Session_*.log" | Sort-Object LastWriteTime -Descending | Select-Object -First 5 | Select-String "Startup task \[MyTask\]"
Get-ChildItem (Get-LogPath -Directory) -Filter ".startup-task-*.stamp" | Format-Table Name, LastWriteTime
Invoke-StartupTask MyTask -Force
```

A condition that never comes up in time needs a longer `Timeout` under `Startup.Conditions`, or a test that actually turns true: `Test-StartupCondition -Name MyVpn -NoWait` says what it returns right now.

### The Wake Trigger Never Fires

**Problem:** A task with the `Wake` trigger never runs after the machine wakes up, although `Set-StartupTasks -List` shows `StartupTasks-Wake` as `Registered`.

**Cause:** The scheduled task listens for one event: event 1 of `Microsoft-Windows-Power-Troubleshooter` in the System log, which Windows writes when it resumes from classic sleep (S3) or hibernation. A modern-standby machine (S0 low power idle - most current laptops) does not go through that resume and usually writes no such event when its screen comes back on.

**Solution:** Use the `Unlock` trigger instead, or both (`Trigger = @("Unlock", "Wake")`), with a `Frequency` if the command should not run at every unlock. To see which kind of machine this is:

```powershell
powercfg /a    # "Standby (S0 Low Power Idle)" is modern standby
Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Power-Troubleshooter'; Id = 1 } -MaxEvents 3 -ErrorAction SilentlyContinue
```

No events after a sleep you just woke the machine from means the trigger has nothing to fire on.

### Set-StartupTasks Registered The Tasks For Another Account

**Problem:** `Set-StartupTasks` reported `Registered [StartupTasks-SignIn]`, but nothing runs when you sign in - or the tasks run when a different user signs in.

**Cause:** The scheduled tasks are registered for the account the elevated shell runs as: the sign-in and unlock triggers are that user's, and the tasks run as that user. On an account that is itself an administrator, elevation is a consent dialog and the elevated shell is still you. On a standard account, elevation asks for another administrator's credentials, the elevated shell runs as that administrator, and the tasks are registered for them.

**Solution:** Register from an account that is an administrator itself. To see who the tasks belong to, and to clear tasks registered for the wrong account (run the removal from the same elevation that created them):

```powershell
Get-ScheduledTask -TaskPath '\WinuX\' -ErrorAction SilentlyContinue | Select-Object TaskName, @{ Name = 'User'; Expression = { $_.Principal.UserId } }
Set-StartupTasks -Remove
```

### Nothing Runs Before Sign-In

**Problem:** A task should run when the machine starts, before anyone signs in, but `Trigger = "Boot"` is reported as not supported and the task never runs.

**Cause:** By design. A startup task runs as you, on your desktop, with your saved credentials - a terminal tab, a workspace, a `git fetch` over your credential manager, a VPN client. None of that exists before sign-in, so there is no `Boot` trigger and no startup task runs until a user has signed in.

**Solution:** Use `Trigger = "SignIn"`. It fires once the desktop session exists, and `Requires = @("Network")` makes the task wait for the connection. Whether a machine signs in on its own after a restart is a Windows setting outside WinuX.

## Shell Startup Issues

### Directory Listings Print Without Icons

**Problem:** `ls` (or the alias `l`) prints the plain `Mode / LastWriteTime / Length / Name` table with no glyph in front of any entry, in every new shell, although `Terminal-Icons` is installed and the profile imports it.

**Why it happens:** Terminal-Icons keeps its themes and preferences as Clixml files under `%APPDATA%\powershell\Community\Terminal-Icons\` and rewrites all of them on every import. Two shells importing it in the same instant (a workspace opening several tabs at once) race on those writes and can leave one file torn - two writes spliced mid-line. From then on every `Import-Module Terminal-Icons` fails on that file:

```
Import-Clixml: Name attribute for dictionary key is incorrectly specified. Line N, position 2.
Import-Module: The module to process 'Terminal-Icons.psm1' [...] was not processed because no valid module was found
```

The profile imports the module after the first prompt, from the deferred startup queue, and before 1.0.0 that queue swallowed the failure, so nothing pointed at the cause.

A splice can also come out as well-formed XML: each shell orders the theme's tables differently, so the two halves fit together, but the file repeats objects and a table the module indexes reads back empty. Before 2.15.1 the repair only moved aside files that failed to parse, so this kind stayed in place and every shell reported:

```
Terminal-Icons failed to import [3] times, and its theme cache parses => Cannot index into a null array.
```

From 2.15.1 such a file is caught too (an object `RefId` that appears twice, or a theme without its `Types.Directories` / `Types.Files` table) and moved aside like any other torn file.

**Solution:** Fixed in 1.0.0. The queue imports through `Import-TerminalIcons`, which on a failed import runs `Repair-TerminalIconsThemeCache`: a cache file that is unreadable is checked once more after a short pause (another shell may still be writing it), and one that still fails is moved to `<name>.corrupt-<timestamp>-<pid>` beside the original with a warning naming it. The import then runs again, up to three attempts in all, and the module regenerates the file from its built-in themes. Shells that start together and meet the same torn file all end up with icons: one moves it aside and reports it, the others retry quietly. Nothing is deleted. By hand, in a shell without icons:

```powershell
Import-Module Terminal-Icons        # shows the error
Repair-TerminalIconsThemeCache      # moves the torn file aside
Import-TerminalIcons                # loads the module
```

Since the profile imports Terminal-Icons on the first listing (`Register-TerminalIconsLazyImport`), the first `ls`, `dir` or `gci` of a shell takes the import time (165-400 ms) and already shows the icons; `Get-ChildItem` typed in full before any of them shows none yet. If `Get-Module -ListAvailable Terminal-Icons` finds nothing, the module is not installed: `Install-PowerShellModules` installs it.

### A Red Deferred Startup Failure Line Under The First Prompt

**Problem:** A new shell prints `=> Deferred startup [LogMaintenance] failed => ...` (or `[StartupTasks]`) in red right after the first prompt, and the prompt is drawn again under it.

**Why it happens:** The two startup stages that run after the first prompt - the log maintenance and the startup tasks of a newly opened terminal (the automatic repository update among them) - are queued and run by one `PowerShell.OnIdle` event. An entry that throws is reported this way instead of being swallowed, so a stage that stopped working is noticed at once rather than weeks later.

**Solution:** The line carries the exception; the session log (`Logs\Session_<date>_<time>_<pid>.log`) has it under `[ERROR]`, and `Logs\Errors.log` adds the stack trace. Run the stage by hand to reproduce it: `Invoke-LogMaintenance` or `Invoke-StartupTasks -Trigger TerminalOpen` (one task, whatever its frequency says: `Invoke-StartupTask <Name> -Force`). To start one shell without the stage: `$env:WINUX_STARTUP_SKIP = "StartupTasks"; pwsh` (see [Slow Profile Load](#slow-profile-load) for the stage names).

### A Terminal Tab Ignores Typing And Ctrl+C

**Problem:** One tab of a workspace (`Open-Workspace`, `w`) shows its greeting and prompt but accepts no input at all: keys and Ctrl+C do nothing, while the tabs opened beside it work. Only closing the tab helps.

**Why it happens:** Before the fix, the action of the profile's `PowerShell.OnIdle` subscription ended with `Unregister-Event` on its own subscription. PSReadLine raises another `OnIdle` every ~300 ms of idle time, and when one was queued while the deferred startup still ran (likely when a workspace starts several shells at once and the Terminal-Icons import is slow), `Unregister-Event` waited for the executing action to finish. That action was the caller itself, so the wait never ended: the shell's main thread kept polling, PSReadLine never read another key, and Ctrl+C reached PSReadLine as an ordinary key that nothing read.

**Solution:** Fixed: the subscription is registered with `-MaxTriggerCount 1`, so PowerShell removes it after the action returns, and the action never unregisters itself. A tab that hung before the fix stays hung; close it and open a new one. An event action must never call `Unregister-Event` on its own subscription.

## Publish Issues

### "UI output folder [...] holds no file from this build (stale output)"

**Problem:** `Publish-Project` or `NpmRunBuild` builds the UI without an error, then fails the profile with this message and writes no UI zip.

**Why it happens:** After the build, the `UiOutput` folder (default `dist`) must hold at least one file written during this run. The build wrote somewhere else - its `outDir` or `outputPath` differs from `UiOutput` - so what is in `UiOutput` is an old build that would ship the wrong UI. The same check fails when the build command does not build at all (for example a `build` script that only type-checks).

**Solution:** Set `UiOutput` in the project's `PublishProject.Projects` entry to the folder the build really writes (relative to the UI folder, or absolute), for example `@{ MyProject = @{ UiOutput = "build" } }`, or fix the `UiBuild` command. See [Publish Project](../configuration/configuration-reference.md#publish-project).

### "API check failed: marker [...] is missing" Or "UI check failed: [...]"

**Problem:** A profile fails after a successful `dotnet publish` or npm build, and nothing is written for it.

**Why it happens:** The `VerifyMarkers` step refuses an output that lacks its marker (`web.config` for the API, `index.html` for the UI). A missing `web.config` means the project does not generate one (for example `IsTransformWebConfigDisabled`, or a project that is not an ASP.NET Core web app).

**Solution:** If the project legitimately ships without the marker, set `ApiMarker = ""` (or `UiMarker = ""`) in its entry, or name the file it does ship. Use `-Skip VerifyMarkers` only for a one-off run you check by hand.

### "The UI build needs missing file(s) [...] - the UI is not built for this profile"

**Problem:** A `Ui` run (`NpmRunBuild`) fails a profile with this message before anything builds, or an `All` run warns with it, reports the profile as `Partial` (`Ui = Skipped`) and the package folder holds only the API zip.

**Why it happens:** The project's `UiRequire` lists files the UI build needs, relative to the UI folder - typically an untracked env file such as `env\.env.{Profile}.local` whose values the build bakes in. Every selected profile is checked before the dependency install and before any build, and the UI of a profile that lacks a file is never built, so a UI is not packaged without those values. `{Environment}` in a template is the `EnvironmentName` of the profile's `.pubxml` in an `All` run and the profile name in a `Ui` run, so the two can look for different files.

**Solution:** Create the files the message names in the folder it names (they are usually not in the repository, so copy them from where the team keeps them), then run again; after an `All` run that packaged the API only, `Publish-Project <Name> -Profile <Profile> -Part Ui` adds the UI. List what is missing without building: `Test-PublishUiRequire -UiPath <UiFolder> -Patterns <UiRequire> -Values @{ Profile = "<Profile>" }`. Use `-Skip UiRequire` only for a one-off run you check by hand. See [Publish Project](../configuration/configuration-reference.md#publish-project).

### "ApiName uses {Version}, but [...] names no ..." Or "UiName uses {Version}, but [...] names no version"

**Problem:** A profile fails before anything builds with one of these messages, or with "OutputRoot or PackageFolder uses {Version}, but no version is known".

**Why it happens:** A name template (`ApiName`, `UiName`, `ZipRoot`, `PackageFolder` or `OutputRoot`) uses `{Version}`, and the version of the part being named could not be read. For the API it is the `<Version>` of the project file itself: a version set in `Directory.Build.props`, or only as `VersionPrefix`, is not followed. For the UI it is the `version` of the UI's `package.json`. An empty path in the message means no project file was found to read. Each part is named with its own version only, so the other part's version is never borrowed.

**Solution:** Add `<Version>` to a `PropertyGroup` of the API's `.csproj` (or `"version"` to the UI's `package.json`), or take `{Version}` out of the name. Check what is read with `Get-PublishPartVersion -Path <csproj or package.json>`. Note that after a version bump an `Api` or `Ui` re-run leaves the older-named file of that part beside the new one - only an `All` run empties the package folder.

### The Kept `appsettings.<Environment>.json` Is The Wrong One, Or Every Settings File Was Pruned

**Problem:** The API zip lacks the settings file the server needs, while a profile with another name worked.

**Why it happens:** `ApiKeep` keeps `appsettings.{Environment}.json`, where `{Environment}` is the `EnvironmentName` the profile's `.pubxml` sets, or the profile name when it sets none. A profile called `My Client Test` without an `EnvironmentName` keeps `appsettings.My Client Test.json`, which does not exist, so its environment's file is pruned.

**Solution:** Set `<EnvironmentName>` in the `.pubxml` to the environment the profile publishes for (it also sets the environment the published app runs under), or adjust `ApiKeep` for the project. Check what a profile resolves to with `Get-PubxmlEnvironmentName -ProjectFile <csproj> -Profile <Profile>`.

### The UI Build Fails Or Runs Something Else For A Profile Name With `&`, `^`, `%`, `|`, `<` Or `>`

**Problem:** A UI profile whose name holds one of these characters fails to build with a cmd error, or the build command is cut short.

**Why it happens:** The `UiBuild` command runs through `cmd.exe` (npm is `npm.cmd` on Windows). `{Profile}` is quoted only when the name holds whitespace, so the characters cmd treats specially reach it unescaped. Names with spaces work.

**Solution:** Name env files and build scripts with letters, digits, `-`, `_` and `.` only. When a profile name cannot change, give it its own command in a per-profile `UiBuild` table, for example `UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my&client" = "npm run build -- --mode my^&client" }`.

### "The UI has no env file for profile [...] - packaging the API only!"

**Problem:** An `All` run reports the profile as `Partial` and the package folder holds only the API zip.

**Why it happens:** In an `All` run every `.pubxml` profile builds the UI under the same name, and this UI has env files (`env\.env.*` or `.env.*`) but none for the profile.

**Solution:** Add `env\.env.<Profile>` to the UI, or give the project a `UiBuild` of its own (a per-profile table can map the profile to another mode or script). Note that an `All` run empties the package folder, so a UI zip built earlier for that profile is gone too.

### "PublishProject: PackageFolder [...] must be a folder name inside OutputRoot"

**Problem:** Every profile fails at once with this error, or with "ApiName and UiName are both empty" or "both resolve to [...]".

**Why it happens:** An `All` run empties the package folder before writing, so `PackageFolder` must name a folder below `OutputRoot` (not empty, not rooted, no `..`); and the two parts of an `All` run must not write to the same place.

**Solution:** Put the absolute part of the path in `OutputRoot` and only the folder name in `PackageFolder`, and give at least one part a name of its own (`ApiName` / `UiName`).

## External Tool Issues

### A Tool Was Installed But The Command Still Cannot Find It

**Problem:** A command asked whether to install a missing tool, the install finished, and the command stopped with `<tool> was installed but this session cannot find it yet`.

**Why it happens:** [`Confirm-ExternalTool`](../modules/application.md#confirm-externaltool) refreshes the session PATH from the registry after an install ([`Update-SessionPath`](../modules/helper.md#update-sessionpath)). An installer that does not write its folder to the Machine or User PATH, or writes it only when it exits later, leaves nothing to pick up.

**Solution:** Open a new terminal and run the command again. If the tool is still not found there, it is not on PATH at all: check with the first line below, and what the catalog would install with the second.

```powershell
Test-ExternalTool -Name yt-dlp
Resolve-ExternalToolPackage -Name yt-dlp
```

### A Missing Tool Is Reported But Never Offered

**Problem:** A command stops with `<tool> is not installed => ...` and does not ask whether to install it.

**Why it happens:** The question is only asked when `ExternalTools.Mode` is `"Ask"`, a person can answer (input is not redirected, the run is not unattended), and the tool has a package id for a package manager that is both in `PackageManagers` and installed. When one of several missing tools cannot be installed, none is offered.

**Solution:** `Resolve-ExternalToolPackage -Name <tool>` shows `CanInstall` and the hint; `(Get-ExternalToolSettings).Mode` shows the mode. Add an id for one of your package managers under [`ExternalTools.Tools`](../configuration/configuration-reference.md#external-tools), or run the install command the message names.

## Video Transcript Issues

### transcript Fails With "HTTP Error 429" Or The Site Refuses The Captions

**Problem:** [`Get-VideoTranscript`](../modules/helper.md#get-videotranscript) (alias `transcript`) stops with `Could not fetch the [en] captions` or `Could not read the video`, followed by `yt-dlp`'s own error, often `HTTP Error 429: Too Many Requests`.

**Why it happens:** The site changed what it expects from a client or is throttling this address, and the installed `yt-dlp` is behind. WinuX only formats what `yt-dlp` fetches, so the fix is in the tool.

**Solution:** Update `yt-dlp` and try again a little later. For this site `yt-dlp` may also need a JavaScript runtime on PATH, which `deno` provides. `yt-dlp --list-subs` shows whether `yt-dlp` can reach the captions at all, outside WinuX.

```powershell
winget upgrade yt-dlp.yt-dlp
winget install DenoLand.Deno
yt-dlp --list-subs "https://www.youtube.com/watch?v=VIDEO_ID"
```

## Performance Issues

### Slow Profile Load

**Problem:** New terminal takes long to start.

**Diagnosis:** measure it stage by stage instead of guessing. From a Windows Terminal tab, in the directory a new tab opens in:

```powershell
Measure-ShellStartup
```

It starts child shells - a bare `pwsh -NoProfile` first (the floor), then `Core` alone, then every profile stage added one at a time - five times each, and prints min / median / max per configuration with the delta to the previous row (what the added stage costs) and the stage's own in-shell time. `Measure-ShellStartup -Mode Isolated` answers the other question: what skipping each stage alone would save. Expect the screen to be redrawn once per child; the table comes at the end.

A single start's breakdown is always at hand:

```powershell
$WinuXStartupTimings | Sort-Object Milliseconds -Descending | Format-Table
```

To start one shell without a stage (for example to see whether the greeting is what you are waiting on):

```powershell
$env:WINUX_STARTUP_SKIP = "Greeting"; pwsh
```

Stage names: `Schema`, `Greeting`, `FastfetchImageLogo`, `OnefetchStyle`, `PSReadLine`, `Terminal-Icons`, `PSReadLineOptions`, `OhMyPosh`, `Aliases`, `PowerPlan`, `LogMaintenance`, `StartupTasks` (or `All`; `Core` always runs). `StartupTasks` was named `RepositoryUpdate` before 2.12.0; the old name is no longer a stage, so a skip list that still says `RepositoryUpdate` skips nothing.

**What the numbers usually mean:**

1. `Core` far above ~400 ms - the two `Import-Module` calls (Logging, Bootstrap) and `Load-PathConfiguration`; a very large `Configuration.local.psd1` shows up here.
2. `Greeting` far above the fastfetch binary's own time (about 30 ms) - inside a repository it includes onefetch (about 230 ms, inherent to the binary); in Windows Terminal it includes the cell-size query and the sixel logo. `Set-LogLevel Verbose { Show-TerminalGreeting -NoResize }` says which step.
3. Any stage that suddenly costs 300-500 ms more than its `InShell` column - a function called before the prompt autoloaded a whole module. The profile dot-sources the functions it needs precisely to avoid this; a new call added to the startup path should do the same.
4. `OhMyPosh` around 150-200 ms - oh-my-posh's own process spawn plus its cached init script; this is the tool's design. Its init line is not cached by WinuX: oh-my-posh keeps each shell's theme under the session id that `init` hands out, so a reused line would draw its default theme.

To time what runs after the first prompt too, `Measure-ShellStartup -IncludeDeferred` runs the deferred queue inline in each child shell (`WINUX_STARTUP_DRAIN=1`; startup tasks as a `-WhatIf` rehearsal) and ends the table with one row per entry of that queue (`Deferred-<Name>`) and one for the first two prompts (`FirstPrompt`), each with its in-shell median from the start where everything ran and no wall time; `-ProfilePath` measures another checkout's profile, for example a worktree.

The profile and the module loaders read their function files from caches under `%LOCALAPPDATA%\WinuX\Cache\<checkout>`, rebuilt whenever their sources change. To rule them out, start one shell without them: `$env:WINUX_NO_MODULE_CACHE = "1"; pwsh`. Deleting the folder is always safe.

**If a stage is not needed at all on a machine**, turn it off in configuration (`TerminalGreeting.*` for the greeting steps, `Logging.Maintenance.Enabled` for the sweep) rather than in the profile.

### A Full Test Run Is Suddenly Slower

**Problem:** `Run-Tests` took much longer than usual, with the same tests.

**Diagnosis:** the run log the verdict points at (`Modules/Tests/Results/TestRun_<run>.log`) says why in its first lines:

1. `Machine` - a high foreign load, or a busy process in `top other CPU` (a browser, an IDE indexing, Docker/WSL, a Defender scan as `MsMpEng`), means the machine was busy, not the suite. `clock min` well below 100% means the CPU ran under its rated speed (power plan, thermal or battery limits).
2. `Start-up` - worker start-up far above its usual few seconds is contention: every worker pays it before its first test. A run that started while another one was still going pays it twice.
3. `Workers` - the phase that chose the count. `Explore`, `Confirm` and `Recheck` runs deliberately try a neighbouring count and can be a little slower; that is the learner measuring, and a run on a busy machine is not recorded (`Worker history : not recorded: machine busy`).
4. `Slowest 20 files` - one file far above its usual time points at that file, not the machine.

Compare with an earlier run under similar `Machine` conditions before concluding the suite itself got slower. To make the learner start over (for example after a hardware change it did not notice), delete `Results/workers.json`; to pin the count meanwhile, pass `-Workers <N>`.

### A Change Was Not Caught By Run-Tests -Changed

**Problem:** `Run-Tests -Changed` was green, but the full suite (or CI) then failed in a file the selection did not run. The run log and the verdict report it as a **selector miss**.

**Why it happened:** `-Changed` selects from what it can see: the changed files' names, the references in the code's tokens (calls, and names written as strings), fixtures by name, and - when one has been built - the runtime impact map. A test that depends on the change some other way (a name built at runtime from pieces, a file read by path, configuration a test fixture reads) is invisible to the static rules.

**Solution:**

1. Rebuild the runtime map, which records what each test file actually ran: `Run-Tests -BuildImpactMap` (about twice a normal run). A map older than 50 commits or built for another Pester version is ignored, and the selection output says so.
2. If the miss is structural, fix the rule in `Modules/Tests/Get-TestImpact.ps1` and add the case to `Get-TestImpact.Tests.ps1`.
3. Meanwhile, the full suite stays the gate: a `-Changed` run ends with a reminder whenever the current tree has no green full run yet.
### High Memory Usage

**Problem:** PowerShell using too much RAM.

**Solution:**

```powershell
# Start fresh session
exit
# Open new terminal
```

## Contributing And Release Issues

### The Contract Gate Fails

**Problem:** `Run-Tests -TestName "Infrastructure"` (or the `Pester Tests` check on a pull request) fails in `Infrastructure-Contract.Tests.ps1` with a line such as "Exported function [Name] was removed", "Parameter [-Name] of [Function] is mandatory now", "Configuration key [Top.Child] is no longer in the shipped Configuration.psd1", "[x.y.z] is a MAJOR release but removes and breaks nothing" or "has a baseline taken at the newest release".

**Why it happens:** Since 1.0.0 the contract a fork depends on - the exported functions with their parameters and the shipped `Configuration.psd1`'s keys - only breaks in a MAJOR, and only after a deprecation that shipped in an earlier release. The gate compares the working tree with `Windows/PowerShell/Modules/Tests/ContractBaseline.json`, the contract recorded at the last release, and checks every release's version bump against its changelog sections. See "What the policy costs" and "How it is enforced" in `VERSIONING.md`.

**Solution:** Match the message:

- **A function, parameter or key was removed or renamed** - keep the old shape working instead: a wrapper function that warns once per session, an `[Alias('OldName')]` on a renamed parameter, or the key still read with the new one taking precedence. Add a `### Deprecated` entry with the migration and a record in the baseline's `Deprecated` map with the version it ships in. The removal comes in the next MAJOR, as a `### Removed` entry naming the item in backticks (`` `Name` ``, `` `Function -Parameter` `` or `` `Top.Child` ``).
- **A parameter is mandatory now** - give it a default and keep it optional. A mandatory addition is an immediate break and needs a `### Breaking` entry naming it.
- **A version bump disagrees with its sections** - a release with `### Removed` or `### Breaking` is a MAJOR; a MAJOR needs one of them; `### Added`, `### Changed` or `### Deprecated` makes it at least a MINOR, and a PATCH holds only `### Fixed` and `### Security`. Fix the version or move the entries.
- **The baseline is not at the newest release** - the change that cut the release forgot the snapshot: run `Run-Tests -UpdateContractBaseline` and commit `ContractBaseline.json` with the release.

## Debugging Commands

### Validate Everything

```powershell
# Run the Pester test suite
Run-Tests

# Check specific function tests
Run-Tests Validate-Layout
Run-Tests Test-BrowserGroupAlreadyOpen
```

### Check Current State

```powershell
$MachineType                        # Current machine
$MachineSpecificPaths              # All expanded paths
$Configuration                     # All config
Get-ActiveWindowInfo               # Current window details
```

### Verbose Output

```powershell
Bootstrap -Verbose
Update-Repositories -Verbose
Set-LogLevel Verbose { Set-WorkspaceWindowLayout -WorkspaceName "X" }
```

## Getting Help

1. Run the test suite: `Run-Tests`
2. Check this troubleshooting guide
3. Review function documentation
4. Check GitHub issues
5. Enable verbose/debug mode for details

## See Also

- [Tests Module](../modules/tests.md)
- [Getting Started: Prerequisites](../getting-started/prerequisites.md)
