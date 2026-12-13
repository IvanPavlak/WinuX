# Set-AutoLock

Controls whether Windows locks the machine or asks for sign-in on its own.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`AutoLock`](../../configuration-reference.md#automatic-lock) | hashtable of machine type to lock settings | `@{}` (empty) | What `Set-AutoLock -Auto` changes on each machine type: `RequireSignInPluggedIn` / `RequireSignInOnBattery` (sign-in after waking from sleep), `ScreenSaver`, `ScreenSaverLock` (sign-in screen on resume from the screen saver) and `DynamicLock`, each `$true` / `$false`, plus `InactivityLockSeconds` (machine inactivity limit, `0` = off). A key left out is not managed. Ships empty. |

## Decisions

1. Should a machine type ever lock or ask for sign-in on its own?
    - Options: `AutoLock` per machine type. A machine that must stay signed in (it is used unattended, or as a shared screen) sets all six keys off: both `RequireSignIn*` `$false`, `ScreenSaver` and `ScreenSaverLock` `$false`, `InactivityLockSeconds = 0`, `DynamicLock = $false`. Set only the keys you want to change; the rest keep whatever Windows has.
    - Default: Empty - `Set-AutoLock -Auto` warns and changes nothing.
    - More detail: [`AutoLock`](../../configuration-reference.md#automatic-lock)

Sleep and the lid are separate: a machine that must never lock usually also sets [`PowerTimeouts`](Set-PowerPlan.md) and [`PowerButtonActions`](Set-PowerButtonActions.md) so it never sleeps either.

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `AutoLock`
2. Reload, confirm the merge landed and apply

## Step 1: Set `AutoLock`

The lock settings `Set-AutoLock -Auto` applies on each machine type. Ships empty.

```powershell
AutoLock = @{
    Machine = @{
        RequireSignInPluggedIn = $false
        RequireSignInOnBattery = $false
        ScreenSaver            = $false
        ScreenSaverLock        = $false
        InactivityLockSeconds  = 0
        DynamicLock            = $false
    }
}
```

## Step 2: Reload, confirm the merge landed and apply

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it. Bootstrap runs `Set-AutoLock -Auto` as its `AutoLock` step; to apply it now, run it from an elevated shell.

```powershell
Reload-PowerShellProfile
$global:Configuration.AutoLock
Set-AutoLock -Auto
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.AutoLock
powercfg /query SCHEME_CURRENT SUB_NONE CONSOLELOCK
Get-ItemProperty "HKCU:\Control Panel\Desktop" | Select-Object ScreenSaveActive, ScreenSaverIsSecure, DelayLockInterval
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" -Name InactivityTimeoutSecs -ErrorAction SilentlyContinue
Get-ItemProperty "HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Winlogon" -Name EnableGoodbye -ErrorAction SilentlyContinue
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level. A Group Policy that enforces a screen saver or an inactivity lock still wins over these values.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    AutoLock = @{
        Machine = @{
            RequireSignInPluggedIn = $false
            RequireSignInOnBattery = $false
            ScreenSaver            = $false
            ScreenSaverLock        = $false
            InactivityLockSeconds  = 0
            DynamicLock            = $false
        }
    }
}
```

## Related

- [`Set-AutoLock` in the System module reference](../../../modules/system.md#set-autolock) - parameters, usage and behaviour
- [Set-PowerPlan](Set-PowerPlan.md) - sleep, hibernate and display timeouts
- [Set-PowerButtonActions](Set-PowerButtonActions.md) - power button and lid actions
- [System configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
