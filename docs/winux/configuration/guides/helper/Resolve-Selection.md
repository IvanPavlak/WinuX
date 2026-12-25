# Resolve-Selection

The canonical interactive menu selector used throughout the system. Two settings decide how many options a menu shows at a time and how much of a nested menu is open at the start.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`MenuPageSize`](../../configuration-reference.md#menu-page-size) | int | `15` | How many options a menu shows at a time. A longer list ends with ` ... N more` and scrolls with the arrow keys. `0` shows every option. |
| [`MenuOpenLevels`](../../configuration-reference.md#menu-open-levels) | int | `1` | How many levels of a nested menu are open at the start, also of a flat list shown inside groups (`-OptionGroups`, the `Open-Workspace` menu). `1` shows the top groups only, `0` every level. |

## Decisions

1. How many options should a menu show at a time?
    - Options: any positive number, or `0` for the whole list.
    - Default: `15`.
    - More detail: [`MenuPageSize`](../../configuration-reference.md#menu-page-size)
2. How many levels of a nested menu should be open at the start?
    - Options: `1` for the top groups only, a higher number for more levels, or `0` for all of them.
    - Default: `1`.
    - More detail: [`MenuOpenLevels`](../../configuration-reference.md#menu-open-levels)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

Both keys are top-level scalars, so the value in your local file simply replaces the base one.

## Steps Overview

1. Set `MenuPageSize`
2. Set `MenuOpenLevels`
3. Reload and confirm the merge landed

## Step 1: Set `MenuPageSize`

Show every option of every menu, or pick another number. Leave it out to keep 15.

```powershell
MenuPageSize = 0
```

## Step 2: Set `MenuOpenLevels`

Show the items of the top groups right away, or pick another number of levels. Leave it out to start with the top groups only.

```powershell
MenuOpenLevels = 2
```

## Step 3: Reload and confirm the merge landed

Reload the profile, then read the merged value back.

```powershell
Reload-PowerShellProfile
$global:Configuration.MenuPageSize
$global:Configuration.MenuOpenLevels
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-ConfigSetting -Path 'MenuPageSize' -Default 15
Get-ConfigSetting -Path 'MenuOpenLevels' -Default 1
Resolve-Selection -OptionList @(1..40 | ForEach-Object { "Option $_" })
```

If the value reads back as the base default, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    MenuPageSize   = 0
    MenuOpenLevels = 2
}
```

## Related

- [`Resolve-Selection` in the Helper module reference](../../../modules/helper.md#resolve-selection) - parameters, keys and behaviour
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md)
