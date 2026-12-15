# Find-BrowserTabForUrl

Finds the browser tab, by the title it shows, that holds a configured URL, for the tab-aware browser group check.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`BrowserGroupMatching.TabAware.RepositoryHosts`](../../configuration-reference.md#tab-aware-browser-groups) | hashtable of host name to `@{ ReservedOwners }` | `github.com` with 18 reserved first path segments | Hosts whose URLs name a repository as `owner/repo`. A tab matches such a URL only when its title holds `owner/repo` (spaces around the slash allowed, case ignored), never on the owner or the host name alone. An owner URL (`owner` alone) matches only the owner's own page: the tab name up to its first ` - `, ` | `, ` · `, `(` or `: ` must be the owner, compared without case, spaces or punctuation, and hold no `/`. A URL whose first path segment is one of the host's `ReservedOwners` (a site page such as `settings` or `notifications`) falls back to keyword matching. |

An owner page whose display name differs from the login (a profile titled with a full name, say) is not recognized, since the owner rule compares the tab name with the login.

## Decisions

1. Do your browser groups hold repository pages on a host other than GitHub, with URLs of the form `https://host/owner/repo`?
    - Options: Add the host (without `www.`) under `RepositoryHosts`, with the first path segments that are site pages rather than owners in `ReservedOwners`.
    - Default: Only `github.com`; URLs on any other host are matched by keywords, so a tab of another repository of the same owner can be taken for this one.
    - More detail: [`BrowserGroupMatching.TabAware`](../../configuration-reference.md#tab-aware-browser-groups)
2. Is a GitHub site page (not a repository) matched as if it were one?
    - Options: Add its first path segment to `github.com`'s `ReservedOwners`. That array replaces the shipped list, so copy the shipped list from `Configuration.psd1` and add to the copy.
    - Default: The shipped list (`orgs`, `settings`, `marketplace`, `features`, `topics`, `sponsors`, `apps`, `notifications`, `explore`, `search`, `login`, `pulls`, `issues`, `new`, `codespaces`, `dashboard`, `trending`, `discussions`).
    - More detail: [`BrowserGroupMatching.TabAware`](../../configuration-reference.md#tab-aware-browser-groups)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

On this page that bites on `ReservedOwners`: a new host merges in beside `github.com`, but restating `github.com`'s `ReservedOwners` replaces its whole list.

## Steps Overview

1. Set `BrowserGroupMatching.TabAware.RepositoryHosts`
2. Reload and confirm the merge landed

## Step 1: Set `BrowserGroupMatching.TabAware.RepositoryHosts`

Hosts whose URLs name a repository as `owner/repo`, each with the first path segments that are site pages.

```powershell
BrowserGroupMatching = @{
    TabAware = @{
        RepositoryHosts = @{
            "git.example.com" = @{ ReservedOwners = @("explore", "admin", "user") }
        }
    }
}
```

## Step 2: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.BrowserGroupMatching.TabAware.RepositoryHosts
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.BrowserGroupMatching.TabAware.RepositoryHosts.Keys
Find-BrowserTabForUrl -TabName "MyOrg/MyRepo: A sample repository", "MyOrg/OtherRepo" -Url "https://git.example.com/MyOrg/MyRepo"
```

The call returns `0`. `Find-BrowserTabForUrl -TabName "MyOrg/MyRepo", "MyOrg (My Name)" -Url "https://github.com/MyOrg"` returns `1`: the repository tab never counts as the owner page. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    BrowserGroupMatching = @{
        TabAware = @{
            RepositoryHosts = @{
                "git.example.com" = @{ ReservedOwners = @("explore", "admin", "user") }
            }
        }
    }
}
```

## Related

- [`Find-BrowserTabForUrl` in the Application module reference](../../../modules/application.md#find-browsertabforurl) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Get-BrowserTabRepairPlan`](Get-BrowserTabRepairPlan.md) - the group check that calls this matching
- [`Test-BrowserGroupAlreadyOpen`](Test-BrowserGroupAlreadyOpen.md) - the keyword matching used for every other URL (skipped with `-Exact`)
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
