# Request-BootstrapAnswers

Asks every question a Bootstrap run needs before the first long step, so the rest of the run needs nobody at the keyboard.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`BootstrapConfig`](../../configuration-reference.md#bootstrapconfig) | hashtable, 8 keys | hashtable, 8 keys | `PersonalSteps` is read here: a function in it with an `-AskOnly` switch asks its question at the start. `Steps`, resolved by [`Resolve-BootstrapSteps`](Resolve-BootstrapSteps.md), decides which other questions can come up: a step that is off asks nothing. |

## Decisions

1. Should a function of your own ask its question at the start?
    - Options: Give it an `-AskOnly` switch that asks, changes nothing and returns a hashtable of its other parameters, and list it in `PersonalSteps`. Without the switch it still runs, and asks when its turn comes.
    - Default: `PersonalSteps` ships empty, so only the built-in steps ask.
    - More detail: [`BootstrapConfig`](../../configuration-reference.md#bootstrapconfig)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `BootstrapConfig`
2. Reload and confirm the merge landed

## Step 1: Set `BootstrapConfig`

List the function in `PersonalSteps`. `Machine` limits it to a machine type, and then its question is asked only there.

```powershell
BootstrapConfig = @{
    PersonalSteps = @(
        @{ Function = "Install-MyTool"; Machine = "PC/Laptop" }
    )
}
```

## Step 2: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
$global:Configuration.BootstrapConfig.PersonalSteps
```

## Verification

Read-only checks. The second one lists `AskOnly` when the function takes part.

```powershell
$global:Configuration.BootstrapConfig.PersonalSteps
(Get-Command Install-MyTool).Parameters.Keys
```

`Request-BootstrapAnswers -Steps (Resolve-BootstrapSteps)` asks the questions of a run without running anything.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    BootstrapConfig = @{
        PersonalSteps = @(
            @{ Function = "Install-MyTool"; Machine = "PC/Laptop" }
        )
    }
}
```

## Related

- [`Request-BootstrapAnswers` in the Bootstrap module reference](../../../modules/bootstrap.md#request-bootstrapanswers) - parameters, usage and behaviour
- [Bootstrap configuration guides](README.md) - every guide for this module
- [`Invoke-PersonalSteps`](Invoke-PersonalSteps.md) - runs the personal steps with their answers
- [`Configure-WSL`](../system/Configure-WSL.md) - set `DefaultWSLUsername`, or the distribution asks for the account itself in the middle of the run
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
