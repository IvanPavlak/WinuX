# Show-ManualApps

Names the apps no package manager carries that are missing on this machine, each with its link, so a clean install does not forget them.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`ManualApps`](../../configuration-reference.md#manual-apps) | array of hashtables | `@()` (empty) | The apps to install by hand. Each entry: `Name` and `Url` (required), `InstalledName` or `DetectionPath`, `Machine`. |
| [`BasePaths`](../../configuration-reference.md#base-paths-per-machine-type) | hashtable | per machine type | Resolves `{User}` and `{Dev}` in `DetectionPath`. |
| [`ValidMachineTypes`](../../configuration-reference.md#valid-machine-types) | array | shipped types | The tokens a `Machine` scope may name ([`Test-MachineTypeScope`](../bootstrap/Test-MachineTypeScope.md)). |

`Bootstrap` calls this function at the end of every run. There is no step toggle: with the list empty it prints nothing.

## Decisions

1. Which apps do you install by hand, on which machines?
    - Options: One `ManualApps` entry per app with its `Name` and `Url`, and `Machine` to keep it to some machine types. An app that WinGet, Scoop or Chocolatey carries belongs in [their lists](../../../reference/software-list.md) instead, where Bootstrap installs it.
    - Default: None. The base list is empty.
    - More detail: [`ManualApps`](../../configuration-reference.md#manual-apps)
2. How is each app recognized as installed?
    - Options: By the name Windows lists it under in Settings > Apps > Installed apps: `InstalledName` is a wildcard pattern for it (`"MyVpn*"`), which also covers a name that carries a version. For an app that is not registered there (a portable one), one from the Microsoft Store or one installed for another user, `DetectionPath` names a file or folder instead. An entry has one or the other, not both.
    - Default: The registered name has to be exactly `Name`.
    - More detail: [`ManualApps`](../../configuration-reference.md#manual-apps)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

`ManualApps` is an array, so your local file holds the complete list.

## Steps Overview

1. Set `ManualApps`
2. Reload and check the list

## Step 1: Set `ManualApps`

On a machine that has the app, read the name it is registered under:

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object DisplayName -like '*MyVpn*' | Select-Object DisplayName
```

```powershell
ManualApps = @(
    @{ Name = "MyVpn"; Url = "https://example.com/download"; InstalledName = "MyVpn*"; Machine = "PC/Laptop" }
    @{ Name = "MyTool"; Url = "https://example.com/tool"; DetectionPath = "{User}\Tools\MyTool\MyTool.exe" }
)
```

## Step 2: Reload and check the list

An installed app that shows up as missing has another registered name: correct its `InstalledName`.

```powershell
Reload-PowerShellProfile
Show-ManualApps -All
```

## Verification

Read-only checks. None of these change anything.

```powershell
# The apps still to be installed by hand; prints nothing when there are none
Show-ManualApps

# Every listed app of this machine
Show-ManualApps -All
```

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    ManualApps = @(
        @{ Name = "MyVpn"; Url = "https://example.com/download"; InstalledName = "MyVpn*"; Machine = "PC/Laptop" }
        @{ Name = "MyTool"; Url = "https://example.com/tool"; DetectionPath = "{User}\Tools\MyTool\MyTool.exe" }
    )
}
```

## Related

- [`Show-ManualApps` in the Application module reference](../../../modules/application.md#show-manualapps) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Install-WingetApps`](Install-WingetApps.md), [`Install-ScoopApps`](Install-ScoopApps.md), [`Install-ChocolateyApps`](Install-ChocolateyApps.md) - the apps Bootstrap installs by itself
- [`Bootstrap`](../bootstrap/Bootstrap.md) - calls this function at the end of a run
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
