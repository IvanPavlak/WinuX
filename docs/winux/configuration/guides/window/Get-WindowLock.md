# Get-WindowLock

Reads the window locks that still hold.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-WindowLock | Format-Table Name, Until, CreatedUtc
```

## Related

- [`Get-WindowLock` in the Window module reference](../../../modules/window.md#get-windowlock) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
