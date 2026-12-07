# Remove-PrunedAppSettings

Deletes the settings files a published API must not ship from a staging folder.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Remove-PrunedAppSettings -Path $staging -Keep "appsettings.json", "appsettings.my-client-test.json" -Prune "appsettings*.json"
```

## Related

- [`Remove-PrunedAppSettings` in the Helper module reference](../../../modules/helper.md#remove-prunedappsettings) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
