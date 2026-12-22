# Invoke-WinGetPackage

Installs or updates one app with winget and reports what happened, in one result object.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-WinGetPackage -AppId "sharkdp.fd" -Action Upgrade
Invoke-WinGetPackage -AppId "Git.Git" -Action Install -Scope machine -Source winget
```

## Related

- [`Invoke-WinGetPackage` in the System module reference](../../../modules/system.md#invoke-wingetpackage) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
