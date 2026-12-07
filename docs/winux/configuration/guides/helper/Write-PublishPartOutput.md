# Write-PublishPartOutput

Writes one built part into its place in the package folder, as a zip, a folder or loose files.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Write-PublishPartOutput -SourcePath $staging -Target $layout.Api -ZipLayout Flat
```

## Related

- [`Write-PublishPartOutput` in the Helper module reference](../../../modules/helper.md#write-publishpartoutput) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
