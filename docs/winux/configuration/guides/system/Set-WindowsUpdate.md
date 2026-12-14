# Set-WindowsUpdate

Controls when Windows Update installs updates and restarts the machine on its own.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`WindowsUpdate`](../../configuration-reference.md#windows-update) | hashtable of machine type (or `Default`) to update settings | `@{}` (empty) | What `Set-WindowsUpdate -Auto` writes on each machine type: `Mode` (`"Automatic"`, `"Notify"`, `"Scheduled"`, `"Disabled"`), `InstallDay` and `InstallHour` for `Scheduled`, and `ActiveHoursStart` / `ActiveHoursEnd`, the window Windows never restarts in. `Default` is used when the machine type has no entry. A key left out is not managed. Ships empty. |

## Decisions

1. May Windows install updates and restart on its own?
    - Options: `Mode`. `"Automatic"` hands control back to Windows. `"Notify"` lets Windows check and tell you updates are waiting, and nothing downloads, installs or restarts until you start it: the choice for a machine you reach remotely or leave running. `"Scheduled"` installs on a day and hour you pick (`InstallDay` = `"Everyday"` or `"Sunday"` ... `"Saturday"`, `InstallHour` = `0`-`23`), for a machine that may restart while nobody uses it. `"Disabled"` turns automatic updates off entirely, so you only learn about updates by checking yourself.
    - Default: Empty - `Set-WindowsUpdate -Auto` warns and changes nothing, and Windows installs and restarts as it likes.
    - More detail: [`WindowsUpdate`](../../configuration-reference.md#windows-update)
2. Which hours must never see a restart?
    - Options: `ActiveHoursStart` and `ActiveHoursEnd`, both or neither, a window of 1 to 18 hours that may wrap past midnight (`20` to `8` is 12 hours). They work with any mode. Without them, `Automatic` also removes an active hours policy, and every other mode leaves the active hours as they are.
    - Default: Not managed - Windows uses its own active hours.
    - More detail: [`WindowsUpdate`](../../configuration-reference.md#windows-update)
3. One setting for every machine, or per machine type?
    - Options: A `Default` entry covers every machine type that has no entry of its own. A machine-type entry that is present replaces `Default` as a whole, even when one of its values is invalid, so a typo never silently applies `Default`.
    - Default: Neither - nothing is managed.

`Notify` stops Windows from installing on its own, not from restarting after an install: an update you start, or one that was already waiting for a restart when the policy was applied, still restarts the machine outside active hours. Restart right after installing, before you leave the machine.

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `WindowsUpdate`
2. Reload, confirm the merge landed and apply

## Step 1: Set `WindowsUpdate`

The update settings `Set-WindowsUpdate -Auto` applies on each machine type. Ships empty.

```powershell
WindowsUpdate = @{
    Default = @{ Mode = "Notify" }
}
```

## Step 2: Reload, confirm the merge landed and apply

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it. Bootstrap runs `Set-WindowsUpdate -Auto` as its `WindowsUpdate` step; to apply it now, run it from an elevated shell.

```powershell
Reload-PowerShellProfile
$global:Configuration.WindowsUpdate
Set-WindowsUpdate -Auto
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.WindowsUpdate
Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -ErrorAction SilentlyContinue | Select-Object NoAutoUpdate, AUOptions, ScheduledInstallDay, ScheduledInstallTime
Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -ErrorAction SilentlyContinue | Select-Object SetActiveHours, ActiveHoursStart, ActiveHoursEnd
# What Windows Update itself reads: 2 = notify, 4 = scheduled, 1 = disabled
(New-Object -ComObject Microsoft.Update.AutoUpdate).Settings.NotificationLevel
# Whether an update is already waiting for a restart
Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"
```

Once the policy is in place, Settings > Windows Update shows "Some settings are managed by your organization"; that banner is the policy working. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level. An MDM Update policy (a machine managed by Intune or similar) wins over these values, and a script that clears `HKLM:\SOFTWARE\Policies` removes them until the next `Set-WindowsUpdate -Auto`.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    WindowsUpdate = @{
        Default = @{ Mode = "Notify" }
        Machine = @{
            Mode             = "Scheduled"
            InstallDay       = "Sunday"
            InstallHour      = 3
            ActiveHoursStart = 7
            ActiveHoursEnd   = 23
        }
    }
}
```

## Related

- [`Set-WindowsUpdate` in the System module reference](../../../modules/system.md#set-windowsupdate) - parameters, usage and behaviour
- [Set-AutoLock](Set-AutoLock.md) - whether the machine locks or asks for sign-in on its own
- [Set-PowerPlan](Set-PowerPlan.md) - sleep, hibernate and display timeouts
- [System configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
