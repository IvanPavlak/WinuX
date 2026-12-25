# Resolve-PublishProjectPaths

Resolves a configured project's API and UI folders for `Publish-Project` from the expanded `PathTemplates.Projects`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable of project name (or group) to path fields | `Self` and `ExampleProject` | The project's node: found at the caller's `BasePath`, at `Projects.<Name>`, or as the first node named `<Name>` anywhere below `Projects`. Its `Api` (else `Backend`) key is the API folder, its `Ui` key the UI folder. |
| [`ProjectTerminals`](../../configuration-reference.md#project-terminals) | array of `@{ Name; BasePath; Paths }`, optionally in [groups](../../configuration-reference.md#menu-groups) | array of 3 | The last fallback: the `BasePath` of the entry whose `Name` is the project. |
| [`PublishProject.Projects`](../../configuration-reference.md#publish-project) `.<Name>.BasePath` | dot path | not set | Passed in by `Publish-Project` when the paths node has another name than the project. |

## Decisions

1. Where are the project's API and UI folders?
    - Options: `Api` (or `Backend`) and `Ui` keys under `PathTemplates.Projects.<Name>`, directly or nested under a group.
    - Default: Only `ExampleProject` has them.
    - More detail: [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system)
2. Does the paths node have another name than the project?
    - Options: `BasePath = "Projects.MyOrg.MyProject"` in the project's `PublishProject.Projects` entry, or a `ProjectTerminals` entry with that `Name` and `BasePath`.
    - Default: The node is looked up by the project's own name.
    - More detail: [`PublishProject`](../../configuration-reference.md#publish-project)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `PathTemplates.Projects`
2. Set a `BasePath` when the names differ
3. Reload and confirm the merge landed

## Step 1: Set `PathTemplates.Projects`

```powershell
PathTemplates = @{
    Projects = @{
        MyProject = @{ Api = "{Dev}\MyProject\src\Api"; Ui = "{Dev}\MyProject-UI" }
        MyOrg     = @{
            MyOtherApp = @{ Backend = "{Dev}\MyOtherApp\Api"; Ui = "{Dev}\MyOtherApp\Web" }
        }
    }
}
```

`MyOtherApp` is found under its group without a `BasePath`.

## Step 2: Set a `BasePath` when the names differ

```powershell
PublishProject = @{
    Projects = @(
        @{ MyApp = @{ BasePath = "Projects.MyOrg.MyOtherApp" } }
    )
}
```

## Step 3: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Resolve-PublishProjectPaths -Project "MyProject"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Resolve-PublishProjectPaths -Project "MyProject"
Resolve-PublishProjectPaths -Project "MyApp" -BasePath "Projects.MyOrg.MyOtherApp"
```

`Found` is `$false` when no node matched; `Api` or `Ui` is empty when the node lacks that key. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PathTemplates  = @{
        Projects = @{
            MyProject = @{ Api = "{Dev}\MyProject\src\Api"; Ui = "{Dev}\MyProject-UI" }
            MyOrg     = @{
                MyOtherApp = @{ Backend = "{Dev}\MyOtherApp\Api"; Ui = "{Dev}\MyOtherApp\Web" }
            }
        }
    }
    PublishProject = @{
        Projects = @(
            @{ MyProject = @{} }
            @{ MyApp     = @{ BasePath = "Projects.MyOrg.MyOtherApp" } }
        )
    }
}
```

## Related

- [`Resolve-PublishProjectPaths` in the Helper module reference](../../../modules/helper.md#resolve-publishprojectpaths) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - how the folders are used
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#publish-project) - every key, section by section
