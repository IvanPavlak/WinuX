# NpmRunBuild

Builds an npm UI into its deployment package - `Publish-Project -Part Ui`. Alias: `nrb`. It writes `{Profile}-ui.zip` into `{Desktop}\{Profile}-package` by default, keeping the API zip already there.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

`NpmRunBuild` reads the keys of [Publish-Project](Publish-Project.md) that concern the UI part. The API keys (`ApiName`, `ApiKeep`, `ApiPrune`, `ApiMarker`) and the `PruneAppSettings` step are not used.

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PublishProject.Projects`](../../configuration-reference.md#publish-project) | ordered list of `@{ <Name> = @{ <overrides> } }` | `@( @{ ExampleProject = @{} } )` | Per-project overrides of the defaults below, and an optional `BasePath`. |
| [`PublishProject.Defaults.OutputRoot`, `PackageFolder`](../../configuration-reference.md#publish-project) | strings (tokens) | `"{Desktop}"`, `"{Profile}-package"` | Where the package folder goes. |
| [`PublishProject.Defaults.Archive`, `UiName`](../../configuration-reference.md#publish-project) | boolean; string (tokens) | `$true`, `"{Profile}-ui"` | A zip or a folder, and its name; an empty `UiName` writes the UI straight into the package folder. |
| [`PublishProject.Defaults.ZipLayout`, `ZipRoot`, `NameTransform`, `DateFormat`](../../configuration-reference.md#publish-project) | strings | `"Flat"`, `"{Profile}-{Part}"`, `"None"`, `"yyyy_MM_dd"` | Zip shape, how `{Profile}` is written in names, and `{Date}`. |
| [`PublishProject.Defaults.UiInstall`, `UiBuild`](../../configuration-reference.md#publish-project) | command; template or per-profile table | `"npm ci"`, `"npm run build -- --mode {Profile}"` | The install (once per run) and the build command. In a `Ui` run `{Environment}` is the profile name. |
| [`PublishProject.Defaults.UiOutput`, `UiMarker`](../../configuration-reference.md#publish-project) | folder; file name | `"dist"`, `"index.html"` | The build output and the file it must hold. |
| [`PublishProject.Defaults.UiRequire`](../../configuration-reference.md#publish-project) | array of path templates | `@()` (empty) | Files the build needs, relative to the UI folder (`{Profile}`, `{Environment}`, `{Project}`, `{Date}` allowed). A profile with a missing file fails before anything builds. |
| [`PublishProject.Defaults.UiProfiles`, `UiExclude`](../../configuration-reference.md#publish-project) | arrays | `@("env\.env.*", ".env.*")`, `@("e2e", "docs")` | The env files that name profiles, and the folders discovery skips. |
| [`PublishProject.Steps`](../../configuration-reference.md#publish-project) | hashtable | `InstallDependencies = $true; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask"` | The optional steps. |
| [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable | `Self` and `ExampleProject` | The `Ui` folder of a named project. |
| [`ProjectTerminals`](../../configuration-reference.md#project-terminals) | array, optionally in [groups](../../configuration-reference.md#menu-groups) | array of 3 | Fallback to find a project's paths node by `Name`. |
| [`Universal.Desktop`](../../configuration-reference.md#universal-paths) | path or `$null` | `$null` | The value of `{Desktop}`. |

## Decisions

1. How does this UI build for a profile?
    - Options: Env files (`env\.env.<Profile>` with `npm run build -- --mode {Profile}`), one script per environment (`UiBuild = "npm run build:{Profile}"` in the project's entry), or a per-profile table `@{ Default = "..."; "my-client-prod" = "npm run build:prod" }`.
    - Default: `--mode {Profile}` for a UI with env files; `build:<Profile>`, the only `build*` script or a menu for a UI without.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
2. Where does the build write, and what must it hold?
    - Options: `UiOutput` (relative to the UI folder, or absolute) and `UiMarker`.
    - Default: `dist` holding `index.html`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
3. Should the dependencies be installed before the build?
    - Options: `InstallDependencies` as `$true`, `$false` or a per-machine-type hashtable; `UiInstall` for the command.
    - Default: On, `npm ci` (`npm install` without a lockfile).
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `PublishProject` for the UI
2. Reload and confirm the merge landed

## Step 1: Set `PublishProject` for the UI

Give the project a `Ui` path (see [Publish-Project](Publish-Project.md#step-1-point-the-project-at-its-api-and-ui-folders)) and, when the UI has one build script per environment, its `UiBuild`:

```powershell
PublishProject = @{
    Projects = @(
        @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}"; UiOutput = "build" } }
    )
}
```

## Step 2: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-PublishProjectSettings -Project "MyOtherApp"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-PublishProjectSettings -Project "MyOtherApp"
Get-PublishUiProfiles -UiPath (Resolve-PublishProjectPaths -Project "MyOtherApp").Ui
Get-NpmBuildScripts -Path (Resolve-PublishProjectPaths -Project "MyOtherApp").Ui
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PathTemplates  = @{
        Projects = @{
            MyOtherApp = @{ Ui = "{Dev}\MyOtherApp\Web" }
        }
    }
    PublishProject = @{
        Defaults = @{ UiInstall = "npm ci"; UiExclude = @("e2e", "docs", "storybook") }
        Steps    = @{ InstallDependencies = @{ Laptop = $false; Default = $true }; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask" }
        Projects = @(
            @{ MyOtherApp = @{ UiBuild = @{ Default = "npm run build:{Profile}"; "my-client-prod" = "npm run build:prod" }; UiOutput = "build"; UiRequire = @("env\.env.{Profile}.local") } }
        )
    }
}
```

## Related

- [`NpmRunBuild` in the Helper module reference](../../../modules/helper.md#npmrunbuild) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - every key, both parts
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
