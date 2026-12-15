# Set-WorkspaceWindowLayout

Loads and applies a predefined, machine-specific window layout for a workspace.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`SimpleLayoutWorkspaces`](../../configuration-reference.md#more-sections-quick-reference) | array of workspace names | `@("Fullscreen", "Empty")` | Workspaces applied as a simple layout. They still load their `<Workspace>_<MachineType>.psd1` file, but its zone layouts are applied to every monitor on every existing virtual desktop, and every window is placed in its own monitor's single fullscreen zone wherever it is (`Empty` places none) - no desktop resize, no wait, no per-entry positioning, no verification, and no preservation of live alongside workspaces. `Add-WindowLayout -Simple` adds a name to it. |
| [`LayoutMachineTypeOverrides`](../../configuration-reference.md#layout-set-overrides) | hashtable of machine type to layout set name | `@{ Test = "" }` | Lets a machine use another machine layout set - for example a laptop docked to a different monitor arrangement. `Get-LayoutMachineType` resolves it, so layouts and the reset target can never disagree. An override name is not a machine type: it needs no `ValidMachineTypes` entry and no base paths, only `<Workspace>_<Name>.psd1` layout files. |
| [`SmallDisplayMachineType`](../../configuration-reference.md#layout-set-overrides) | string | empty string | The layout set read when the primary display is laptop-class (at most 3000px wide) and no `LayoutMachineTypeOverrides` entry applies. Resolved by `Get-LayoutMachineType`. |
| [`WorkspaceLayoutPipelining`](../../configuration-reference.md#layout-numbers--zone-mappings) | bool | `$true` | Whether each virtual desktop is positioned and snapped as soon as every window on it is stable, while the slower windows on other desktops still load. `$false` restores the strictly sequential wait, then position, then snap order. |
| [`ProjectOverrides`](../../configuration-reference.md#workspace-layouts) (layout file) | hashtable of project scope to `@{ Monitors; Layout }` | none | Lives at the end of a `<Workspace>_<MachineType>.psd1` layout file, not in `Configuration.psd1`. With `-Project` (handed over by `Open-Workspace`) the covered variants replace the base entries of the same desktop and monitor. Project tokens are checked against `ProjectActions`, zones against `ZoneNameMappings` (through `Merge-LayoutProjectOverrides`). |
| [`Universal.Browsers.<Name>.TabAware`](../../configuration-reference.md#browser-configuration) | bool | `$false` for every browser | Whether the tabs of that browser's windows are read so the tab a titled layout entry names is selected (through `Sync-BrowserLayoutTab`, without keystrokes) and the window title shows it. A titled entry no window and no tab matches is reported as `No tab matching [...]`. With no tab-aware browser nothing is read, and every browser window gets the Ctrl+1 first-tab step. |
| [`BrowserGroupMatching.BrowserProcessNames`](../../configuration-reference.md#more-sections-quick-reference) | hashtable of browser name to process name | `Firefox`, `Chrome`, `Edge`, `Brave` | The process whose windows are read for each tab-aware browser. A browser missing here falls back to its name in lower case. |
| [`BrowserGroupMatching.TabAware.TabReadMilliseconds`](../../configuration-reference.md#tab-aware-browser-groups) | int | `1000` | How long one read of a window's tab strip keeps retrying while the browser builds its accessibility tree. A window whose strip still cannot be read keeps the Ctrl+1 first-tab step. |

## Decisions

1. Which workspaces need only a simple layout?
    - Options: One name per workspace. The array replaces wholesale.
    - Default: `Fullscreen` and `Empty`.
    - More detail: [`SimpleLayoutWorkspaces`](../../configuration-reference.md#more-sections-quick-reference)
2. Should this machine use another machine layout files?
    - Options: Machine type to override name. Empty means use the machine own type.
    - Default: Empty - no override.
    - More detail: [`LayoutMachineTypeOverrides`](../../configuration-reference.md#layout-set-overrides)
3. Should a laptop-class primary display read its own layout set?
    - Options: A machine type or layout override name. Empty means display size never switches the set.
    - Default: Empty.
    - More detail: [`SmallDisplayMachineType`](../../configuration-reference.md#layout-set-overrides)
4. Should desktops be positioned and snapped as they become ready?
    - Options: `$true` pipelines each desktop into the wait phase; `$false` waits for the slowest window first.
    - Default: `$true`. Switch it off to compare the two orders with `Get-WorkspaceBenchmark`, or if a layout misbehaves only with pipelining on.
    - More detail: [`WorkspaceLayoutPipelining`](../../configuration-reference.md#layout-numbers--zone-mappings)
5. Does the layout of a workspace depend on the project it is opened for?
    - Options: Keep one layout file per workspace and machine type, and add a `ProjectOverrides` block at its end with one variant per project scope (`"MyProject"`, `"MyProject/OtherProject"`) that replaces whole desktop-and-monitor pairs. Several selected projects apply in selection order, the later one wins.
    - Default: No `ProjectOverrides` - every project gets the base layout.
    - More detail: [`ProjectOverrides`](../../configuration-reference.md#workspace-layouts)
6. Should the layout find a browser entry by a tab that is not the active one?
    - Options: Set `TabAware = $true` for each browser you use in layouts (checked with Firefox, Chrome and Edge). The layout then selects the tab a titled entry's `WindowTitle` names, without keystrokes, and reports `No tab matching [...]` when no tab anywhere matches, or that the tab is open only in a window serving another entry, which then needs a window of its own.
    - Default: `$false` for every browser: a browser window is matched by its active tab's title only, after a Ctrl+1 first-tab step.
    - More detail: [`Universal.Browsers`](../../configuration-reference.md#browser-configuration)
7. Does a browser you mark tab-aware run under a process name the base map does not know?
    - Options: Add the browser to `BrowserGroupMatching.BrowserProcessNames` with its process name (without `.exe`).
    - Default: The shipped map; any other browser is looked up by its name in lower case.
    - More detail: [`BrowserGroupMatching`](../../configuration-reference.md#more-sections-quick-reference)
8. Are tabs reported as unreadable or missing on a slow or busy machine?
    - Options: Raise `TabReadMilliseconds`, for example to `2000`.
    - Default: `1000`, enough for a browser that has been idle.
    - More detail: [`BrowserGroupMatching.TabAware`](../../configuration-reference.md#tab-aware-browser-groups)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

On this page that bites on `SimpleLayoutWorkspaces` - that key is an array, so whatever you write is the complete value.

## Steps Overview

1. Set `SimpleLayoutWorkspaces`
2. Set `LayoutMachineTypeOverrides`
3. Set `SmallDisplayMachineType`
4. Set `WorkspaceLayoutPipelining`
5. Add `ProjectOverrides` to a layout file
6. Set `Universal.Browsers.<Name>.TabAware`
7. Set `BrowserGroupMatching`
8. Reload and confirm the merge landed

## Step 1: Set `SimpleLayoutWorkspaces`

Workspaces applied as a simple layout. Each still needs its `<Workspace>_<MachineType>.psd1` file, but only its `Monitors` section matters: the zone layouts are applied to every monitor on every existing virtual desktop, and every window is placed in its own monitor's single fullscreen zone wherever it is (`Empty` places none). There is no desktop resize, no wait, no per-entry positioning and no verification, and live alongside workspaces are not preserved. `Add-WindowLayout -Simple` adds a name to this list.

```powershell
SimpleLayoutWorkspaces = @("Fullscreen", "Empty", "MyScratch")
```

## Step 2: Set `LayoutMachineTypeOverrides`

Lets a machine use another machine layout set - for example a laptop docked to a different monitor arrangement. `Get-LayoutMachineType` resolves it, so layouts and the reset target can never disagree. An override name is not a machine type: it needs no `ValidMachineTypes` entry and no base paths, only `<Workspace>_<Name>.psd1` layout files.

```powershell
LayoutMachineTypeOverrides = @{
    Test = "Docked"
}
```

## Step 3: Set `SmallDisplayMachineType`

The layout set read when the primary display is laptop-class (at most 3000px wide) and no `LayoutMachineTypeOverrides` entry applies. `Get-LayoutMachineType` resolves it; the set needs its own `<Workspace>_<Name>.psd1` files.

```powershell
SmallDisplayMachineType = "Laptop"
```

## Step 4: Set `WorkspaceLayoutPipelining`

Whether `Set-WorkspaceWindowLayout` positions and snaps each virtual desktop as soon as every window on it is stable, while the slower windows on other desktops are still loading. The shipped default is `$true`; set `$false` for the strictly sequential order.

```powershell
WorkspaceLayoutPipelining = $false
```

## Step 5: Add `ProjectOverrides` to a layout file

At the end of `Layouts/<MachineType>/<Workspace>_<MachineType>.psd1`, after the `Layout` array. Each variant names the desktops whose zone layout changes (`Monitors`) and the complete set of entries for every desktop and monitor it touches (`Layout`). Every entry needs `DesktopNumber` and `Monitor`, and its `Zone` must exist in the zone layout that desktop and monitor end up with.

```powershell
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

## Step 6: Set `Universal.Browsers.<Name>.TabAware`

Turns the tab-aware behaviour on per browser. The same flag also makes `Open-Browser` check browser groups tab by tab.

```powershell
Universal = @{
    Browsers = @{
        Firefox = @{ TabAware = $true }
    }
}
```

## Step 7: Set `BrowserGroupMatching`

Only when a browser's process name is not in the shipped map, or the tab strip needs longer to read.

```powershell
BrowserGroupMatching = @{
    BrowserProcessNames = @{
        Vivaldi = "vivaldi"
    }
    TabAware = @{
        TabReadMilliseconds = 2000
    }
}
```

## Step 8: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.SimpleLayoutWorkspaces
$global:Configuration.Universal.Browsers.Firefox.TabAware
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.SimpleLayoutWorkspaces
$global:Configuration.LayoutMachineTypeOverrides
$global:Configuration.SmallDisplayMachineType
$global:Configuration.WorkspaceLayoutPipelining
$global:Configuration.Universal.Browsers.GetEnumerator() | ForEach-Object { "$($_.Key): TabAware = $($_.Value.TabAware)" }
$global:Configuration.BrowserGroupMatching.TabAware.TabReadMilliseconds
Get-LayoutMachineType
Visualize-Layouts
(Merge-LayoutProjectOverrides -Config (Import-PowerShellDataFile "<RepoRoot>\Windows\PowerShell\Modules\Window\Layouts\PC\Client_PC.psd1") -Project MyProject).Errors
```

`Visualize-Layouts` draws one `PROJECT VARIANT [<key>]` drawing per variant; the last line lists a variant's errors (unknown project, entry without desktop or monitor, zone missing from the zone layout) without opening anything.

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    SimpleLayoutWorkspaces = @("Fullscreen", "Empty", "MyScratch")
    LayoutMachineTypeOverrides = @{
        Test = "Docked"
    }
    SmallDisplayMachineType = "Laptop"
    WorkspaceLayoutPipelining = $true
    Universal = @{
        Browsers = @{
            Firefox = @{ TabAware = $true }
        }
    }
    BrowserGroupMatching = @{
        BrowserProcessNames = @{
            Vivaldi = "vivaldi"
        }
        TabAware = @{
            TabReadMilliseconds = 2000
        }
    }
    # ProjectOverrides is not a Configuration.local.psd1 key - it goes at the end of the workspace's layout file (Step 5)
}
```

## Related

- [`Set-WorkspaceWindowLayout` in the Window module reference](../../../modules/window.md#set-workspacewindowlayout) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
- [Configure Window Layout](configure-window-layout.md) - the 3-layer layout system, zones and visualization
- [`Add-WindowLayout`](../configuration/Add-WindowLayout.md) - reads the same configuration
- [`Get-LayoutMachineType`](Get-LayoutMachineType.md) - reads the same configuration
- [`Merge-LayoutProjectOverrides`](Merge-LayoutProjectOverrides.md) - applies and validates the layout file's `ProjectOverrides`
- [`Sync-BrowserLayoutTab`](Sync-BrowserLayoutTab.md) - selects the tab a browser entry names, for browsers with `Universal.Browsers.<Name>.TabAware = $true`; this function hands it the three browser keys on this page
- [`Open-Browser`](../application/Open-Browser.md) - reads the same `TabAware` flag
- [`Repair-BrowserGroupTab`](../application/Repair-BrowserGroupTab.md) - reads the same `BrowserGroupMatching` keys
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
