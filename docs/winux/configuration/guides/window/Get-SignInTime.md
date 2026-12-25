# Get-SignInTime

Tells when you signed in to this Windows session, in UTC.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
(Get-SignInTime).ToLocalTime()
```

## Related

- [`Get-SignInTime` in the Window module reference](../../../modules/window.md#get-signintime) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
