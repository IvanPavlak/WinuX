# Resolve-PublishPackageLayout

Expands the package folder and part output names of one `Publish-Project` profile and refuses unsafe or colliding layouts. Its settings come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Resolve-PublishPackageLayout -Settings $settings -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens)
Resolve-PublishPackageLayout -Settings $settings -Profile "my-client-test" -Project "MyProject" -Date "2026_01_31" -Part All -PathTokens (Get-PublishPathTokens) -ApiVersion "1.4.0" -UiVersion "2.0.1"
```

## Related

- [`Resolve-PublishPackageLayout` in the Helper module reference](../../../modules/helper.md#resolve-publishpackagelayout) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
