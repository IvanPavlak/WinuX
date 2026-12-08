# Confirm-ExternalTool

Makes sure the external tools a command needs are installed. A missing tool the catalog knows is offered for install with one Yes/No question; on Yes it is installed and the command carries on. Otherwise the calling command stops right there (`-PassThru` returns `$true` or `$false` instead). The mode and the catalog are the `ExternalTools` section, read through `Get-ExternalToolSettings` and `Resolve-ExternalToolPackage`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`ExternalTools.Mode`](../../configuration-reference.md#external-tools) | string | `"Ask"` | `"Ask"` offers to install a missing tool (Enter means No). `"Never"` never offers: a missing tool is reported with its install command. Anything else throws. |
| [`ExternalTools.Tools`](../../configuration-reference.md#external-tools) | hashtable | one entry per external tool the repository calls, for example `'yt-dlp' = @{ WinGet = 'yt-dlp.yt-dlp' }` | The catalog: the executable name of a tool, and its package id in each package manager that has one (`WinGet`, `Scoop`, `Chocolatey`), plus an optional `Hint`. |
| [`PackageManagers`](../../configuration-reference.md#packagemanagers) | string[] | `@("WinGet")` | The order in which the package managers are tried for a tool. The first one that has an id in the tool's entry and is installed on the machine installs it. A manager that is not listed never installs a tool. |

## Decisions

1. Should a command offer to install a tool it needs and cannot find?
    - Options: `"Ask"` (one Yes/No question, Enter means No) or `"Never"` (report the tool and its install command, install nothing).
    - Default: `"Ask"`.
    - More detail: [`ExternalTools`](../../configuration-reference.md#external-tools)
2. Which package installs each tool on this machine?
    - Options: Per tool, a package id for `WinGet`, `Scoop` and/or `Chocolatey`. The manager used is the first one in `PackageManagers` that has an id and is installed.
    - Default: every external tool the repository calls, each from WinGet (for example `yt-dlp` as `yt-dlp.yt-dlp`); `dotnet-ef` carries a hint instead of an id.
    - More detail: [`ExternalTools`](../../configuration-reference.md#external-tools)
3. Does a tool need more than one command to install?
    - Options: A `Hint` on its entry replaces the install command shown when it is missing. An entry with a `Hint` and no id is reported, never offered.
    - Default: None - the hint is the install command of the resolved package manager.
    - More detail: [`ExternalTools`](../../configuration-reference.md#external-tools)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Choose the mode
2. Add or change a catalog entry
3. Reload and confirm the merge landed

## Step 1: Choose the mode

`Mode` is `"Ask"` or `"Never"`, compared case-insensitively. Any other value makes `Get-ExternalToolSettings` throw, and a command that is missing a tool then stops without installing anything.

```powershell
ExternalTools = @{
    Mode = "Never"
}
```

## Step 2: Add or change a catalog entry

`Tools` is a hashtable keyed by the executable name. Each entry is a hashtable too, so adding a `Scoop` id to a shipped entry keeps its `WinGet` id. A package manager only installs a tool when it is also named in `PackageManagers`.

```powershell
ExternalTools = @{
    Tools = @{
        'yt-dlp' = @{ Scoop = 'yt-dlp' }
        'mytool' = @{ Hint = 'see https://example.com/mytool' }
    }
}
```

## Step 3: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-ExternalToolSettings
Resolve-ExternalToolPackage -Name yt-dlp
```

## Verification

Read-only checks. None of these change anything or install anything.

```powershell
Get-ExternalToolSettings
(Get-ExternalToolSettings).Tools.Keys
Resolve-ExternalToolPackage -Name yt-dlp
Test-ExternalTool -Name yt-dlp
```

`Resolve-ExternalToolPackage` shows the package manager and id a missing tool would be installed with (`CanInstall`), and the hint a refusal would print. `CanInstall` is `$false` when the tool has no entry, when no manager of `PackageManagers` has an id for it, or when that manager is not installed. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PackageManagers = @("WinGet", "Scoop")
    ExternalTools   = @{
        Mode  = "Ask"
        Tools = @{
            'yt-dlp' = @{ WinGet = 'yt-dlp.yt-dlp'; Scoop = 'yt-dlp' }
            'mytool' = @{ Hint = 'see https://example.com/mytool' }
        }
    }
}
```

## Related

- [`Confirm-ExternalTool` in the Application module reference](../../../modules/application.md#confirm-externaltool) - parameters, usage and behaviour
- [`Get-ExternalToolSettings` configuration guide](Get-ExternalToolSettings.md) - how the section is read
- [`Resolve-ExternalToolPackage` configuration guide](Resolve-ExternalToolPackage.md) - which package a tool resolves to
- [Application configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#external-tools) - every key, section by section
