# Get-PublishPathTokens

Returns the path tokens `Publish-Project` names may use - `{Desktop}`, `{Dev}`, `{User}`, `{MachineType}`, `{RepoRoot}` and `{AppData}` - leaving out any whose value is unknown on this machine.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`Universal.Desktop`](../../configuration-reference.md#universal-paths) | path or `$null` | `$null` | The value of `{Desktop}`; when empty, the Desktop shell folder of the current user. |
| [`BasePaths`](../../configuration-reference.md#base-paths-per-machine-type) | hashtable per machine type with `Dev` and `User` | per machine type | The values of `{Dev}` and `{User}` for the current machine type, environment variables expanded. Missing ones are left out, so a name using them fails as an unknown token. |

## Decisions

1. Where should `{Desktop}` point?
    - Options: Any folder in `Universal.Desktop`, for example a synced Desktop; `$null` for the shell folder.
    - Default: `$null` - the Desktop shell folder.
    - More detail: [`Universal.Desktop`](../../configuration-reference.md#universal-paths)
2. Are `{Dev}` and `{User}` set for every machine type you publish from?
    - Options: `BasePaths.<MachineType>.Dev` and `.User`.
    - Default: The shipped base paths.
    - More detail: [`BasePaths`](../../configuration-reference.md#base-paths-per-machine-type)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set `Universal.Desktop`
2. Set `BasePaths`
3. Reload and confirm the merge landed

## Step 1: Set `Universal.Desktop`

```powershell
Universal = @{ Desktop = "C:\Users\You\OneDrive\Desktop" }
```

## Step 2: Set `BasePaths`

```powershell
BasePaths = @{
    PC = @{ Dev = "C:\Users\You\Development\GitHub"; User = "C:\Users\You" }
}
```

## Step 3: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-PublishPathTokens
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-PublishPathTokens
```

If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    Universal = @{ Desktop = "C:\Users\You\OneDrive\Desktop" }
    BasePaths = @{
        PC = @{ Dev = "C:\Users\You\Development\GitHub"; User = "C:\Users\You" }
    }
}
```

## Related

- [`Get-PublishPathTokens` in the Helper module reference](../../../modules/helper.md#get-publishpathtokens) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - where the tokens are used
- [Placeholder System](../../placeholder-system.md) - the path placeholders and the Publish-Project tokens
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
