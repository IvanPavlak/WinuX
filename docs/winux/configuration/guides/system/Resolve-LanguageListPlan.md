# Resolve-LanguageListPlan

Resolves a keyboard layout set into the Windows language list it stands for, without changing anything.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`KeyboardLayoutSets`](../../configuration-reference.md#keyboard-layouts) | ordered list of sets (one single-key hashtable each, set name to array of layout names), optionally in [groups](../../configuration-reference.md#menu-groups) | `@()` (empty) | The set named by `-LayoutSet`. Its layouts, in order, decide the languages of the list, their order and the default keyboard. |
| [`KeyboardLayouts`](../../configuration-reference.md#keyboard-layouts) | hashtable of friendly name to 8-digit keyboard layout id (KLID) | `@{}` (empty) | The id of each layout of the set. The language is the id's low word, its last four digits. |

## Decisions

1. Which keyboard layouts do you use?
    - Options: Friendly name to the 8-digit keyboard layout id (KLID), e.g. `US = "00000409"`, `German = "00000407"`. The language is the id's last four digits, so `00010407` is a German layout too.
    - Default: Empty - every set fails to resolve and nothing is planned.
    - More detail: [`KeyboardLayouts`](../../configuration-reference.md#keyboard-layouts)
2. Which layout combinations do you want to switch between?
    - Options: One `@{ SetName = @(...) }` entry per set, each an ordered array of `KeyboardLayouts` keys. The first layout is the default keyboard and its language comes first; a later layout of an earlier language joins that language's position.
    - Default: Empty - nothing to resolve.
    - More detail: [`KeyboardLayoutSets`](../../configuration-reference.md#keyboard-layouts)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `KeyboardLayouts`
2. Set `KeyboardLayoutSets`
3. Reload and confirm the merge landed

## Step 1: Set `KeyboardLayouts`

The individual keyboard layouts the sets name.

```powershell
KeyboardLayouts = @{
    German = "00000407"
    US     = "00000409"
}
```

## Step 2: Set `KeyboardLayoutSets`

The sets, each an ordered list of `KeyboardLayouts` keys.

```powershell
KeyboardLayoutSets = @(
    @{ "German-US" = @("German", "US") }
)
```

## Step 3: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.KeyboardLayoutSets
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
Resolve-LanguageListPlan -LayoutSet "German-US"
Get-LanguageListDrift -Plan (Resolve-LanguageListPlan -LayoutSet "German-US")
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    KeyboardLayouts = @{
        German = "00000407"
        US     = "00000409"
    }
    KeyboardLayoutSets = @(
        @{ "German-US" = @("German", "US") }
    )
}
```

## Related

- [`Resolve-LanguageListPlan` in the System module reference](../../../modules/system.md#resolve-languagelistplan) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
- [Set-KeyboardLayouts](Set-KeyboardLayouts.md) - applies the plan
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
