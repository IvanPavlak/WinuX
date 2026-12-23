# Resolve-MenuAnswer

Finds the menu options a typed answer names, by number or name.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
(Resolve-MenuAnswer -Text "1, gamma" -OptionList @("Alpha", "Beta", "Gamma")).Picked
```

## Related

- [`Resolve-MenuAnswer` in the Helper module reference](../../../modules/helper.md#resolve-menuanswer) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
