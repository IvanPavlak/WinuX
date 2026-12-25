# DotnetPublish

Publishes a .NET API into its deployment package - `Publish-Project -Part Api`. Alias: `dnp`. It writes `{Profile}-api.zip` into `{Desktop}\{Profile}-package` by default; the folder layout it wrote before 3.6.0 is one project entry away.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

`DotnetPublish` reads the keys of [Publish-Project](Publish-Project.md) that concern the API part. The UI keys (`UiName`, `UiInstall`, `UiBuild`, `UiOutput`, `UiMarker`, `UiProfiles`, `UiExclude`, `UiRequire`) and the `InstallDependencies` and `UiRequire` steps are not used.

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PublishProject.Projects`](../../configuration-reference.md#publish-project) | ordered list of `@{ <Name> = @{ <overrides> } }` | `@( @{ ExampleProject = @{} } )` | Per-project overrides of the defaults below, and an optional `BasePath`. |
| [`PublishProject.Defaults.OutputRoot`, `PackageFolder`](../../configuration-reference.md#publish-project) | strings (tokens) | `"{Desktop}"`, `"{Profile}-package"` | Where the package folder goes. |
| [`PublishProject.Defaults.Archive`, `ApiName`](../../configuration-reference.md#publish-project) | boolean; string (tokens) | `$true`, `"{Profile}-api"` | A zip or a folder, and its name; an empty `ApiName` writes the API straight into the package folder. |
| [`PublishProject.Defaults.ZipLayout`, `ZipRoot`, `NameTransform`, `DateFormat`](../../configuration-reference.md#publish-project) | strings | `"Flat"`, `"{Profile}-{Part}"`, `"None"`, `"yyyy_MM_dd"` | Zip shape, how `{Profile}` is written in names, and `{Date}`. |
| [`PublishProject.Defaults.ApiKeep`, `ApiPrune`, `ApiMarker`](../../configuration-reference.md#publish-project) | globs; file name | `@("appsettings.json", "appsettings.{Environment}.json")`, `@("appsettings*.json")`, `"web.config"` | What is pruned from and required in the published output. |
| [`PublishProject.Steps`](../../configuration-reference.md#publish-project) | hashtable | `PruneAppSettings = $true; VerifyMarkers = $true; OpenFolder = "Ask"` | The optional steps. |
| [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable | `Self` and `ExampleProject` | The `Api` (else `Backend`) folder of a named project. |
| [`ProjectTerminals`](../../configuration-reference.md#project-terminals) | array, optionally in [groups](../../configuration-reference.md#menu-groups) | array of 3 | Fallback to find a project's paths node by `Name`. |
| [`Universal.Desktop`](../../configuration-reference.md#universal-paths) | path or `$null` | `$null` | The value of `{Desktop}`. |

## Decisions

1. Should `dnp` keep the package layout, or write the dated Desktop folder it wrote before 3.6.0?
    - Options: The package layout (no change), or per project `Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = ""`.
    - Default: The package layout, `{Desktop}\{Profile}-package\{Profile}-api.zip`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
2. Should the published appsettings be pruned and the output checked?
    - Options: `PruneAppSettings` and `VerifyMarkers` as `$true`, `$false` or a per-machine-type hashtable; `ApiKeep`, `ApiPrune` and `ApiMarker` to change what they do.
    - Default: Both on. Pruning is the only filter of settings files: with `PruneAppSettings` off everything published is packaged.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
3. Should the output folder be opened afterwards?
    - Options: `OpenFolder = "Ask"`, `$true` or `$false`.
    - Default: `Ask`, the Yes/No prompt `dnp` always showed.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `PublishProject` for the API
2. Reload and confirm the merge landed

## Step 1: Set `PublishProject` for the API

Name the project in `PublishProject.Projects` and give it an `Api` path (see [Publish-Project](Publish-Project.md#step-1-point-the-project-at-its-api-and-ui-folders)). This entry restores the previous folder layout for one project:

```powershell
PublishProject = @{
    Projects = @(
        @{ MyProject = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }
    )
}
```

## Step 2: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-PublishProjectSettings -Project "MyProject"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-PublishProjectSettings -Project "MyProject"
Resolve-PublishProjectPaths -Project "MyProject"
Resolve-PublishProjectSteps
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PathTemplates  = @{
        Projects = @{
            MyProject = @{ Api = "{Dev}\MyProject\src\Api" }
        }
    }
    PublishProject = @{
        Defaults = @{ ApiKeep = @("appsettings.json", "appsettings.{Environment}.json"); ApiPrune = @("appsettings*.json") }
        Steps    = @{ PruneAppSettings = $true; VerifyMarkers = $true; OpenFolder = $false }
        Projects = @(
            @{ MyProject = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }
        )
    }
}
```

## Related

- [`DotnetPublish` in the Helper module reference](../../../modules/helper.md#dotnetpublish) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - every key, both parts
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
