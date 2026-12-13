# Set-LoginItems

Makes the apps you list start when you sign in, by adding them to your user's Run key - the Windows twin of Foundation's `login-items.conf`.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`LoginItems`](../../configuration-reference.md#login-items) | array of hashtables | `@()` (empty) | The apps that start at sign-in. Each entry: `Path` (required), `Arguments`, `Name`, `Machine`. |
| [`BasePaths`](../../configuration-reference.md#base-paths-per-machine-type) | hashtable | per machine type | Resolves `{User}` and `{Dev}` in `Path`. |
| [`ValidMachineTypes`](../../configuration-reference.md#valid-machine-types) | array | shipped types | The tokens a `Machine` scope may name ([`Test-MachineTypeScope`](Test-MachineTypeScope.md)). |
| [`BootstrapConfig.Steps.LoginItems`](../../configuration-reference.md#bootstrapconfig) | bool or per-machine-type hashtable | `$true` (built-in default) | Whether `Bootstrap` calls this function, right after the startup tasks. Read by [`Resolve-BootstrapSteps`](Resolve-BootstrapSteps.md). |

What an entry becomes:

| Key | Becomes |
| --- | ------- |
| `Path` | The executable, quoted, as the start of the Run value. Takes `{User}`, `{Dev}`, `{MachineType}` and `%VARIABLES%`. |
| `Arguments` | Appended after the quoted path. |
| `Name` | The Run value's name, and what "already starts at sign-in" is checked by. Defaults to the file name of `Path` without its extension. |
| `Machine` | A machine scope (`"PC/Laptop"`); absent, every machine. |

## Decisions

1. Which apps should start when you sign in, on which machines?
    - Options: One `LoginItems` entry per app, with `Machine` to keep it to some machine types. An app that already starts at sign-in under the same name, from any Run key or Startup folder, is left alone, so an app whose installer registers itself needs no entry.
    - Default: None. The base list is empty and the function adds nothing.
    - More detail: [`LoginItems`](../../configuration-reference.md#login-items)
2. Should an app start quietly, in the tray or minimized?
    - Options: Windows has no generic hidden start, so pass the app's own switch in `Arguments` (`--tray`, `--minimized`, `-silent`); look it up in the app's documentation. There is no `Hidden` key: an entry with one is reported and skipped.
    - Default: No arguments; the app starts as it does from the Start menu.
    - More detail: [`LoginItems`](../../configuration-reference.md#login-items)
3. Should Bootstrap add the login items?
    - Options: `BootstrapConfig.Steps.LoginItems`, a boolean or a per-machine-type hashtable with a `Default` fallback. `Bootstrap -Skip LoginItems` and `-Include LoginItems` override it per run.
    - Default: On. With `LoginItems` empty the step adds nothing.
    - More detail: [`BootstrapConfig`](../../configuration-reference.md#bootstrapconfig)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

`LoginItems` is an array, so your local file holds the complete list.

## Steps Overview

1. Set `LoginItems`
2. Reload and confirm the merge landed
3. Run `Set-LoginItems`

## Step 1: Set `LoginItems`

Read the executable's path on the machine rather than guessing it (`Get-Command MyApp`, or the app's shortcut properties).

```powershell
LoginItems = @(
    @{ Path = "C:\Program Files\MyApp\MyApp.exe"; Arguments = "--minimized" }
    @{ Path = "{User}\AppData\Local\MyTool\MyTool.exe"; Name = "MyTool"; Machine = "PC/Laptop" }
)
```

## Step 2: Reload and confirm the merge landed

Reload the profile, then list the login items. `Missing` is an app the next run adds.

```powershell
Reload-PowerShellProfile
Set-LoginItems -List | Format-Table Name, State, Source, Command
```

## Step 3: Run `Set-LoginItems`

No Administrator privileges are needed. Running it again adds nothing new. To stop an app starting at sign-in, turn it off in Task Manager's Startup apps or delete its Run value: this function never removes or changes one, and it leaves a turned-off entry off.

```powershell
Set-LoginItems
```

## Verification

Read-only checks. None of these change anything.

```powershell
# Each listed app's state, then what starts at sign-in without being listed
Set-LoginItems -List | Format-Table Name, State, Source, Command

# What a real run would add
Set-LoginItems -DryRun

# Whether Bootstrap runs the step
Resolve-BootstrapSteps | Format-Table

# Windows' own view of the user's Run key
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
```

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    BootstrapConfig = @{
        Steps = @{
            LoginItems = @{ Default = $true; Test = $false }
        }
    }
    LoginItems      = @(
        @{ Path = "C:\Program Files\MyApp\MyApp.exe"; Arguments = "--minimized" }
        @{ Path = "{User}\AppData\Local\MyTool\MyTool.exe"; Name = "MyTool"; Machine = "PC/Laptop" }
    )
}
```

## Related

- [`Set-LoginItems` in the Bootstrap module reference](../../../modules/bootstrap.md#set-loginitems) - parameters, usage and behaviour
- [Bootstrap configuration guides](README.md) - every guide for this module
- [`Set-StartupTasks`](Set-StartupTasks.md) - commands (not apps) that run at sign-in, unlock or wake
- [`Resolve-BootstrapSteps`](Resolve-BootstrapSteps.md) and [`Bootstrap`](Bootstrap.md) - the step `LoginItems`
- [`Test-MachineTypeScope`](Test-MachineTypeScope.md) - the `Machine` scope
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md) - every key, section by section
