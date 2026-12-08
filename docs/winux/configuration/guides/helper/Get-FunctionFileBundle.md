# Get-FunctionFileBundle

Returns one cached bundle of a set of function files for a module loader (or the profile) to dot-source, or the files themselves when the cache cannot be used.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. WINUX_NO_MODULE_CACHE=1 turns the bundles off for a shell, so error positions, breakpoints and code coverage point at the real files. The bundles live under `%LOCALAPPDATA%\WinuX\Cache` and deleting them is always safe: they are rebuilt on the next import.

## Usage

```powershell
# What every module loader does
foreach ($file in (Get-FunctionFileBundle -File $Functions -Name MyModule -Source $modules)) { . $file }

# Load the real files for one debugging session
$env:WINUX_NO_MODULE_CACHE = "1"
```

## Related

- [`Get-FunctionFileBundle` in the Helper module reference](../../../modules/helper.md#get-functionfilebundle) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
