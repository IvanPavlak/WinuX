# Test-WindowLockMatch

Tells whether a window matches a text given to `Lock-Windows` or `Unlock-Windows`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-LockableWindow | Where-Object { Test-WindowLockMatch -Window $_ -Pattern "YouTube" }
```

## Related

- [`Test-WindowLockMatch` in the Window module reference](../../../modules/window.md#test-windowlockmatch) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
