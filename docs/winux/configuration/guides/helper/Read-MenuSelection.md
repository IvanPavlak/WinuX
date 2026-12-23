# Read-MenuSelection

Internal helper of `Resolve-Selection` that reads one answer to a printed menu, typed or picked with the arrow keys.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Read-MenuSelection -Option $displayItems -Prompt "Select one: " -Multiple
```

## Related

- [`Read-MenuSelection` in the Helper module reference](../../../modules/helper.md#read-menuselection) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
