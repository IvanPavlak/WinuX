# Copy-LanguageSettingsToSystem

Copies the current user's display language, keyboards and formats to the sign-in screen and to new user accounts.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`SystemLanguageSettings`](../../configuration-reference.md#locale--language) | hashtable of `WelcomeScreen` and `NewUser` booleans | `@{ WelcomeScreen = $true; NewUser = $true }` | What the copy reaches: `WelcomeScreen` the sign-in screen and system accounts, `NewUser` the accounts created afterwards. Both off makes the function do nothing. |
| [`BootstrapConfig.Steps.SystemLanguageSettings`](../../configuration-reference.md#bootstrapconfig) | boolean or per-machine-type hashtable | `$false` (built-in default) | Whether `Bootstrap` runs the copy, after the keyboard, locale and display language steps. |
| [`DefaultKeyboardLayoutSet`](../../configuration-reference.md#keyboard-layouts) | string | empty string | The set the language list is checked against before copying; while the list differs from it, the copy is skipped with a warning. Empty skips the check. |

## Decisions

1. Should Bootstrap copy your language settings to the sign-in screen and new users?
    - Options: `$true` to copy on every Bootstrap, `$false` to leave the sign-in screen alone, or a per-machine-type hashtable such as `@{ Default = $true; Test = $false }`.
    - Default: Off - the sign-in screen keeps whatever Windows set up, often the installation's language and keyboard.
    - More detail: [`BootstrapConfig.Steps.SystemLanguageSettings`](../../configuration-reference.md#bootstrapconfig)
2. Which of the two copies do you want?
    - Options: `WelcomeScreen` (sign-in screen and system accounts) and `NewUser` (accounts created afterwards), each `$true` or `$false`.
    - Default: Both `$true` - once the step is on, both copies happen.
    - More detail: [`SystemLanguageSettings`](../../configuration-reference.md#locale--language)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Turn on `BootstrapConfig.Steps.SystemLanguageSettings`
2. Set `SystemLanguageSettings`
3. Reload and confirm the merge landed

## Step 1: Turn on `BootstrapConfig.Steps.SystemLanguageSettings`

Opt the Bootstrap step in. Hashtables deep-merge, so only this step needs restating.

```powershell
BootstrapConfig = @{
    Steps = @{
        SystemLanguageSettings = $true
    }
}
```

## Step 2: Set `SystemLanguageSettings`

Which copies happen. Restate it only when one of them should be off.

```powershell
SystemLanguageSettings = @{
    WelcomeScreen = $true
    NewUser       = $false
}
```

## Step 3: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.SystemLanguageSettings
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.SystemLanguageSettings
(Resolve-BootstrapSteps).SystemLanguageSettings
Get-LanguageListDrift -Plan (Resolve-LanguageListPlan -LayoutSet $global:Configuration.DefaultKeyboardLayoutSet)
```

The last line prints nothing when the language list matches the default set, which is when the copy runs. After a copy, sign out and look at the keyboard list on the sign-in screen.

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    BootstrapConfig = @{
        Steps = @{
            SystemLanguageSettings = $true
        }
    }
    SystemLanguageSettings = @{
        WelcomeScreen = $true
        NewUser       = $true
    }
    DefaultKeyboardLayoutSet = "German-US"
}
```

## Related

- [`Copy-LanguageSettingsToSystem` in the System module reference](../../../modules/system.md#copy-languagesettingstosystem) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
- [Set-KeyboardLayouts](Set-KeyboardLayouts.md) - the language list the copy checks first
- [`Bootstrap`](../bootstrap/Bootstrap.md) - runs it as the opt-in step `SystemLanguageSettings`
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
