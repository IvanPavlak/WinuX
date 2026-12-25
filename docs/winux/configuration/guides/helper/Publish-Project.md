# Publish-Project

Builds deployment packages of a .NET API and its npm UI, one package folder per profile (default `{Desktop}\{Profile}-package` holding `{Profile}-api.zip` and `{Profile}-ui.zip`). Alias: `pp`. `DotnetPublish` (`-Part Api`) and `NpmRunBuild` (`-Part Ui`) are wrappers over it and read the same keys.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PublishProject.Projects`](../../configuration-reference.md#publish-project) | ordered list of `@{ <Name> = @{ <overrides> } }` | `@( @{ ExampleProject = @{} } )` | The projects `Publish-Project <Name>` knows, each with overrides of any `Defaults` key and an optional `BasePath`. A project missing here still publishes with the defaults when its paths are configured. |
| [`PublishProject.Defaults.OutputRoot`](../../configuration-reference.md#publish-project) | string (tokens) | `"{Desktop}"` | The folder the package folders go into. |
| [`PublishProject.Defaults.PackageFolder`](../../configuration-reference.md#publish-project) | string (tokens) | `"{Profile}-package"` | The package folder name; must stay inside `OutputRoot`, because an `All` run empties it. |
| [`PublishProject.Defaults.Archive`](../../configuration-reference.md#publish-project) | boolean | `$true` | `$true` writes zips, `$false` writes folders. |
| [`PublishProject.Defaults.ApiName`, `UiName`](../../configuration-reference.md#publish-project) | string (tokens), no extension | `"{Profile}-api"`, `"{Profile}-ui"` | The part names inside the package folder; empty writes that part straight into the package folder. `{Version}` is that part's own version (the `<Version>` of the API project file, the `version` of the UI's `package.json`). |
| [`PublishProject.Defaults.ZipLayout`, `ZipRoot`](../../configuration-reference.md#publish-project) | `"Flat"` or `"Wrapped"`; string (tokens) | `"Flat"`, `"{Profile}-{Part}"` | Files at the zip's top level, or under one `ZipRoot` folder. |
| [`PublishProject.Defaults.NameTransform`](../../configuration-reference.md#publish-project) | `"None"`, `"Kebab"` or `"Lower"` | `"None"` | How `{Profile}` is written in names only - never in the profile passed to `dotnet publish` or `--mode`. |
| [`PublishProject.Defaults.DateFormat`](../../configuration-reference.md#publish-project) | .NET date format | `"yyyy_MM_dd"` | The format of `{Date}`. |
| [`PublishProject.Defaults.UiInstall`](../../configuration-reference.md#publish-project) | command | `"npm ci"` | The dependency install, once per run (`npm install` when the UI has no lockfile). Skipped when `node_modules` is newer than `package.json` and the lockfile; an `npm ci` that fails with a system error while `node_modules` exists (a held file, not a lockfile out of sync, which still stops the run) is retried once as `npm install --no-save`. |
| [`PublishProject.Defaults.UiBuild`](../../configuration-reference.md#publish-project) | command template, or `@{ Default = ...; <Profile> = ... }` | `"npm run build -- --mode {Profile}"` | The UI build command (`{Profile}` and `{Environment}` allowed). Set in a project's entry it runs as-is; otherwise the default runs for a UI with env files and a script-per-environment UI gets `build:<Profile>` or a menu of its `build*` scripts. |
| [`PublishProject.Defaults.UiOutput`, `UiMarker`](../../configuration-reference.md#publish-project) | folder; file name | `"dist"`, `"index.html"` | The build output folder and the file it must hold. |
| [`PublishProject.Defaults.UiProfiles`, `UiExclude`](../../configuration-reference.md#publish-project) | arrays | `@("env\.env.*", ".env.*")`, `@("e2e", "docs")` | The env file globs that name UI profiles, and the folders npm discovery skips. |
| [`PublishProject.Defaults.ApiKeep`, `ApiPrune`](../../configuration-reference.md#publish-project) | arrays of globs | `@("appsettings.json", "appsettings.{Environment}.json")`, `@("appsettings*.json")` | The settings files kept and deleted in the API output - the only filter of settings files. `{Environment}` is the `.pubxml` `EnvironmentName`, else the profile name. |
| [`PublishProject.Defaults.ApiMarker`](../../configuration-reference.md#publish-project) | file name | `"web.config"` | The file the API output must hold. |
| [`PublishProject.Defaults.UiRequire`](../../configuration-reference.md#publish-project) | array of path templates | `@()` (empty) | Files the UI build needs, relative to the UI folder (`{Profile}`, `{Environment}`, `{Project}`, `{Date}` allowed). Checked for every selected profile before anything builds; the UI of a profile with a missing file is not built. |
| [`PublishProject.Steps`](../../configuration-reference.md#publish-project) | hashtable | `@{ InstallDependencies = $true; PruneAppSettings = $true; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask" }` | Which optional steps run; each a boolean (`OpenFolder` also `"Ask"`) or a per-machine-type hashtable with a `Default`. |
| [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable of project name to path fields | `Self` and `ExampleProject` | Where a named project's `Api` (else `Backend`) and `Ui` folders are. |
| [`ProjectTerminals`](../../configuration-reference.md#project-terminals) | array of `@{ Name; BasePath; Paths }`, optionally in [groups](../../configuration-reference.md#menu-groups) | array of 3 | The last fallback for finding a project's node: the `BasePath` of the entry with that `Name`. |
| [`Universal.Desktop`](../../configuration-reference.md#universal-paths) | path or `$null` | `$null` (the Desktop shell folder) | The value of `{Desktop}`. |
| [`BasePaths`](../../configuration-reference.md#base-paths-per-machine-type) | hashtable per machine type | per machine type | The values of `{Dev}` and `{User}` in names. |

## Decisions

1. Which projects should `Publish-Project <Name>` know by name, and where are their API and UI?
    - Options: One `PublishProject.Projects` entry per project (an empty `@{}` takes the defaults) plus `Api` and `Ui` folders under `PathTemplates.Projects.<Name>`; set `BasePath = "Projects.MyOrg.MyProject"` in the entry when the paths node has another name. Or no entry at all and run it from inside the repository (filesystem fallback).
    - Default: Only `ExampleProject`; without a name the solution around the current folder and the npm project under that solution's git root are used.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
2. Where should the package folders go and what are they called?
    - Options: `OutputRoot` (any path, tokens allowed) and `PackageFolder` (a folder name inside it, tokens allowed).
    - Default: `{Desktop}\{Profile}-package`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
3. Should the parts be zips or folders, and under which names?
    - Options: `Archive = $true` or `$false`; `ApiName` / `UiName` templates without extension, or `""` to write a part straight into the package folder (an `All` run with both empty is refused).
    - Default: Zips named `{Profile}-api.zip` and `{Profile}-ui.zip`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
4. Should the files sit at the top of each zip or under one folder?
    - Options: `ZipLayout = "Flat"`, or `"Wrapped"` with a `ZipRoot` name template.
    - Default: `Flat`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
5. Should profile names be rewritten in file and folder names?
    - Options: `NameTransform = "None"`, `"Kebab"` (`My Client Test` becomes `my-client-test`) or `"Lower"`.
    - Default: `None` - the profile name as-is.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
6. How is the UI built for each profile?
    - Options: A `UiBuild` template in the project's entry (`"npm run build:{Profile}"`), or a per-profile table `@{ Default = "..."; "my-client-prod" = "npm run build:prod" }`.
    - Default: `npm run build -- --mode {Profile}` for a UI with env files; `build:<Profile>`, the only `build*` script or a menu for a UI without.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
7. Where does the UI build write, and how are dependencies installed?
    - Options: `UiOutput` (relative to the UI folder, or absolute), `UiMarker`, `UiInstall`.
    - Default: `dist`, `index.html`, `npm ci`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
8. Which settings files ship with the API?
    - Options: `ApiKeep` / `ApiPrune` globs (`{Environment}` and `{Profile}` allowed) and `ApiMarker`.
    - Default: Build the configuration the profile names in `LastUsedBuildConfiguration` (else `Release`), keep `appsettings.json` and `appsettings.{Environment}.json`, prune every other `appsettings*.json`, require `web.config`. A profile whose `WebPublishMethod` is not `FileSystem` (Web Deploy, FTP, Zip Deploy) is refused: `Publish-Project` builds packages and never sends anything to a server. Pruning is the only filter: with `-Skip PruneAppSettings` everything published is packaged.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
9. Does the UI build need files that are not in the repository?
    - Options: `UiRequire` path templates relative to the UI folder, for example `@("env\.env.{Profile}.local")` for a build that bakes values from an untracked env file.
    - Default: None (`@()`). With files listed, the UI of a profile that lacks one is not built: a `Ui` run fails the profile, an `All` run packages the API only (`Partial`).
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
10. Should the package names carry the version?
    - Options: `{Version}` in `ApiName`, `UiName`, `ZipRoot`, `PackageFolder` or `OutputRoot`, for example `ApiName = "{Profile}-api-{Version}"`.
    - Default: No version in the names. With `{Version}`, the API project file needs a `<Version>` of its own and the UI's `package.json` a `version`, or the profile fails before anything builds.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
11. Which optional steps run by default on this machine?
    - Options: `InstallDependencies`, `PruneAppSettings`, `UiRequire`, `VerifyMarkers` as `$true` / `$false` or a per-machine-type hashtable; `OpenFolder` as `"Ask"`, `$true` or `$false`. `-Skip` / `-Include` override per run.
    - Default: Everything on, `OpenFolder = "Ask"`.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy. `PublishProject.Projects` and the list keys of `Defaults` (`UiProfiles`, `UiExclude`, `ApiKeep`, `ApiPrune`, `UiRequire`) are arrays.

## Steps Overview

1. Point the project at its API and UI folders
2. Add the project to `PublishProject.Projects`
3. Change the package layout
4. Name the files the UI build needs and put the version in the names
5. Set the steps
6. Reload and confirm the merge landed

## Step 1: Point the project at its API and UI folders

`Publish-Project MyProject` reads the `Api` (else `Backend`) and `Ui` folders of the project's paths node. The API folder is searched for a `.csproj` with `Properties\PublishProfiles\*.pubxml`; the UI folder for a `package.json` with the build script.

```powershell
PathTemplates = @{
    Projects = @{
        MyProject = @{
            Root = "{Dev}\MyProject"
            Api  = "{Dev}\MyProject\src\Api"
            Ui   = "{Dev}\MyProject-UI"
        }
    }
}
```

## Step 2: Add the project to `PublishProject.Projects`

An empty entry takes every default. Override only what differs for the project: a script-per-environment UI, a nested paths node, a per-profile build command.

```powershell
PublishProject = @{
    Projects = @(
        @{ MyProject  = @{} }
        @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}" } }
        @{ MyGrouped  = @{ BasePath = "Projects.MyOrg.MyGrouped" } }
        @{ MyMixed    = @{ UiBuild = @{ Default = "npm run build -- --mode {Profile}"; "my-client-prod" = "npm run build:prod" } } }
    )
}
```

## Step 3: Change the package layout

`Defaults` deep-merges per key, so restate only the keys you change. A project's entry can carry the same keys for that project alone - for example the folder layout `DotnetPublish` wrote before 3.6.0.

```powershell
PublishProject = @{
    Defaults = @{
        OutputRoot    = "{User}\Packages"
        NameTransform = "Kebab"
        ZipLayout     = "Wrapped"
    }
    Projects = @(
        @{ MyProject = @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" } }
    )
}
```

## Step 4: Name the files the UI build needs and put the version in the names

`UiRequire` lists files the UI build cannot do without, relative to the UI folder. Every selected profile is checked before anything builds (step `UiRequire`): a `Ui` run fails a profile with a missing file, naming the files; an `All` run warns, packages the API only and reports the profile as `Partial`. An `Api` run never checks. `{Environment}` is the `EnvironmentName` of the profile's `.pubxml` when the run has an API project, else the profile name - so a `Ui` run uses the profile name.

`{Version}` is valid in the names only (`OutputRoot`, `PackageFolder`, `ApiName`, `UiName`, `ZipRoot`): the `<Version>` of the API project file for the API part, the `version` of the UI's `package.json` for the UI part; in `OutputRoot` and `PackageFolder` the API version, else the UI version. Only a `<Version>` in the project file itself counts - not one in `Directory.Build.props`, and not `VersionPrefix`. After a version bump an `Api` or `Ui` re-run leaves the older-named file of that part beside the new one; only an `All` run empties the package folder.

```powershell
PublishProject = @{
    Projects = @(
        @{ MyProject = @{
                UiRequire = @("env\.env.{Profile}.local")
                ApiName   = "{Profile}-api-{Version}"
                UiName    = "{Profile}-ui-{Version}"
            }
        }
    )
}
```

## Step 5: Set the steps

```powershell
PublishProject = @{
    Steps = @{
        InstallDependencies = @{ Laptop = $false; Default = $true }
        OpenFolder          = $false
    }
}
```

## Step 6: Reload and confirm the merge landed

Reload the profile, then read the merged values back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.PublishProject
Get-PublishProjectSettings -Project "MyProject"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-PublishProjectSettings -Project "MyProject"
Resolve-PublishProjectSteps
Resolve-PublishProjectPaths -Project "MyProject"
Resolve-PublishPackageLayout -Settings (Get-PublishProjectSettings -Project "MyProject") -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens)
Get-PublishPartVersion -Path "C:\Repos\MyProject\src\Api\Api.csproj"
Test-PublishUiRequire -UiPath "C:\Repos\MyProject-UI" -Patterns "env\.env.{Profile}.local" -Values @{ Profile = "my-client-test" }
```

`Get-PublishProjectSettings` throws on an invalid `ZipLayout`, `NameTransform` or `Archive`, and `Resolve-PublishPackageLayout` on an unknown token, a `PackageFolder` outside `OutputRoot` or colliding part names - the same errors a real run would stop on, without building anything. `Get-PublishPartVersion` returns nothing when the file names no version (pass its result as `-ApiVersion` / `-UiVersion` to see the names a `{Version}` layout resolves to), and `Test-PublishUiRequire` returns the required files that are missing. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    Universal     = @{ Desktop = "C:\Users\You\Desktop" }
    PathTemplates = @{
        Projects = @{
            MyProject  = @{ Root = "{Dev}\MyProject"; Api = "{Dev}\MyProject\src\Api"; Ui = "{Dev}\MyProject-UI" }
            MyOtherApp = @{ Api = "{Dev}\MyOtherApp\Api"; Ui = "{Dev}\MyOtherApp\Web" }
        }
    }
    PublishProject = @{
        Defaults = @{
            OutputRoot    = "{Desktop}"
            PackageFolder = "{Profile}-package"
            Archive       = $true
            ApiName       = "{Profile}-api"
            UiName        = "{Profile}-ui"
            ZipLayout     = "Flat"
            ZipRoot       = "{Profile}-{Part}"
            NameTransform = "None"
            DateFormat    = "yyyy_MM_dd"
            UiInstall     = "npm ci"
            UiBuild       = "npm run build -- --mode {Profile}"
            UiOutput      = "dist"
            UiProfiles    = @("env\.env.*", ".env.*")
            UiExclude     = @("e2e", "docs")
            ApiKeep       = @("appsettings.json", "appsettings.{Environment}.json")
            ApiPrune      = @("appsettings*.json")
            ApiMarker     = "web.config"
            UiMarker      = "index.html"
            UiRequire     = @()
        }
        Steps    = @{ InstallDependencies = $true; PruneAppSettings = $true; UiRequire = $true; VerifyMarkers = $true; OpenFolder = "Ask" }
        Projects = @(
            @{ MyProject  = @{ UiRequire = @("env\.env.{Profile}.local"); ApiName = "{Profile}-api-{Version}"; UiName = "{Profile}-ui-{Version}" } }
            @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}"; NameTransform = "Kebab" } }
        )
    }
}
```

## Related

- [`Publish-Project` in the Helper module reference](../../../modules/helper.md#publish-project) - parameters, usage and behaviour
- [`DotnetPublish`](DotnetPublish.md) and [`NpmRunBuild`](NpmRunBuild.md) - the `-Part Api` and `-Part Ui` wrappers
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
