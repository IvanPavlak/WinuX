# Select-PublishUiBuildCommand

Decides the UI build command template for one `Publish-Project` profile. Its settings come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Select-PublishUiBuildCommand -Settings $settings -Profile "my-client-test" -UiPath $uiFolder -EnvProfiles $envProfiles
```

## Related

- [`Select-PublishUiBuildCommand` in the Helper module reference](../../../modules/helper.md#select-publishuibuildcommand) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
