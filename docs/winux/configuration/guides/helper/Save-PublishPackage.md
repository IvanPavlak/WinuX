# Save-PublishPackage

Writes the checked parts of one profile into its package folder, following the re-run rules of `Publish-Project`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Save-PublishPackage -Layout $layout -Part All -ApiSource $staging -UiSource $dist
Save-PublishPackage -Layout $layout -Part Ui -UiSource $dist
```

## Related

- [`Save-PublishPackage` in the Helper module reference](../../../modules/helper.md#save-publishpackage) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
