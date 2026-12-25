# Open-Acrobat

Opens Adobe Acrobat with one or more PDF groups defined in `AcrobatPdfGroups` in `Configuration.psd1`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`AcrobatPdfGroups`](../../configuration-reference.md#acrobat-configuration) | ordered list of groups (one single-key hashtable each), optionally in [groups](../../configuration-reference.md#menu-groups) | list of 1 (`ExampleManuals`) | Every PDF group `Open-Acrobat` offers: the group name is the key, its PDF references are the value. The menu follows the order you write them in. Each reference is not a file path but a dot-notation path into the expanded `PathTemplates` (`$global:MachineSpecificPaths`), e.g. `"Manuals.ExampleManual"`. |
| [`PathTemplates`](../../configuration-reference.md#path-templates--placeholder-system) | hashtable of path templates | the shipped templates; none for the example (`Manuals` is only a commented example) | Where each reference resolves to - the PDF file itself. Placeholders such as `{User}` and `{Dev}` belong here. |

## Decisions

1. Which PDF collections do you want to open by name, and in what order?
    - Options: One entry per collection, e.g. `Manuals`, `Contracts`, `Invoices`, in menu order. Replaces the shipped `ExampleManuals` entry.
    - Default: Leave the shipped example alone and skip - `Open-Acrobat` then only offers `ExampleManuals`.
    - More detail: [`AcrobatPdfGroups`](../../configuration-reference.md#acrobat-configuration)
2. Which PDF files belong to each group?
    - Options: Define each file under `PathTemplates` (absolute or placeholder paths like `{User}\Documents\Manuals\Router.pdf`) and list its dot-notation reference, e.g. `"Manuals.Router"`, in the group. A file path written straight into the group does not resolve.
    - Default: Skip - the shipped `ExampleManuals` group references `Manuals.ExampleManual`, which the base leaves unset, so `Open-Acrobat` reports an empty path rather than opening anything.
    - More detail: [`AcrobatPdfGroups`](../../configuration-reference.md#acrobat-configuration)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

On this page that bites on `AcrobatPdfGroups` - it is an ordered list, so whatever you write is the complete value.

## Steps Overview

1. Set `AcrobatPdfGroups`
2. Reload and confirm the merge landed

## Step 1: Set `AcrobatPdfGroups`

Every PDF group `Open-Acrobat` offers, in the order the menu offers them. Each entry is a single-key hashtable: the key is the group name, the value is its PDF references into `PathTemplates`, where the files themselves are defined (`PathTemplates` deep-merges). There is no separate group-name list - defining a group here is what puts it in the menu.

```powershell
PathTemplates    = @{
    Manuals = @{
        Router  = "{User}\Documents\Manuals\Router.pdf"
        Monitor = "{User}\Documents\Manuals\Monitor.pdf"
    }
}
AcrobatPdfGroups = @(
    @{ Manuals = @(
            "Manuals.Router"
            "Manuals.Monitor"
        )
    }
)
```

## Step 2: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.AcrobatPdfGroups
```

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
Get-OrderedNames $global:Configuration.AcrobatPdfGroups
$global:MachineSpecificPaths.Manuals.Router
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    PathTemplates    = @{
        Manuals = @{
            Router  = "{User}\Documents\Manuals\Router.pdf"
            Monitor = "{User}\Documents\Manuals\Monitor.pdf"
        }
    }
    AcrobatPdfGroups = @(
        @{ Manuals = @(
                "Manuals.Router"
                "Manuals.Monitor"
            )
        }
    )
}
```

## Related

- [`Open-Acrobat` in the Application module reference](../../../modules/application.md#open-acrobat) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [Add Browser Group](add-browser-group.md) - browser groups, nesting, unique names, search and per-browser selection
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
