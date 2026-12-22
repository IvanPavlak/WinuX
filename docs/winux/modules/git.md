# Git Module

The Git module provides **repository management**, **Git workflow automation**, and **common Git operations**.

## [ConvertFrom-UpstreamManifest](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/ConvertFrom-UpstreamManifest.ps1)

- **Description:** Parses an upstream manifest (`Windows/PowerShell/Upstream.conf`, `Unix/config/upstream.conf`) or a fork's `Git/upstreams.local.conf` into an object. Both are plain `KEY VALUE` lines with `#` comments: a manifest has `name`, `url`, `tag-prefix`, `changelog` and repeatable `own PATH` and `mirror PATH` lines (a PATH ending in `/` is a folder, any other one file); the fork's file has `root-owner NAME|fork` and repeatable `take UPSTREAM PATH` lines. Unknown keys are ignored. Pure: it reads only the text it is given. Used by `Merge-Upstreams`.
- **Parameters:** -Text
- **Usage:** `ConvertFrom-UpstreamManifest -Text (Get-Content -Raw Windows\PowerShell\Upstream.conf)`
## [Format-RepositoryUpdateResult](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Format-RepositoryUpdateResult.ps1)

- **Description:** Turns one repository update result (what `Update-Repository` returns, or what `Update-Repositories` records for a repository it cloned or skipped) into the one-line summary `Update-Repositories -Quiet` prints. Returns the message, the level to print it at (`Success` or `Warning`) and the totals bucket it counts towards (`Updated`, `UpToDate`, `Attention` or `Skipped`). Pure: it prints nothing. Whenever the default branch differs from the checked-out one, the line says what happened to it (`master up to date`, `master fast-forwarded`, `no local master`), so silence never has to be interpreted. A result needs attention when the fetch failed, the fast-forward was refused, the repository is busy (an operation in progress) or not its own repository, local changes could not be stashed or restored, their stash was taken by another git command, an error occurred, or the default branch diverged, could not be fetched or could not be named. A detached HEAD, a branch that is not on origin, and a repository not cloned or with no local path on this machine count as skipped. When the result carries `HooksOutcome`, `HooksPath` and `HooksFound` (`Update-Repositories` adds what [`Sync-RepositoryHooks`](#sync-repositoryhooks) returned), the line ends with what happened to the repository's tracked hooks (`hooks path set to [.githooks]`, `hooks path removed`, `hooks folder [.githooks] missing`, a folder that is not inside the repository, a value set by hand left alone, a write git refused); that note never changes the level or the bucket, and a hooks path that was already right adds nothing.
- **Parameters:** -Result
- **Usage:** `Format-RepositoryUpdateResult -Result (Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -Quiet)`

```powershell
# The line Update-Repositories -Quiet would print for one repository
Format-RepositoryUpdateResult -Result (Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -IncludeDefaultBranch -Quiet)
# [MyRepo] feature/login - updated, master fast-forwarded
```

**See also:** [Update-Repositories](#update-repositories), [Update-Repository](#update-repository)

## [Get-RepositoryHooks](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Get-RepositoryHooks.ps1)

- **Description:** Lists every repository whose `RepositoryGroups` entry is marked with `Hooks` and the `core.hooksPath` found in its clone, so a clone where the tracked hooks are not on is seen, not assumed. Read-only: it never writes git configuration or the state file. Each row has one state: `Active` (the value is the configured folder and the folder exists), `NotSet` (no value; the next `Update-Repositories` writes it), `Different` (another value, set by hand; the next `Update-Repositories` replaces it), `MissingFolder` (the configured folder is not in the working tree, so no hook runs), `NotCloned`, `NotConfigured` (no local path on this machine) or `NotARepository`. A clone that [`Get-RepositoryHooksState`](#get-repositoryhooksstate) still records although its entry is no longer marked is listed as `Stale`: the next `Update-Repositories` of that repository takes the value back. An `Active` row is printed green, every other row yellow with what to do. `-PassThru` returns the rows (`Name`, `Group`, `LocalPath`, `HooksPath`, `Found`, `State`).
- **Parameters:** -PassThru
- **Usage:** `Get-RepositoryHooks`, `Get-RepositoryHooks -PassThru`

```powershell
# One line per marked repository
Get-RepositoryHooks

# The marked repositories whose hooks do not run on this machine
Get-RepositoryHooks -PassThru | Where-Object State -ne Active
```

**See also:** [Sync-RepositoryHooks](#sync-repositoryhooks), [Update-Repositories](#update-repositories), [Get-RepositoryHooks configuration guide](../configuration/guides/git/Get-RepositoryHooks.md)

## [Get-RepositoryHooksState](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Get-RepositoryHooksState.ps1)

- **Description:** Reads the record of every `core.hooksPath` that [`Sync-RepositoryHooks`](#sync-repositoryhooks) wrote on this machine: `%LOCALAPPDATA%\WinuX\repository-hooks.state`, one `<repository path><TAB><hooks folder>` line per clone below a comment line. The record is what lets a removed `Hooks` mark take back exactly the value the mechanism wrote, and nothing a person set by hand. Returns `Path` (the state file, whether or not it exists) and `Entries` (a hashtable from repository path to folder, compared without case). A missing file, a comment, a blank line and a line without both parts read as nothing recorded. It never writes the file.
- **Usage:** `Get-RepositoryHooksState`, `(Get-RepositoryHooksState).Entries`

**See also:** [Sync-RepositoryHooks](#sync-repositoryhooks), [Get-RepositoryHooks](#get-repositoryhooks)

## [Git-Diff](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Git-Diff.ps1)

- **Description:** Shows the diff between the working tree and the last commit. Runs `git diff HEAD` to display all unstaged and staged changes relative to HEAD.
- **Usage:** `Git-Diff`
- **Alias:** gdf

## [Git-Obsidian](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Git-Obsidian.ps1)

- **Description:** Commits and pushes all pending changes in the Obsidian vault repository, providing a quick vault backup to GitHub without opening Obsidian.
- **Usage:** `Git-Obsidian`

Navigates to the Obsidian vault directory (`$MachineSpecificPaths.ObsidianDirectory`) and brings the remote up to date with the vault. If the working tree has changes, it stages everything with `git add .` and creates a commit with the message `"Vault Backup: dd.MM.yyyy | HH:mm"`. It then counts the commits the branch has that its upstream does not (`git rev-list --count @{upstream}..HEAD`) - the commit just made plus anything an earlier run left behind when its push failed - and pushes when that count is not zero. Only when the tree is clean **and** nothing is unpushed does it report `No changes to update!`. Afterwards the shell is where `Obsidian.GitEndLocation` says: `"Current"` (the default) returns to the folder the function was called from, `"Vault"` stays in the vault directory. An empty `ObsidianDirectory` is reported as not configured and no git command runs.

Success is reported only when `git push` actually exited 0. A failed commit or push is logged as an error together with the state the vault is left in (`Push failed - the vault is committed locally but the remote was not updated!`), and the next run pushes the pending commits (`Found [1] unpushed commit(s) from an earlier run. Pushing...`) instead of looking at the clean tree and reporting that nothing changed. If the branch has no upstream, the function still attempts the push so that git reports the cause rather than the function hiding it behind `No changes`.

```powershell
# Commit and push any pending vault changes, push commits an earlier failed
# run left behind, or report that nothing changed - then return to this folder
Git-Obsidian
```

**See also:** [Configuration: Add Repository](../configuration/guides/git/add-new-repository.md)

## [GitBranch](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitBranch.ps1)

- **Description:** Creates a new branch or lists all branches. When called with a branch name, creates that branch with `git branch <name>`. When called with no argument, lists all local and remote branches with verbose output via `git branch -v -a`.
- **Parameters:** -BranchName
- **Usage:** `GitBranch`, `GitBranch feature/my-feature`
- **Alias:** gb

| Parameter     | Description                                                               |
| ------------- | ------------------------------------------------------------------------- |
| `-BranchName` | Name of the branch to create. Omit to list all local and remote branches. |

```powershell
# List all local and remote branches (git branch -v -a)
GitBranch
gb

# Create a new branch
GitBranch feature/my-feature
gb feature/my-feature
```

**See also:** [GitSwitch](#gitswitch), [GitBranchDeleteAndPrune](#gitbranchdeleteandprune)

## [GitBranchDeleteAndPrune](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitBranchDeleteAndPrune.ps1)

- **Description:** Deletes local branches and prunes stale remote-tracking refs for origin. Runs `git branch -d` on each named branch, then `git remote prune origin` to clear any remote-tracking refs that no longer exist on the remote. `git branch -d` refuses a branch that is not fully merged into its upstream or HEAD, which includes a squash-merged branch: the refused branches are named and offered once for a force delete (`git branch -D`) through a red Yes/No `Resolve-Selection` where Enter means No. `-Force` deletes with `-D` straight away and asks nothing. Without `-BranchName` it lists the local branches (the checked-out one left out) through `Resolve-Selection`, which takes one or more by number or name, and Enter deletes nothing. Each branch is deleted on its own, so one that fails keeps the others, and origin is pruned once, only when at least one was deleted.
- **Parameters:** -BranchName, -Force
- **Usage:** `GitBranchDeleteAndPrune feature/done`, `GitBranchDeleteAndPrune -BranchName "feature/a", "feature/b"`, `gbd feature/done -Force`, `gbd`
- **Alias:** gbd

| Parameter     | Description                                                               |
| ------------- | ------------------------------------------------------------------------- |
| `-BranchName` | Name(s) of the local branch(es) to delete. Omit it to pick from a menu.   |
| `-Force`      | Deletes with `git branch -D`, unmerged branches included, without asking. |

```powershell
# Delete a merged local branch and prune stale origin refs
GitBranchDeleteAndPrune feature/done

# A branch git refuses (not fully merged, squash-merged) is offered once for git branch -D
gbd feature/a, feature/b

# Force-delete straight away, asking nothing
gbd feature/abandoned -Force

# Pick one or more local branches from a menu; Enter deletes none
gbd
```

**See also:** [GitWorktreeRemoveAndPrune](#gitworktreeremoveandprune)

## [GitMergeM](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitMergeM.ps1)

- **Description:** Merges the default branch into the current branch. Checks whether a `master` or `main` branch exists in the repository (in that order) and merges it into the currently checked-out branch. Reports an error if neither branch is found.
- **Usage:** `GitMergeM`
- **Alias:** gmm

```powershell
# Merge master (or main, if master is absent) into the current branch
GitMergeM
```

## [GitPull](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitPull.ps1)

- **Description:** Pulls the latest changes from the remote for the current branch by running `git pull`, forwarding any additional arguments straight to git.
- **Usage:** `GitPull`, `gp`
- **Alias:** gp

## [GitStatus](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitStatus.ps1)

- **Description:** Shows the working tree status using the arguments in the `GitStatusArguments` configuration key (default `@('--short')`, so a plain `gs` runs `git status --short`). An empty array runs a plain `git status`. Arguments given on the call are passed to `git status` as they are and replace the configured ones entirely (PowerShell itself consumes a bare `--`, so `gs -- path` runs `git status path`).
- **Usage:** `GitStatus [git status arguments]`, `gs`
- **Alias:** gs

```powershell
# Short status, or whatever GitStatusArguments is set to
GitStatus

# Same, using the alias
gs

# Full diff of staged changes and all untracked files (ignores the configured arguments)
gs -v -v -u
```

**See also:** [GitStatus configuration guide](../configuration/guides/git/GitStatus.md)

## [GitSwitch](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitSwitch.ps1)

- **Description:** Switches to the specified branch using `git switch`. Called with no argument, it switches to the default branch, preferring `master` and falling back to `main`. Reports an error if the named branch (or, in the no-argument case, neither default branch) does not exist.
- **Parameters:** -BranchName
- **Usage:** `GitSwitch`, `GitSwitch feature/my-feature`, `GitSwitch -BranchName feature/my-feature`
- **Alias:** gsw

| Parameter     | Description                                                                                         |
| ------------- | --------------------------------------------------------------------------------------------------- |
| `-BranchName` | Name of the branch to switch to. Omit to switch to the default branch (`master`, otherwise `main`). |

```powershell
# Switch to the default branch (master if it exists, otherwise main)
GitSwitch

# Switch to a named branch (errors if it does not exist)
GitSwitch feature/my-feature

# Same, using the alias
gsw feature/my-feature
```

## [GitWorktreeRemoveAndPrune](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/GitWorktreeRemoveAndPrune.ps1)

- **Description:** Removes linked worktrees and offers to delete their branches. Runs `git worktree prune` first, so a worktree whose folder was deleted by hand is dropped and never offered, then `git worktree remove <path>` on each named worktree, which refuses one with uncommitted changes or untracked files; `-Force` passes `--force` and discards them. A worktree is named by the branch checked out in it or by its path (a relative path resolves against the current folder). The main worktree, the one the shell is in and a locked one are never removed: each is reported in red and the others still go ahead (unlock a locked one with `git worktree unlock` first). Without `-Worktree` it lists the linked worktrees as `branch -> path` (`(detached abc1234) -> path` without a branch) through `Resolve-Selection`, which takes one or more by number or name; locked ones are listed apart in yellow and not offered, and Enter removes nothing. When a removed worktree had a branch, it asks once whether to delete those branches, Enter meaning No: `Yes` runs [`GitBranchDeleteAndPrune`](#gitbranchdeleteandprune), which offers to force the unmerged ones, and `Force` runs `GitBranchDeleteAndPrune -Force`. `-Force` of this function never answers that question.
- **Parameters:** -Worktree, -Force
- **Usage:** `GitWorktreeRemoveAndPrune feature/done`, `GitWorktreeRemoveAndPrune -Worktree "..\MyRepo-hotfix"`, `gwd feature/a, feature/b -Force`, `gwd`
- **Alias:** gwd

| Parameter   | Description                                                                                     |
| ----------- | ----------------------------------------------------------------------------------------------- |
| `-Worktree` | Branch name(s) or path(s) of the worktree(s) to remove. Omit it to pick from a menu.            |
| `-Force`    | Removes with `git worktree remove --force`, discarding uncommitted changes and untracked files. |

```powershell
# Remove the worktree that has feature/done checked out, then answer Yes/No/Force for its branch
gwd feature/done

# Remove a worktree by path, even with uncommitted changes in it
gwd ..\MyRepo-hotfix -Force

# Pick one or more worktrees from a menu; Enter removes none
gwd
```

**See also:** [GitBranchDeleteAndPrune](#gitbranchdeleteandprune)

## [Initialize-Repository](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Initialize-Repository.ps1)

- **Description:** Clones a repository to a local path, or, if it already exists there, updates it with [`Update-Repository`](#update-repository), which keeps local work safe. When a `Token` is provided, it is injected into the HTTPS clone URL for authenticated access to private repositories; after a successful clone the origin remote is reset to the credential-free URL, so the token never persists in `.git/config`; if git cannot reset it, an error names the command to run. A URL that a `RepositoryGroups` entry marks `Shallow = $true` is cloned `--depth 1`. A URL that an entry marks `Hooks = "<folder>"` has its tracked git hooks turned on after the clone, and after the update of an existing clone ([`Sync-RepositoryHooks`](#sync-repositoryhooks)); a URL no entry marks is never touched.
- **Parameters:** -RepositoryUrl, -LocalPath, -Token
- **Usage:** `Initialize-Repository -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo"`, `Initialize-Repository -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo" -Token $pat`

If the target path does not exist, the repository is cloned from `RepositoryUrl`. If it already exists, it is updated with `Update-Repository`: local changes are stashed and restored, the checked-out branch is fast-forwarded only, and nothing that could lose work is attempted. It used to run a plain `git pull`, which merges and silently overwrites ignored local files at paths upstream starts tracking. Parent directories are created automatically via `Initialize-Directory`. A URL that a `RepositoryGroups` entry marks `Shallow = $true` is cloned shallow (`--depth 1`), a clone that keeps its `.git` and can still commit and push, whichever way the two URLs spell the case, a user name, a trailing slash or `.git`, and every cloned repository has `takeown` applied to set the current user as owner.

| Parameter        | Description                                                                                                                                  |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `-RepositoryUrl` | HTTPS URL of the repository to clone or update.                                                                                              |
| `-LocalPath`     | Absolute local path where the repository should be cloned.                                                                                   |
| `-Token`         | Personal access token for authenticated HTTPS cloning of private repositories. Used only for the clone itself - origin is reset to the credential-free URL afterwards, so the token is never persisted or logged. |

```powershell
# Clone a public repository to the specified path
Initialize-Repository -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo"

# Clone a private repository using a personal access token
Initialize-Repository -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo" -Token $pat
```

**See also:** [Update-Repositories](#update-repositories), [Update-Repository](#update-repository), [Sync-RepositoryHooks](#sync-repositoryhooks)

## [Install-Git](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Install-Git.ps1)

- **Description:** Installs Git via WinGet (if not already available) and configures Git global settings. Reads the `GitConfig` section of `Configuration.psd1` to set `user.name`, `user.email`, and enable `core.longpaths`. Called automatically by Bootstrap.
- **Usage:** `Install-Git`

If `git` is not already on PATH, installs it using the WinGet package ID from `GitConfig.WingetPackageId` and refreshes the current session PATH. It then applies the global Git settings whether or not Git was just installed, so running it again simply re-applies configuration.

**Actions:**

- Installs Git via WinGet using `GitConfig.WingetPackageId` (skipped if `git` is already available).
- Sets `user.name` from `GitConfig.UserName`.
- Sets `user.email` from `GitConfig.UserEmail`.
- Enables `core.longpaths` system-wide, required for cloning the Obsidian repository which has very long filenames.

```powershell
# Install and configure Git, or re-apply git config if already installed
Install-Git
```

## [Merge-Upstreams](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Merge-Upstreams.ps1)

- **Description:** Merges one upstream into the current branch and stops before the commit, taking only what that upstream owns. Reads every tracked `upstream.conf` manifest and the fork's optional `Git/upstreams.local.conf`; the root owner is its `root-owner` line, else the only upstream, else `fork`. Finds the remote by the manifest URL first (any remote name), then by name, and when none fits prints `git remote add NAME URL` (or `set-url`) and stops - it never writes git configuration. Refuses modified tracked files or a merge in progress, fetches the branches and only the tags under the upstream's prefix, and runs `git merge --no-commit --no-ff`. Each changed path is classified by `Resolve-UpstreamPathClass` against the upstream's manifest as the upstream has it: own, take, mirror and root-owned hallway paths stay merged; a declined path is put back as HEAD has it, or removed when HEAD has none, and listed (`git show REMOTE/BRANCH:PATH` reads any). Conflicts left in taken paths are listed and the merge stays in progress. Otherwise prints the summary, the suggested commit message (`Merge NAME BRANCH: <newest released version>`) and the push command, on a branch of its own when on `master` or `main`. Up to date when the branch is already merged; a branch with no common history prints the one-time bridge merge. `-DryRun` merges nothing: `git merge-tree` (git 2.38 or newer) computes the same merge without touching the index or the working tree, so it lists exactly what the real run would take, put back and stop on as a conflict, and warns of every mirror file whose merged copy would differ from the upstream's. It never commits, pushes or rebases. The Mac twin is Foundation's `Merge-Upstreams`.
- **Parameters:** -Name, -Branch, -DryRun, -RepositoryRoot, -PassThru
- **Usage:** `Merge-Upstreams winux`, `Merge-Upstreams foundation -DryRun`

```powershell
# A fork of WinuX and Foundation: one run per upstream, each committed before the next
Merge-Upstreams winux
git commit -m "Merge winux master: 2.0.0"
Merge-Upstreams foundation
```

See the [Fork Model](../contributing/fork-model.md) for rooms, the hallway, `root-owner` and `take`.

## [Resolve-RepositoryDefaultBranch](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Resolve-RepositoryDefaultBranch.ps1)

- **Description:** Resolves the name of a repository's default branch for the default-branch step of `Update-Repositories`. Returns `RepositoryUpdate.DefaultBranch` when it is set, otherwise what the remote reports (`refs/remotes/origin/HEAD`, without its `origin/` prefix), otherwise `$null`, so the caller skips the step. Read-only: nothing is fetched and no ref is written.
- **Parameters:** `[-LocalPath]`
- **Usage:** `Resolve-RepositoryDefaultBranch`, `Resolve-RepositoryDefaultBranch -LocalPath "<DevRoot>\MyRepo"`

`git clone` writes `origin/HEAD`, so every repository `Update-Repositories` cloned answers on its own. A repository created another way may carry none; `Update-Repository` then runs `git remote set-head origin --auto` once to record it, and this function is called again. Set `RepositoryUpdate.DefaultBranch` only when every configured repository shares one default branch name.

| Parameter    | Type     | Default     | Description                              |
| ------------ | -------- | ----------- | ---------------------------------------- |
| `-LocalPath` | `string` | `$PWD.Path` | The repository's working-tree path.      |

```powershell
# The default branch of the repository the shell stands in
Resolve-RepositoryDefaultBranch

# The default branch of a configured repository
Resolve-RepositoryDefaultBranch -LocalPath "<DevRoot>\MyRepo"
```

**See also:** [Update-RepositoryDefaultBranch](#update-repositorydefaultbranch), [Update-Repositories](#update-repositories), [Resolve-RepositoryDefaultBranch configuration guide](../configuration/guides/git/Resolve-RepositoryDefaultBranch.md)

## [Resolve-RepositoryTargets](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Resolve-RepositoryTargets.ps1)

- **Description:** Expands repository names, group names, or every configured group into resolved repository targets. The single place that turns a selection into concrete repositories: each one is resolved through `Resolve-ProjectPath -ForRepository`, so the configured `UrlPath` / `LocalPath` dot-notation becomes a real URL and a real path for this machine. Group matching is case-insensitive and the returned `Group` carries the configured spelling; an unknown group name logs one error listing every configured group and returns `$null` without resolving anything. Order follows the configuration - groups in the order they were requested (configuration order for `-All`), repositories in the order their group lists them - and the result is deduplicated by `LocalPath`, so a repository listed in two groups is still only updated once, while two entries that only share a name both run, each with its own URL and path. A name in `-Repositories` selects every entry of that name; an unknown one logs an error and the others still resolve. A repository without a path on this machine comes back with an empty `LocalPath`, which `Update-Repositories` reports as skipped.
- **Parameters:** -Repositories, -Group, -All
- **Usage:** `Resolve-RepositoryTargets -Group Work`, `Resolve-RepositoryTargets -Group Work, OpenSource`, `Resolve-RepositoryTargets -All`, `Resolve-RepositoryTargets -Repositories MyRepo`

Returns one `PSCustomObject` per repository with `Name`, `Group`, `RepositoryUrl`, `LocalPath`, `ArchiveFolder` (`$null` when the entry names none) and `Hooks` (the entry's tracked hooks folder, `$null` when it is not marked). `$null` is reserved for "a requested group name is not configured"; a group that exists but is empty yields an empty array. `Update-Repositories` delegates every selection mode to this function, including the interactive menu, which is why menu entries carry real URLs.

| Parameter        | Description                                                                                              |
| ---------------- | -------------------------------------------------------------------------------------------------------- |
| `-Repositories`  | Repository names as defined in `RepositoryGroups`. Null or whitespace entries are skipped.               |
| `-Group`         | One or more group names from `RepositoryGroups`. Matched case-insensitively.                              |
| `-All`           | Expands every configured group, in configuration order.                                                  |

```powershell
# Every repository in one group, in the order the configuration lists them
Resolve-RepositoryTargets -Group Work

# Several groups at once - Work first, shared repositories listed once
Resolve-RepositoryTargets -Group Work, OpenSource

# Everything, for a report
Resolve-RepositoryTargets -All | Format-Table Name, Group, LocalPath
```

**See also:** [Configuration: Add Repository](../configuration/guides/git/add-new-repository.md)

## [Resolve-UpstreamPathClass](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Resolve-UpstreamPathClass.ps1)

- **Description:** The ownership rule of `Merge-Upstreams` as a pure function: decides what a merge from one upstream does with one path. First match wins: a path in another upstream's `own` rooms is declined; a path in this upstream's `own` rooms is `own`; a `take` line of the fork's settings adopts it (`take`); a `mirror` file of this upstream is `mirror`; anything else is the hallway, `hallway` (taken) when this upstream owns the root and `declined` otherwise. Folder entries end in `/`; matching is case-sensitive, as git paths are.
- **Parameters:** -Path, -Upstream, -Others, -Settings, -RootOwner
- **Usage:** `Resolve-UpstreamPathClass -Path 'README.md' -Upstream $winux -Others @($foundation) -RootOwner 'fork'`
## [Resolve-UpstreamRemote](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Resolve-UpstreamRemote.ps1)

- **Description:** Finds the git remote of an upstream by its manifest URL, whatever the remote is called (so a clone that still calls WinuX `upstream` keeps working), then by the upstream's name when the URLs match. URLs are compared normalized (case, a user name in an https URL, a trailing `/` or `.git`, the `git@host:owner/repo` form). When nothing fits, returns the one command that fixes it, `git remote add NAME URL` or `git remote set-url NAME URL`, for the owner to run. Pure: writes nothing.
- **Parameters:** -Name, -Url, -Remotes
- **Usage:** `Resolve-UpstreamRemote -Name 'winux' -Url 'https://github.com/IvanPavlak/WinuX.git' -Remotes @{ upstream = 'https://github.com/IvanPavlak/WinuX.git' }`
## [Restore-RepositoryStash](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Restore-RepositoryStash.ps1)

- **Description:** Gives back exactly one stash, identified by its commit, and drops it only once it is fully restored - the safe counterpart of `git stash pop` that `Update-Repository` uses. A blind pop takes whatever is on top of the stash list, which can be the user's own older stash (when the push created nothing) or someone else's (when another command stashed in between). This looks the commit up in the stash list (`Missing` when absent, nothing done), applies it with `git stash apply --index` so staged changes come back staged (falling back to a plain apply only when git refuses the index without touching anything), and drops that one entry after a clean apply (`Restored`). An apply that conflicts keeps the stash (`Conflict`).
- **Parameters:** -StashCommit, -Quiet
- **Usage:** `Restore-RepositoryStash -StashCommit (git rev-parse refs/stash)`

```powershell
# Inside a repository: restore the stash that was just made, and only that one
$stash = git rev-parse refs/stash
Restore-RepositoryStash -StashCommit $stash
```

**See also:** [Update-Repository](#update-repository)

## [Set-GitConsoleColor](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Set-GitConsoleColor.ps1)

- **Description:** Keeps git's colors while its output goes through `Out-Host`. `Update-Repository` sends git's output to the console that way so it never ends up in the function's result, but to git that is a pipe, and it drops its colors - the green and red `+` and `-` of a pull's diffstat among them. This function forces `color.ui=always` through git's environment configuration (`GIT_CONFIG_COUNT`, `GIT_CONFIG_KEY_0`, `GIT_CONFIG_VALUE_0`) for every git call of the process that follows, and returns `$true`. It changes nothing and returns `$false` when the console output is redirected (a file or a pipe would get escape codes) or `GIT_CONFIG_COUNT` is already set (by a caller further up, or by the user). `-Off` removes the three variables; call it only when the matching call returned `$true`, so a nested call never undoes its caller's setting. Porcelain and format output (`status --porcelain`, `rev-parse`, `stash list --format`) is never colored, so nothing a function parses changes.
- **Parameters:** -Off
- **Usage:** `$colored = Set-GitConsoleColor; try { git merge --ff-only origin/master | Out-Host } finally { if ($colored) { Set-GitConsoleColor -Off } }`

**See also:** [Update-Repository](#update-repository)

## [Sync-RepositoryHooks](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Sync-RepositoryHooks.ps1)

- **Description:** Turns one clone's tracked git hooks on or off, to match its `RepositoryGroups` entry. Git does not share hooks through a clone: a repository can track them in a folder (by convention `.githooks`), but they run only once `core.hooksPath` names that folder in the clone's own configuration. With `-HooksPath` (the entry carries `Hooks`) it reads `git config --local core.hooksPath` and writes the folder only when the value differs, then records what it wrote ([`Get-RepositoryHooksState`](#get-repositoryhooksstate)). Without `-HooksPath` (the entry is not marked) it does nothing at all, and runs no git, unless an earlier call recorded a value for this clone: a value that is still the recorded one is unset, and one changed by hand since is left alone and reported once. Only the clone's local configuration is ever written - never the global or system level, never `.git/hooks`. A folder that does not exist in the working tree is reported and never created; a folder that is absolute, starts with `~` or has a `..` segment is refused; a value set by hand to the configured folder is kept and not recorded; a path that is not the top of its own working tree is refused. Returns `Name`, `LocalPath`, `HooksPath`, `Found` and `Outcome`: `None`, `Set`, `AlreadySet`, `MissingFolder`, `Invalid`, `Removed`, `Kept`, `NotARepository` or `Error`. `-Quiet` logs nothing. Called by `Update-Repositories` for every repository it clones or updates and by `Initialize-Repository` for a marked URL.
- **Parameters:** -Name, -LocalPath, -HooksPath, -Quiet
- **Usage:** `Sync-RepositoryHooks -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -HooksPath ".githooks"`, `Sync-RepositoryHooks -Name MyRepo -LocalPath "<DevRoot>\MyRepo"`

A hook is code the repository runs on this machine at every commit, so the mechanism is opt-in per repository: nothing is turned on for a repository the configuration does not mark, whatever folders it holds.

| Outcome | What happened |
| ------- | ------------- |
| `None` | Not marked and nothing recorded for this clone. Nothing read or written. |
| `Set` | `core.hooksPath` was written (it was unset or had another value) and recorded. |
| `AlreadySet` | The value was already the configured folder. Nothing written. |
| `MissingFolder` | The configured folder is not in the working tree (a branch without it, a typo). Nothing written. |
| `Invalid` | The configured folder is not a folder inside the repository. Nothing written. |
| `Removed` | The entry is no longer marked; the recorded value was unset (or was already gone) and the record dropped. |
| `Kept` | The entry is no longer marked, but the value was changed by hand since it was written. Left alone, the record dropped. |
| `NotARepository` | The path is not the top of its own working tree. Nothing written. |
| `Error` | git refused the write. |

```powershell
# Point core.hooksPath of one clone at its tracked hooks folder
Sync-RepositoryHooks -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -HooksPath ".githooks"

# Take it back, when an earlier call wrote it and it was not changed since
Sync-RepositoryHooks -Name MyRepo -LocalPath "<DevRoot>\MyRepo"
```

**See also:** [Update-Repositories](#update-repositories), [Initialize-Repository](#initialize-repository), [Get-RepositoryHooks](#get-repositoryhooks)

## [Test-GitRepository](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Test-GitRepository.ps1)

- **Description:** Tells whether a path is inside a git repository, by walking up to the root looking for a `.git` entry. Both shapes count: the ordinary `.git` DIRECTORY of a normal clone, and the `.git` FILE a worktree or a submodule carries (a one-line `gitdir: ...` pointer). Neither is opened; the test is `Test-Path` and nothing else. A path that does not exist is not an error - the walk simply finds no `.git` above it and returns `$false` - so a caller can pass a stale `$PWD` without guarding it.
- **Parameters:** `[-Path]`
- **Usage:** `Test-GitRepository`, `Test-GitRepository -Path "C:\Development\WinuX\Windows"`, `if (Test-GitRepository) { onefetch }`

No process is spawned. `git rev-parse --is-inside-work-tree` answers the same question more thoroughly - it knows about `GIT_DIR`, `.git` files pointing nowhere, and the ceiling directories - but it costs a process launch, and this runs on every `Show-TerminalGreeting` call and therefore on every `c` and every shell start. The walk is a handful of stat calls and is not measurable.

| Parameter | Type     | Default     | Description                                                                                                       |
| --------- | -------- | ----------- | ------------------------------------------------------------------------------------------------------------------- |
| `-Path`   | `string` | `$PWD.Path` | The directory to start the walk at. A file path works as long as its directory exists - the walk starts there.    |

```powershell
# Is this shell inside a repository?
Test-GitRepository

# Any directory below the root answers the same way
Test-GitRepository -Path "C:\Development\WinuX\Windows\PowerShell"

# The guard Invoke-Onefetch is built on
if (Test-GitRepository) { onefetch }
```

**See also:** [Invoke-Onefetch](system.md#invoke-onefetch), [Show-TerminalGreeting](system.md#show-terminalgreeting), [Test-GitRepository configuration guide](../configuration/guides/git/Test-GitRepository.md)

## [Update-Repositories](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Update-Repositories.ps1)

- **Description:** Clones or updates one or more git repositories defined in `RepositoryGroups` in `Configuration.psd1`, where repositories are organized into named groups (for example "Private" and "Work") defined in configuration, never in code. With no parameters it shows an interactive menu grouped by group name; otherwise it updates one or more groups (`-Group`), a named repository, everything (`-All`), or a specific URL/path pair. The selection modes are mutually exclusive, enforced by parameter sets. Each existing repository is updated by [`Update-Repository`](#update-repository): local changes are stashed, the checked-out branch is fast-forwarded, and the stash is popped. With `-IncludeDefaultBranch`, or `RepositoryUpdate.IncludeDefaultBranch` in configuration, each repository's default branch is fast-forwarded too, without checking it out. A repository missing locally is cloned, or with `-NoClone` reported and skipped; a clone that left no repository behind needs attention. A repository whose entry carries `Hooks = "<folder>"` has its tracked git hooks turned on after it is cloned or updated, and turned off again once the key is removed ([`Sync-RepositoryHooks`](#sync-repositoryhooks)); a repository that is not marked is never touched. `-Quiet` prints the title, a blank line, then one line per repository plus a totals line (via [`Format-RepositoryUpdateResult`](#format-repositoryupdateresult)), each line and each count colored by its bucket (updated green, up to date white, need attention red, skipped yellow), and lists the stashes a repository holds (`git stash list`) under its line. A run that spans several groups prints a heading per group, in configuration order. Archive mode downloads repository contents without the `.git` directory (to the Desktop by default) via `git clone --depth 1` with `.git` removal. Administrator privileges are required only to clone: in archive mode, and when a selected repository is missing and `-NoClone` is not given. When `$global:GithubPat` is set (`Install-Bootstrap` caches its `-Token` there), clones and archive downloads authenticate with it.
- **Parameters:** -Repositories, -RepositoryUrl, -LocalPath, -Group, -All, -InCurrentDirectory, -Archive, -IncludeDefaultBranch, -NoClone, -Quiet
- **Usage:** `Update-Repositories`, `Update-Repositories MyRepo`, `Update-Repositories -Group Private`, `Update-Repositories -Group Private, Work`, `Update-Repositories -All`, `Update-Repositories -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo"`, `Update-Repositories -All -Archive`, `Update-Repositories -All -Archive -InCurrentDirectory`, `Update-Repositories -All -IncludeDefaultBranch`, `Update-Repositories MyRepo -IncludeDefaultBranch:$false`, `Update-Repositories -All -NoClone -Quiet`

Repository URL and local-path mappings are read from `RepositoryGroups` in `Configuration.psd1`, and every selection mode is expanded by [`Resolve-RepositoryTargets`](#resolve-repositorytargets), so repositories are updated in the order the configuration lists them and a repository that appears in more than one selected group is updated only once. In a normal update each repository is checked for uncommitted changes and, if found, a timestamped stash (`<branch>_yyyy-MM-dd_HH-mm-ss`) is created, the branch is fetched from origin and fast-forwarded, and exactly that stash is restored. The stash is created with an ephemeral per-command identity (`-c user.name/-c user.email`), so it works even on machines where no global git identity is configured yet - stash authorship is throwaway metadata (Bootstrap additionally restores the real identity from `GitConfig` before calling this function). What keeps local work safe is listed under [`Update-Repository`](#update-repository).

The default-branch step ([`Resolve-RepositoryDefaultBranch`](#resolve-repositorydefaultbranch), then [`Update-RepositoryDefaultBranch`](#update-repositorydefaultbranch)) runs `git fetch origin <default>:<default>`: git refuses anything but a fast-forward, and the working tree and the stash are never touched. It runs before the stash is popped and also after a pull that could not fast-forward. A default branch with local commits origin does not have is left exactly as it is, and one that was never checked out locally is skipped, never created. The Bootstrap repository step calls this function, so it follows the same configuration.

A repository missing locally is cloned via `Initialize-Repository`, which takes ownership of the new folder and is the only reason Administrator is needed; updating repositories that already exist works in any shell. The Administrator check happens once, after the selection and before the first clone. In archive mode it produces plain source (no git history): a `git clone --depth 1` whose `.git` directory is then removed, skipping any target that already exists. Each copy lands in `<root>\<ArchiveFolder>\<repository>`: the root is the Desktop, or `RepositoryUpdate.ArchiveRoot` (absolute, or relative to the Desktop), and `ArchiveFolder` on a `RepositoryGroups` entry is a relative path of any depth, absent meaning the root itself, so one run can rebuild a whole folder tree. `-InCurrentDirectory` replaces the root and keeps the folders.

Git does not share hooks through a clone, so a repository that tracks its hooks in a folder (by convention `.githooks`) needs `git config core.hooksPath <folder>` in every clone on every machine. An entry marked `Hooks = ".githooks"` has that done for it: after the repository is cloned or updated, [`Sync-RepositoryHooks`](#sync-repositoryhooks) writes the clone's local `core.hooksPath` when it differs and records the write, and once the key is removed it unsets the value it wrote, leaving a value set by hand alone. It is opt-in per repository because a hook is code that runs on this machine at every commit. With `-Quiet` the repository's line ends with what happened (`hooks path set to [.githooks]`, `hooks folder [.githooks] missing`); such a note never changes the line's bucket or color. The step is skipped in archive mode, for an explicit `-RepositoryUrl` / `-LocalPath` pair (it names no entry), and for a repository that is not on disk or not its own repository. [`Get-RepositoryHooks`](#get-repositoryhooks) lists every marked repository with the value found in its clone.

> [!NOTE]
> Archive mode does **not** use `git archive --remote`. That asks the server to run the `git-upload-archive` service, which GitHub serves on no protocol - it answers HTTP 422 and git exits 128. Since every URL this function builds comes from `Universal.GitHub`, the attempt could never succeed; it only cost two failed round trips per repository (one for `main`, one for `master`) and printed a misleading "git archive not supported" warning on every single download.

| Parameter             | Description                                                                                                                                      |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| `-Repositories`       | One or more repository names to update by name, as defined in `RepositoryGroups` (positional).                                                   |
| `-RepositoryUrl`      | HTTPS URL of a specific repository to update. Must be paired with `-LocalPath`.                                                                  |
| `-LocalPath`          | Absolute local path for the repository. Must be paired with `-RepositoryUrl`.                                                                    |
| `-Group`              | One or more group names from `RepositoryGroups`, matched case-insensitively. An unknown name lists the configured groups and updates nothing.     |
| `-All`                | Updates every repository regardless of group.                                                                                                    |
| `-InCurrentDirectory` | Clones into the current working directory instead of the configured paths. With `-Archive` the current directory replaces the archive root and each entry's `ArchiveFolder` still applies. |
| `-Archive`            | Downloads repository contents without git history, under `RepositoryUpdate.ArchiveRoot` (the Desktop by default) and each entry's `ArchiveFolder`. |
| `-IncludeDefaultBranch` | Also fast-forward each repository's default branch. Not given: `RepositoryUpdate.IncludeDefaultBranch` decides (default off). `-IncludeDefaultBranch:$false` turns it off for one call. |
| `-NoClone`            | Report and skip repositories missing locally instead of cloning them, so the call never needs Administrator.                                    |
| `-Quiet`              | One line per repository plus a totals line, with git silenced, and a repository's stashes listed under its line. The form the automatic update prints - the `RepositoryUpdate` [startup task](workflow.md#invoke-startuptasks). |

```powershell
# Interactive menu - all configured repositories grouped by type
Update-Repositories

# Update a single repository by name
Update-Repositories MyRepo

# Update all repositories in one group
Update-Repositories -Group Private

# Update several groups, in that order, with shared repositories updated once
Update-Repositories -Group Private, Work

# Update every configured repository
Update-Repositories -All

# Clone or update a specific repository by URL into a chosen path
Update-Repositories -RepositoryUrl "https://github.com/user/MyRepo" -LocalPath "<DevRoot>\MyRepo"

# Download all repositories as plain source (no .git) to the Desktop
Update-Repositories -All -Archive

# Archive specific repositories into the current directory
Update-Repositories MyRepo OtherProject -Archive -InCurrentDirectory

# Also bring each repository's default branch (master) up to date
Update-Repositories -All -IncludeDefaultBranch

# Everything already on disk, one line each, without asking for Administrator
Update-Repositories -All -NoClone -Quiet
```

What `-Quiet` prints for a run over two groups, with the default branch on (illustrative names):

```text
[Updating All Repositories]

[Private]

=> [MyRepo] master - up to date

	* Stashes =>
		* stash@{0}: On master: MyStash
		* stash@{1}: On master: master_2026-10-27_09-15-00

=> [OtherProject] feature/login - updated, master fast-forwarded

[Work]

=> [MyWorkRepo] develop - up to date, main up to date

=> Repositories => 1 updated, 2 up to date, 0 need attention, 0 skipped
```

On the console each repository line is colored by its bucket, and each count of the totals line has the color of its lines whatever its value (`Write-LogSegments`): updated green, up to date white, need attention red, skipped yellow; the rest of the totals line is white. A repository that holds stashes, whoever made them, lists them under its line in white: `* Stashes =>` one tab in, each `git stash list` entry two tabs in, and a blank line before the next repository. Only a folder that is the top of its own repository is asked, so a path inside another repository never shows that repository's stashes.

**See also:** [Configuration: Add Repository](../configuration/guides/git/add-new-repository.md), [Modules: Workflow](workflow.md)

## [Update-Repository](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Update-Repository.ps1)

- **Description:** Updates one cloned repository, the per-repository step of `Update-Repositories`: stashes local changes (untracked files included, ephemeral identity), fetches and fast-forwards the checked-out branch, optionally fast-forwards the default branch without checking it out, then restores exactly its own stash. Losing local work is never an acceptable outcome, so every step either leaves the repository as it was or is undone - see the safety rules below. A checked-out branch origin does not have (never pushed) has nothing to pull, and a fetch that fails while origin has the branch (offline) pulls nothing and is reported as such instead of as up to date. Returns one result object. Without `-Quiet` every step is logged and git's own output reaches the console; with `-Quiet` nothing is logged and git is silenced. Without `-Quiet`, git's own output reaches the console in color, the diffstat's `+` and `-` included, although it goes through `Out-Host` ([`Set-GitConsoleColor`](#set-gitconsolecolor)).
- **Parameters:** -Name, -LocalPath, -IncludeDefaultBranch, -Quiet
- **Usage:** `Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo"`, `Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -IncludeDefaultBranch -Quiet`

When neither `RepositoryUpdate.DefaultBranch` nor `origin/HEAD` names the default branch (a repository not created by `git clone`), it asks origin once with `git remote set-head origin --auto`, which writes only that local ref, and resolves again - so such a repository heals itself on its first run.

Safety rules, each one covered by a test against real git in `Windows/PowerShell/Modules/Tests/Modules/Git/Update-Repository.DataSafety.*.Tests.ps1` (run them all with `Run-Tests -TestName "Update-Repository.DataSafety"`) - every case there fingerprints every file, commit, stash and branch before and after a real update and fails on any loss:

| Situation | What happens |
| --- | --- |
| The path is not the top of a working tree (a plain folder, or a folder inside another repository) | `NotARepository` - nothing is run, so the enclosing repository is never touched. |
| A merge, rebase, cherry-pick, revert or bisect is in progress, or conflicts are unresolved | `Busy` - nothing is stashed or fast-forwarded. `git merge --abort` is never run anywhere. |
| Detached HEAD (a checked-out tag, a bisect position) | `Detached` - nothing is pulled, so HEAD never moves. |
| Staged and unstaged changes, untracked files | Stashed together, restored with `git stash apply --index` so what was staged is staged again (plain apply only when git cannot rebuild the index). |
| Ignored files | Never stashed and never overwritten: the fast-forward is `git merge --ff-only --no-overwrite-ignore`, which refuses (`Conflict`, nothing changed) when upstream starts tracking a path where an ignored local file lives. A plain `git pull` would silently replace it. |
| A dirty status with nothing git can stash (a submodule's new commits) | No stash is created, so nothing is restored - the user's own older stash is never applied. |
| Another git command stashes while ours is held | Ours is found by its commit ([`Restore-RepositoryStash`](#restore-repositorystash)), never by position; the other stash is left alone. |
| The stash push fails after creating the stash (a file Windows keeps locked) | Restored immediately; `StashFailed`. |
| The restore conflicts (a local edit overlaps an upstream edit) | `StashConflict` - the working tree holds the conflict markers and the stash is kept with the original changes, its name in the result. |
| Local commits origin does not have | The fast-forward refuses (`Conflict`); commits and changes stay as they were. |

The result carries `Name`, `LocalPath`, `Branch`, `Outcome` (`Updated`, `UpToDate`, `NoUpstream`, `FetchFailed`, `Conflict`, `Detached`, `Busy`, `NotARepository`, `StashFailed`, `StashConflict`, `StashMissing` or `Error`), `DefaultBranch`, `DefaultBranchOutcome` (`$null` when the step did not run, `Unresolved` when no default branch could be named, otherwise what `Update-RepositoryDefaultBranch` returned) and `StashName` (set only while a stash is still held). The repository must exist; cloning is `Update-Repositories`' job.

| Parameter               | Type     | Default    | Description                                                         |
| ----------------------- | -------- | ---------- | ------------------------------------------------------------------- |
| `-Name`                 | `string` | (required) | Display name, used in messages and returned in the result.          |
| `-LocalPath`            | `string` | (required) | The repository's working-tree path. Must exist.                     |
| `-IncludeDefaultBranch` | `switch` | off        | Also fast-forward the default branch.                               |
| `-Quiet`                | `switch` | off        | Log nothing and silence git; the caller prints the result.          |

```powershell
# Update one repository, preserving local changes
Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo"

# The same, master too, and only the result back
Update-Repository -Name MyRepo -LocalPath "<DevRoot>\MyRepo" -IncludeDefaultBranch -Quiet | Format-List
```

**See also:** [Update-Repositories](#update-repositories), [Update-RepositoryDefaultBranch](#update-repositorydefaultbranch), [Format-RepositoryUpdateResult](#format-repositoryupdateresult)

## [Update-RepositoryDefaultBranch](https://github.com/IvanPavlak/WinuX/blob/master/Windows/PowerShell/Modules/Git/Functions/Update-RepositoryDefaultBranch.ps1)

- **Description:** Fast-forwards a repository's default branch (for example `master`) without checking it out, by running `git fetch origin <default>:<default>`. The refspec has no leading `+`, so git refuses anything but a fast-forward, and fetching into a branch that is not checked out never touches the working tree, the index or the stash. Returns one outcome: `Current` (the default branch is the checked-out one, nothing to do), `Missing` (no local branch of that name; skipped, never created), `UpToDate`, `Updated`, `Diverged` (the local branch has commits origin does not; left untouched) or `Failed` (offline, no such remote branch, or the branch is checked out in another worktree). With `-Quiet` it logs nothing and silences git, and the caller reports the outcome.
- **Parameters:** -DefaultBranch, -CurrentBranch, -LocalPath, -Quiet
- **Usage:** `Update-RepositoryDefaultBranch -DefaultBranch master -CurrentBranch feature/login`, `Update-RepositoryDefaultBranch -DefaultBranch master -CurrentBranch feature/login -LocalPath "<DevRoot>\MyRepo" -Quiet`

A rejected fast-forward and a failed fetch exit with the same code, so the outcome is decided from the refs afterwards: when the local branch is not an ancestor of `origin/<default>`, the two have diverged.

| Parameter        | Type     | Default     | Description                                                          |
| ---------------- | -------- | ----------- | -------------------------------------------------------------------- |
| `-DefaultBranch` | `string` | (required)  | The default branch's name, typically from `Resolve-RepositoryDefaultBranch`. |
| `-CurrentBranch` | `string` | (required)  | The checked-out branch.                                              |
| `-LocalPath`     | `string` | `$PWD.Path` | The repository's working-tree path.                                  |
| `-Quiet`         | `switch` | off         | Log nothing and silence git; the caller prints the outcome.          |

```powershell
# Bring master up to date while a feature branch stays checked out
Update-RepositoryDefaultBranch -DefaultBranch master -CurrentBranch feature/login

# Resolve the name first, as Update-Repositories does
$default = Resolve-RepositoryDefaultBranch -LocalPath "<DevRoot>\MyRepo"
Update-RepositoryDefaultBranch -DefaultBranch $default -CurrentBranch (git -C "<DevRoot>\MyRepo" rev-parse --abbrev-ref HEAD) -LocalPath "<DevRoot>\MyRepo"
```

**See also:** [Resolve-RepositoryDefaultBranch](#resolve-repositorydefaultbranch), [Update-Repositories](#update-repositories), [Update-RepositoryDefaultBranch configuration guide](../configuration/guides/git/Update-RepositoryDefaultBranch.md)

## Configuration

### Repository URL Structure

Repositories are configured in `Configuration.psd1`:

```powershell
Universal = @{
    GitHub = @{
        Base = "https://YourUsername@github.com"
        Private = @{
            MyRepo = "/YourUsername/MyRepo.git"
            Obsidian = "/YourUsername/Obsidian.git"
        }
        MyOrg = @{
            MyWorkRepo = "/my-org/MyWorkRepo.git"
        }
    }
}
```

### Repository Groups

```powershell
RepositoryGroups = @(
    @{ Private = @(
            @{ Name = "MyRepo"; UrlPath = "Universal.GitHub.Private.MyRepo"; LocalPath = "RepoRoot" }
        )
    }
    @{ Work = @(
            @{ Name = "MyWorkRepo"; UrlPath = "Universal.GitHub.MyOrg.MyWorkRepo"; LocalPath = "Projects.MyOrg.MyWorkRepo.Root" }
        )
    }
)
```

- **Group key** (e.g. `Private`, `Work`): freely configurable category; `-Group <name>` and the interactive menu follow whatever groups you define - no group name is known to code
- **Name**: Display name and identifier
- **UrlPath**: Dot-notation path to URL in Universal section
- **LocalPath**: Dot-notation path to local directory

### Git Configuration

```powershell
GitConfig = @{
    WingetPackageId = "Git.Git"
    UserName        = "Your Name"
    UserEmail       = "your@email.com"
}
```

### Git Status Arguments

```powershell
GitStatusArguments = @('--short')   # arguments GitStatus (gs) passes to `git status`
```

## Common Workflows

### Daily Update

```powershell
# Update all personal and work repos
Update-Repositories -All
```

### New Machine Setup

```powershell
# Bootstrap does this automatically
Bootstrap -WithInitialSetup

# Or manually clone all repos:
Update-Repositories -All
```

### Quick Obsidian Backup

```powershell
# From anywhere
Git-Obsidian
# Commits and pushes Obsidian vault
```

### Feature Branch Workflow

```powershell
# Create feature branch and switch to it
gb feature/new-feature
gsw feature/new-feature

# Work on feature...

# Merge main into your branch to stay up to date
gmm

# Clean up
gbd feature/new-feature
```

### Worktree Workflow

```powershell
# Work on a second branch in its own folder
git worktree add -b feature/hotfix ..\MyRepo-hotfix

# Done with it: remove the folder, then answer Yes to delete the branch too
gwd feature/hotfix
```
