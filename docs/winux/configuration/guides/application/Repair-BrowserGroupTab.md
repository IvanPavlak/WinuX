# Repair-BrowserGroupTab

Brings a browser group's window to a known state - every URL open, in config order, first URL active - for the tab-aware check `Open-Browser` runs.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`Universal.Browsers.<Name>.Exe`](../../configuration-reference.md#browser-configuration) | string (path, placeholders expand) | the browser's default install path | The executable started to open a missing URL into the group's window. |
| [`Universal.Browsers.<Name>.NewTabArg`](../../configuration-reference.md#browser-configuration) | string | Firefox `-new-tab`, Chrome, Edge and Brave `""` | The argument passed before the URL so it opens as a new tab of the last active window, which is the group's window brought to the foreground (its virtual desktop shown first when it sits on another one). Empty passes the URL alone. |
| [`BrowserGroupMatching.BrowserProcessNames`](../../configuration-reference.md#more-sections-quick-reference) | hashtable of browser name to process name | `Firefox`, `Chrome`, `Edge`, `Brave` | The process whose windows are read. A browser missing here falls back to its name in lower case. |
| [`BrowserGroupMatching.TabAware.TabReadMilliseconds`](../../configuration-reference.md#tab-aware-browser-groups) | int | `1000` | How long one read of a window's tab strip keeps retrying while the browser builds its accessibility tree. |
| [`BrowserGroupMatching.TabAware.NewTabLoadSeconds`](../../configuration-reference.md#tab-aware-browser-groups) | int | `10` | How long to wait for a tab opened into the group's window to show a title that matches its URL. When it does not, the group is opened as a new window instead. |

Whether this function runs at all is decided by `Universal.Browsers.<Name>.TabAware`, which [`Open-Browser`](Open-Browser.md) reads.

## Decisions

1. Do you use a browser whose new-tab argument differs from the shipped ones?
    - Options: Set its `NewTabArg` (for a Chromium browser usually `""`, since the URL alone opens a tab in the last active window).
    - Default: Firefox `-new-tab`, every other shipped browser `""`.
    - More detail: [`Universal.Browsers`](../../configuration-reference.md#browser-configuration)
2. Do missing tabs open but the group still ends up in a new window, because a page loads slowly?
    - Options: Raise `NewTabLoadSeconds`, for example to `20`.
    - Default: `10` seconds.
    - More detail: [`BrowserGroupMatching.TabAware`](../../configuration-reference.md#tab-aware-browser-groups)
3. Is the tab strip reported unreadable, so `Open-Browser` falls back to window titles?
    - Options: Raise `TabReadMilliseconds`, for example to `2000`.
    - Default: `1000`, enough for a browser that has been idle.
    - More detail: [`BrowserGroupMatching.TabAware`](../../configuration-reference.md#tab-aware-browser-groups)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

Every key on this page sits inside a hashtable, so you only restate the keys you change.

## Steps Overview

1. Set `Universal.Browsers.<Name>.NewTabArg`
2. Set `BrowserGroupMatching`
3. Reload and confirm the merge landed

## Step 1: Set `Universal.Browsers.<Name>.NewTabArg`

The argument that opens a URL as a new tab of the last active window, set next to the `TabAware` flag that turns the check on.

```powershell
Universal = @{
    Browsers = @{
        Vivaldi = @{
            Exe          = "{User}\AppData\Local\Vivaldi\Application\vivaldi.exe"
            PrivateArg   = "--incognito"
            NewWindowArg = "--new-window"
            NewTabArg    = ""
            TabAware     = $true
        }
    }
}
```

## Step 2: Set `BrowserGroupMatching`

The process name of a browser the shipped map does not know, and the tab-aware timings.

```powershell
BrowserGroupMatching = @{
    BrowserProcessNames = @{
        Vivaldi = "vivaldi"
    }
    TabAware = @{
        TabReadMilliseconds = 2000
        NewTabLoadSeconds   = 20
    }
}
```

## Step 3: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.Universal.Browsers.Vivaldi
$global:Configuration.BrowserGroupMatching.TabAware
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.Universal.Browsers.GetEnumerator() | ForEach-Object { "$($_.Key): NewTabArg = '$($_.Value.NewTabArg)', TabAware = $($_.Value.TabAware)" }
$global:Configuration.BrowserGroupMatching.BrowserProcessNames
$global:Configuration.BrowserGroupMatching.TabAware
```

`Repair-BrowserGroupTab` itself opens and moves tabs, so it is not a verification command; run `Open-Browser GroupName` and read its "already opened" line instead. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    Universal = @{
        Browsers = @{
            Vivaldi = @{
                Exe          = "{User}\AppData\Local\Vivaldi\Application\vivaldi.exe"
                PrivateArg   = "--incognito"
                NewWindowArg = "--new-window"
                NewTabArg    = ""
                TabAware     = $true
            }
        }
    }
    BrowserGroupMatching = @{
        BrowserProcessNames = @{
            Vivaldi = "vivaldi"
        }
        TabAware = @{
            TabReadMilliseconds = 2000
            NewTabLoadSeconds   = 20
        }
    }
}
```

## Related

- [`Repair-BrowserGroupTab` in the Application module reference](../../../modules/application.md#repair-browsergrouptab) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Open-Browser`](Open-Browser.md) - runs this check and reads the `TabAware` flag
- [`Find-BrowserTabForUrl`](Find-BrowserTabForUrl.md) - reads `BrowserGroupMatching.TabAware.RepositoryHosts`
- [`Set-WorkspaceWindowLayout`](../window/Set-WorkspaceWindowLayout.md) - reads the same configuration, for `Sync-BrowserLayoutTab`
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
