# Select-PublishUiFolder

Finds the UI folder `Publish-Project` builds, with a menu when there are several. Its settings come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Select-PublishUiFolder -Root (Find-GitRoot) -Settings $settings
```

## Related

- [`Select-PublishUiFolder` in the Helper module reference](../../../modules/helper.md#select-publishuifolder) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
