# Get-PublishProjectSettings

Returns the merged `Publish-Project` settings for one project: the built-in defaults, then `PublishProject.Defaults`, then the project's `PublishProject.Projects` entry, later wins key by key.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PublishProject.Defaults`](../../configuration-reference.md#publish-project) | hashtable | the 19 shipped keys (`OutputRoot` ... `UiRequire`) | The second layer, over the built-in defaults. A key left out keeps the built-in value. |
| [`PublishProject.Projects`](../../configuration-reference.md#publish-project) | ordered list of `@{ <Name> = @{ <overrides> } }` | `@( @{ ExampleProject = @{} } )` | The third layer for the named project: any `Defaults` key, plus `BasePath`. A `UiBuild` set here marks the project's build command as explicit (`UiBuildExplicit`). |

## Decisions

1. Which settings hold for every project?
    - Options: Any `Defaults` key: `OutputRoot`, `PackageFolder`, `Archive`, `ApiName`, `UiName`, `ZipLayout`, `ZipRoot`, `NameTransform`, `DateFormat`, `UiInstall`, `UiBuild`, `UiOutput`, `UiProfiles`, `UiExclude`, `ApiKeep`, `ApiPrune`, `ApiMarker`, `UiMarker`, `UiRequire`.
    - Default: The shipped values (`{Desktop}\{Profile}-package`, zips, `Flat`, ...).
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)
2. Which settings differ for one project?
    - Options: The same keys in the project's entry, plus `BasePath` when its paths node is nested or named differently.
    - Default: None - an empty entry takes the defaults.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `PublishProject.Defaults`
2. Set `PublishProject.Projects`
3. Reload and confirm the merge landed

## Step 1: Set `PublishProject.Defaults`

`ZipLayout` must be `Flat` or `Wrapped`, `NameTransform` `None`, `Kebab` or `Lower`, and `Archive` a boolean - anything else throws. A list key written as one string becomes a one-item array.

```powershell
PublishProject = @{
    Defaults = @{ NameTransform = "Kebab"; UiRequire = "env\.env.{Profile}.local" }
}
```

## Step 2: Set `PublishProject.Projects`

```powershell
PublishProject = @{
    Projects = @(
        @{ MyProject  = @{} }
        @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}"; BasePath = "Projects.MyOrg.MyOtherApp" } }
    )
}
```

## Step 3: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-PublishProjectSettings -Project "MyOtherApp"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-PublishProjectSettings
Get-PublishProjectSettings -Project "MyOtherApp" | Format-Table -AutoSize
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PublishProject = @{
        Defaults = @{ NameTransform = "Kebab"; UiRequire = @("env\.env.{Profile}.local") }
        Projects = @(
            @{ MyProject  = @{} }
            @{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}"; BasePath = "Projects.MyOrg.MyOtherApp" } }
        )
    }
}
```

## Related

- [`Get-PublishProjectSettings` in the Helper module reference](../../../modules/helper.md#get-publishprojectsettings) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - what each key does in a run
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
