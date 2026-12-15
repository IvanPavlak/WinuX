# Set-DisplayLanguage

Sets the Windows display language through the display language override, installing its language pack when it is missing.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`DefaultDisplayLanguage`](../../configuration-reference.md#locale--language) | string | empty string | The `DisplayLanguages` key that pressing Enter selects in the menu `Set-DisplayLanguage` shows when called with no argument, and the one `Bootstrap` passes as `-Language`. Ships empty, so Enter selects nothing usable - pick from the menu or pass `-Language`. |
| [`DisplayLanguages`](../../configuration-reference.md#locale--language) | hashtable of friendly name to language tag | `@{}` (empty) | The display languages `Set-DisplayLanguage` can install and select. A tag whose language pack is missing is installed with `Install-Language`, which needs administrator privileges and can take a while. |
| [`DefaultKeyboardLayoutSet`](../../configuration-reference.md#keyboard-layouts) | string | empty string | Only read for a warning: when the display language is not a language of this set, Windows may add it to the language list and `Set-KeyboardLayouts` removes it again. Set it on the [Set-KeyboardLayouts](Set-KeyboardLayouts.md) page. |

## Decisions

1. Which Windows display language should be the default?
    - Options: A key from your `DisplayLanguages` map.
    - Default: Empty - the menu has no Enter default, so a language must be picked or passed with `-Language`.
    - More detail: [`DefaultDisplayLanguage`](../../configuration-reference.md#locale--language)
2. Which display languages should be available?
    - Options: Friendly name to Windows language tag, e.g. `English = "en-US"`. Keep a layout of the default display language in your default keyboard layout set, so the language list never has to change for it.
    - Default: Empty - `Set-DisplayLanguage` reports that nothing is configured and returns.
    - More detail: [`DisplayLanguages`](../../configuration-reference.md#locale--language)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `DefaultDisplayLanguage`
2. Set `DisplayLanguages`
3. Reload and confirm the merge landed

## Step 1: Set `DefaultDisplayLanguage`

The `DisplayLanguages` key that pressing Enter selects in the menu `Set-DisplayLanguage` shows when called with no argument. Ships empty, so Enter selects nothing usable - pick from the menu or pass `-Language`.

```powershell
DefaultDisplayLanguage = "English"
```

## Step 2: Set `DisplayLanguages`

The display languages `Set-DisplayLanguage` can install and select.

```powershell
DisplayLanguages = @{
    English = "en-US"
}
```

## Step 3: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.DefaultDisplayLanguage
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.DefaultDisplayLanguage
$global:Configuration.DisplayLanguages
Display-SystemLanguageSettings
Get-WinUILanguageOverride
Get-InstalledLanguage
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    DefaultDisplayLanguage = "English"
    DisplayLanguages = @{
        English = "en-US"
    }
}
```

## Related

- [`Set-DisplayLanguage` in the System module reference](../../../modules/system.md#set-displaylanguage) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
- [Add Symbolic Link](add-symbolic-link.md) - link shapes, placeholders and the WSL cases
- [`Bootstrap`](../bootstrap/Bootstrap.md) - reads the same configuration
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
