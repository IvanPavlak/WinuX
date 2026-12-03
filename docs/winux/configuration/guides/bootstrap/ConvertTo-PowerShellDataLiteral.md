# ConvertTo-PowerShellDataLiteral

Writes a value as PowerShell data-file text that Import-PowerShellDataFile reads back to an equal value, or throws when it cannot.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
"@{ Cache = $(ConvertTo-PowerShellDataLiteral -InputObject $value) }" | Set-Content cache.psd1
```

## Related

- [`ConvertTo-PowerShellDataLiteral` in the Bootstrap module reference](../../../modules/bootstrap.md#convertto-powershelldataliteral) - parameters, usage and behaviour
- [Bootstrap configuration guides](README.md) - every guide for this module
