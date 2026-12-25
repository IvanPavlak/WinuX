# Test-WindowExists

Tells whether a window handle still belongs to the process it was read from.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Test-WindowExists -Handle $window.Handle -ProcessId $window.ProcessId
```

## Related

- [`Test-WindowExists` in the Window module reference](../../../modules/window.md#test-windowexists) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
