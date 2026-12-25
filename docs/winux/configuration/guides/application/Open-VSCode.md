# Open-VSCode

Opens one or more VS Code project folders defined in `VSCodeProjects` in `Configuration.psd1`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`VSCodeProjects`](../../configuration-reference.md#vs-code-projects) | array of `@{ Name; Path }`, optionally in [groups](../../configuration-reference.md#menu-groups) | array of 2 (`WinuX`, `ExampleProject`) | The folders `Open-VSCode` offers by name. `Path` is not a literal path but a dot-notation reference into the expanded `PathTemplates` (`$global:MachineSpecificPaths`), e.g. `"Projects.Self.Root"`. |
| [`PathTemplates.Projects`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable of project to path fields | `Self`, `ExampleProject` | Where each `Path` reference resolves to. A project's folder is normally its `Root`; placeholders such as `{Dev}` belong here. |

## Decisions

1. Which folders should `Open-VSCode` offer by name?
    - Options: One entry per folder with a name and a `Path` reference such as `"Projects.MyProject.Root"`, plus that path under `PathTemplates.Projects`. A literal path or placeholder in `Path` does not resolve.
    - Default: The shipped two examples.
    - More detail: [`VSCodeProjects`](../../configuration-reference.md#vs-code-projects)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

On this page that bites on `VSCodeProjects` - that key is an array, so whatever you write is the complete value.

## Steps Overview

1. Set `VSCodeProjects`
2. Reload and confirm the merge landed

## Step 1: Set `VSCodeProjects`

The folders `Open-VSCode` offers by name. Each `Path` names a path under `PathTemplates`, so define the folder there first (`PathTemplates` is a hashtable and deep-merges). `VSCodeProjects` is an array, so restate the shipped entries you keep.

```powershell
PathTemplates  = @{
    Projects = @{
        MyProject = @{ Root = "{Dev}\MyProject" }
    }
}
VSCodeProjects = @(
    @{ Name = "WinuX"; Path = "Projects.Self.Root" }
    @{ Name = "MyProject"; Path = "Projects.MyProject.Root" }
)
```

## Step 2: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.VSCodeProjects
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
$global:Configuration.VSCodeProjects | Format-Table Name, Path
$global:MachineSpecificPaths.Projects.MyProject.Root
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PathTemplates  = @{
        Projects = @{
            MyProject = @{ Root = "{Dev}\MyProject" }
        }
    }
    VSCodeProjects = @(
        @{ Name = "WinuX"; Path = "Projects.Self.Root" }
        @{ Name = "MyProject"; Path = "Projects.MyProject.Root" }
    )
}
```

## Related

- [`Open-VSCode` in the Application module reference](../../../modules/application.md#open-vscode) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [Add Browser Group](add-browser-group.md) - browser groups, nesting, unique names, search and per-browser selection
- [`Close-Project`](../workflow/Close-Project.md) - reads the same configuration
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
