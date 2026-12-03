# Get-WinuXCachePath

Returns the path of a cache file for one checkout of the repository, under `%LOCALAPPDATA%\WinuX\Cache`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. Nothing in the cache folder is configuration and nothing there is ever committed; deleting it is always safe.

## Usage

```powershell
Get-WinuXCachePath -Name WorkspaceTemplates.psd1
Get-WinuXCachePath -Name WorkspaceTemplates.psd1 -Source C:\MyRepo
```

## Related

- [`Get-WinuXCachePath` in the Helper module reference](../../../modules/helper.md#get-winuxcachepath) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
