# New-PublishArchive

Zips a built part into its package zip, replacing the old zip only once the new one is complete.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
New-PublishArchive -SourcePath $staging -DestinationPath "C:\Users\You\Desktop\my-client-test-package\my-client-test-api.zip"
New-PublishArchive -SourcePath $dist -DestinationPath $zip -Layout Wrapped -RootName "my-client-test-ui"
```

## Related

- [`New-PublishArchive` in the Helper module reference](../../../modules/helper.md#new-publisharchive) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
