# Get-PublishUiProfiles

Lists the UI build profiles a front-end folder defines through its env files.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-PublishUiProfiles -UiPath "C:\Repos\MyProject-UI"
Get-PublishUiProfiles -UiPath "C:\Repos\MyProject-UI" -Patterns "env\.env.*", ".env.*"
```

## Related

- [`Get-PublishUiProfiles` in the Helper module reference](../../../modules/helper.md#get-publishuiprofiles) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
