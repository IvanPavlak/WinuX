# Split-MenuSection

Takes the groups out of an ordered configuration section and returns its entries, its names still grouped, and what looks like a mistake.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
(Split-MenuSection $Configuration.WorkspaceActions).Entries
```

## Related

- [`Split-MenuSection` in the Helper module reference](../../../modules/helper.md#split-menusection) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
