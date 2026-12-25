# Expand-MenuGroups

Takes the entries of a menu section out of their groups once, right after `Configuration.local.psd1` is merged, and keeps the groups for the menu.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`WorkspaceActions`](../../configuration-reference.md#menu-groups) | ordered list of workspaces and groups | 5 workspaces, three of them in the group `Samples` | An entry whose list holds only entries is a group. The section is replaced by its workspaces as one flat list. |
| [`ProjectActions`](../../configuration-reference.md#project-actions) | ordered list of projects and groups | list of 3, no groups | The same for the project menus. |
| [`AcrobatPdfGroups`](../../configuration-reference.md#acrobat-configuration) | ordered list of PDF groups and groups of them | list of 1, no groups | The same for the menu of `Open-Acrobat`. |
| [`WakeOnLanConfig`](../../configuration-reference.md#wake-on-lan-configuration) | ordered list of machines and groups | `@()` (empty) | The same for the menu of `Send-WakeOnLan`. |
| [`Locales`](../../configuration-reference.md#locale--language) | ordered list of locales and groups | `@()` (empty) | The same for the menu of `Set-Locale`. |
| [`KeyboardLayoutSets`](../../configuration-reference.md#keyboard-layouts) | ordered list of sets and groups | `@()` (empty) | The same for the menu of `Set-KeyboardLayouts`. |
| [`NerdFonts`](../../configuration-reference.md#more-sections-quick-reference) | ordered list of fonts and groups | `@()` (empty) | The same for the menu of `Configure-NerdFont`. |
| [`VSCodeProjects`](../../configuration-reference.md#vs-code-projects) | array of records and groups | array of 2, no groups | The same for the menu of `Open-VSCode`; an entry is a record with a `Name`. |
| [`VisualStudioSolutions`](../../configuration-reference.md#visual-studio-solutions) | array of records and groups | array of 1, no groups | The same for the menu of `Open-VisualStudio`. |
| [`ProjectTerminals`](../../configuration-reference.md#project-terminals) | array of records and groups | array of 3, no groups | The same for the menu of `Open-ProjectTerminals`. |
| [`RunnableProjectMappings`](../../configuration-reference.md#runnable-project-mappings) | array of records and groups | array of 2, no groups | The same for the menu of `Run-Project`. |
| [`DockerCleanupActions`](../../configuration-reference.md#more-sections-quick-reference) | array of records and groups | array of 5, no groups | The same for the menu of `Docker-Cleanup`. |

The function also writes two runtime keys that are not configuration settings and never belong in a configuration file: `MenuGroups` (the names of a section still in their groups, which the menu shows) and `MenuGroupErrors` (the problems found, which `Test-ConfigurationSchema` reports).

## Decisions

1. Which entries of a menu belong together?
    - Options: Put them in a list under a name, `@{ <Group> = @( <entries> ) }`, to any depth. Entries with and without a group can sit side by side, and the menu follows the order of the file.
    - Default: The shipped `Example`, `Fullscreen` and `Empty` are in the group `Samples`; `Default` and `WinuX` have none.
    - More detail: [`WorkspaceActions`](../../configuration-reference.md#menu-groups)
2. What should a group be called?
    - Options: Any name that nothing else in the section has, entries and groups alike. A repeated name is reported, and only the first entry of that name opens.
    - Default: `Samples` is the only name the base uses for a group.
    - More detail: [`WorkspaceActions`](../../configuration-reference.md#menu-groups)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

On this page that bites on every key - the local list replaces the base list whole, groups included.

## Steps Overview

1. Put workspaces inside a group in `WorkspaceActions`
2. Reload and confirm the merge landed

## Step 1: Put workspaces inside a group in `WorkspaceActions`

Move the entries, unchanged, into a list under the name of the group. Keep every other entry of the base list you want.

```powershell
WorkspaceActions = @(
    @{ Default = @( @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI") } } ) }
    @{ Work = @(
            @{ MyProject = @{ Template = "Project" } }
            @{ MyRepo = @{ Template = "Project" } }
        )
    }
)
```

## Step 2: Reload and confirm the merge landed

Reload the profile, then read the merged value back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
Open-Workspace
```

The menu shows `+ [2] Work (2)`. Enter on it opens the group, and `Ctrl+C` leaves the menu without opening anything.

## Verification

Read-only checks. None of these change anything.

```powershell
Reload-PowerShellProfile
Get-OrderedNames $global:Configuration.WorkspaceActions
$global:Configuration.MenuGroups.WorkspaceActions
$global:Configuration.MenuGroupErrors
Test-ConfigurationSchema
```

The first line lists every workspace without the groups, the second the groups the menu shows, and the last two report a repeated name or a group with a mistake in it.

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    WorkspaceActions = @(
        @{ Default = @( @{ Action = "Open-Browser"; Parameters = @{ Groups = @("AI") } } ) }
        @{ Work = @(
                @{ MyProject = @{ Template = "Project" } }
                @{ Clients = @(
                        @{ MyOrg = @{ Template = "Project" } }
                    )
                }
            )
        }
    )
}
```

## Related

- [`Expand-MenuGroups` in the Helper module reference](../../../modules/helper.md#expand-menugroups) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
- [`Split-MenuSection`](Split-MenuSection.md) - tells a group from an entry
- [`Load-PathConfiguration`](../bootstrap/Load-PathConfiguration.md) - calls this function after the local merge
- [`Open-Workspace`](../workflow/Open-Workspace.md) - shows the groups in its menu
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
