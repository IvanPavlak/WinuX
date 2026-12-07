# Clear-PublishPackageFolder

Empties a `Publish-Project` package folder, keeping the named items - the helper behind its re-run rules.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Clear-PublishPackageFolder -Path "C:\Users\You\Desktop\my-client-test-package"
Clear-PublishPackageFolder -Path $packageFolder -Keep "my-client-test-ui.zip"
```

## Related

- [`Clear-PublishPackageFolder` in the Helper module reference](../../../modules/helper.md#clear-publishpackagefolder) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
