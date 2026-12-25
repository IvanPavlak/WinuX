# Set-Locale

Sets the user culture, home location and optional date and time formats (the system locale itself is not changed).

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`DefaultLocale`](../../configuration-reference.md#locale--language) | string | empty string | The `Locales` name that pressing Enter selects in the menu `Set-Locale` shows when called with no argument, and the one `Bootstrap` passes as `-Locale`. Ships empty, so Enter selects nothing usable - pick from the menu or pass `-Locale`. |
| [`Locales`](../../configuration-reference.md#locale--language) | ordered list of locales (one single-key hashtable each, name to `@{ Code; GeoId; Formats }`), optionally in [groups](../../configuration-reference.md#menu-groups) | `@()` (empty) | The locales `Set-Locale` can apply: `Code` is the culture name passed to `Set-Culture`, `GeoId` the home location passed to `Set-WinHomeLocation`. Empty makes `Set-Locale` warn and no-op. |
| [`Locales.<Name>.Formats`](../../configuration-reference.md#locale--language) | optional hashtable of `ShortDate`, `LongDate`, `ShortTime`, `LongTime` patterns | absent | Date and time patterns written over the culture's own, to `sShortDate`, `sLongDate`, `sShortTime` and `sTimeFormat` under `HKCU:\Control Panel\International`. A key left out keeps the culture's pattern. |

## Decisions

1. Which locale should be the default?
    - Options: A locale name from your `Locales` list.
    - Default: Empty - the menu has no Enter default, so a locale must be picked or passed with `-Locale`.
    - More detail: [`DefaultLocale`](../../configuration-reference.md#locale--language)
2. Which locales should be available?
    - Options: One `@{ Name = @{ Code = "<culture>"; GeoId = <id> } }` entry per locale, e.g. `@{ "English (US)" = @{ Code = "en-US"; GeoId = 244 } }`. The menu lists them in the order written.
    - Default: Empty - `Set-Locale` no-ops.
    - More detail: [`Locales`](../../configuration-reference.md#locale--language)
3. Should any date or time pattern differ from the culture's own?
    - Options: A `Formats = @{ ... }` block on the locale with any of `ShortDate`, `LongDate`, `ShortTime`, `LongTime`, using .NET date and time pattern letters, e.g. `ShortDate = "dd.MM.yyyy"` for leading zeros, `LongTime = "HH:mm:ss"` for a 24-hour clock. Patterns are case-sensitive (`MM` is the month, `mm` the minute).
    - Default: No block - the culture's own patterns stay.
    - More detail: [`Locales`](../../configuration-reference.md#locale--language)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `DefaultLocale`
2. Set `Locales`
3. Add `Formats` to a locale
4. Reload and confirm the merge landed

## Step 1: Set `DefaultLocale`

The `Locales` name that pressing Enter selects in the menu `Set-Locale` shows when called with no argument.

```powershell
DefaultLocale = "English (US)"
```

## Step 2: Set `Locales`

The locales `Set-Locale` can apply, each a culture `Code` and a home-location `GeoId`.

```powershell
Locales = @(
    @{ "English (US)" = @{ Code = "en-US"; GeoId = 244 } }
)
```

## Step 3: Add `Formats` to a locale

Optional. Only the keys present are written, after the culture (which resets them), and they are checked again on every run.

```powershell
Locales = @(
    @{ "German" = @{ Code = "de-DE"; GeoId = 94; Formats = @{ ShortDate = "dd.MM.yyyy"; LongTime = "HH:mm:ss" } } }
)
```

## Step 4: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.DefaultLocale
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.DefaultLocale
$global:Configuration.Locales
Display-SystemLanguageSettings
Get-Culture
Get-WinHomeLocation
Get-ItemProperty "HKCU:\Control Panel\International" | Select-Object sShortDate, sLongDate, sShortTime, sTimeFormat
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    DefaultLocale = "German"
    Locales = @(
        @{ "German" = @{ Code = "de-DE"; GeoId = 94; Formats = @{ ShortDate = "dd.MM.yyyy"; LongTime = "HH:mm:ss" } } }
        @{ "English (US)" = @{ Code = "en-US"; GeoId = 244 } }
    )
}
```

## Related

- [`Set-Locale` in the System module reference](../../../modules/system.md#set-locale) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
- [Add Symbolic Link](add-symbolic-link.md) - link shapes, placeholders and the WSL cases
- [`Bootstrap`](../bootstrap/Bootstrap.md) - reads the same configuration
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
