# Resolve-PublishProjectSteps

Resolves which optional `Publish-Project` steps run - `InstallDependencies`, `PruneAppSettings`, `UiRequire` and `VerifyMarkers` through `Resolve-Steps` like `RunProject.Steps`, and the tri-state `OpenFolder`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PublishProject.Steps`](../../configuration-reference.md#publish-project) | hashtable of step name to a boolean (`OpenFolder` also `"Ask"`), or a per-machine-type hashtable with a `Default` | `@{ InstallDependencies = $true; PruneAppSettings = $true; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask" }` | Which steps run when `-Skip` / `-Include` do not decide. `-Skip` beats `-Include` beats this key beats the built-in default. |

## Decisions

1. Should the UI dependencies be installed before the first UI build?
    - Options: `InstallDependencies = $true`, `$false` or a per-machine-type hashtable.
    - Default: On.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
2. Should the API's appsettings be pruned, and every output checked for its marker?
    - Options: `PruneAppSettings` and `VerifyMarkers` as `$true`, `$false` or a per-machine-type hashtable.
    - Default: Both on. Pruning is the only filter of settings files: with it off everything published is packaged.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
3. Should the files the UI build needs (`UiRequire`) be checked before anything builds?
    - Options: `UiRequire = $true`, `$false` or a per-machine-type hashtable.
    - Default: On. It does nothing while the `UiRequire` setting is empty.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
4. Should the package folder be opened after a run?
    - Options: `OpenFolder = "Ask"` (Yes/No prompt), `$true`, `$false`, or a per-machine-type hashtable of those.
    - Default: `Ask`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `PublishProject.Steps`
2. Reload and confirm the merge landed

## Step 1: Set `PublishProject.Steps`

`Steps` deep-merges per key, so only the steps you change need restating.

```powershell
PublishProject = @{
    Steps = @{
        InstallDependencies = @{ Laptop = $false; Default = $true }
        OpenFolder          = $false
    }
}
```

## Step 2: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
$global:Configuration.PublishProject.Steps
```

## Verification

Read-only checks. None of these change anything.

```powershell
Resolve-PublishProjectSteps
Resolve-PublishProjectSteps -Skip InstallDependencies, UiRequire -Include OpenFolder
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PublishProject = @{
        Steps = @{
            InstallDependencies = @{ Laptop = $false; Default = $true }
            PruneAppSettings    = $true
            UiRequire           = $true
            VerifyMarkers       = $true
            OpenFolder          = @{ Work = $false; Default = "Ask" }
        }
    }
}
```

## Related

- [`Resolve-PublishProjectSteps` in the Helper module reference](../../../modules/helper.md#resolve-publishprojectsteps) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - what each step does in a run
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
