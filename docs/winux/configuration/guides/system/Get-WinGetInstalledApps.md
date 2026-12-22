# Get-WinGetInstalledApps

Lists the installed apps winget can manage, each with its version, source and whether an update is listed.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-WinGetInstalledApps
Get-WinGetInstalledApps | Where-Object UpdateAvailable
```

## Related

- [`Get-WinGetInstalledApps` in the System module reference](../../../modules/system.md#get-wingetinstalledapps) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
