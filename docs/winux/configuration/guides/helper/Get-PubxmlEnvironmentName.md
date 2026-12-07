# Get-PubxmlEnvironmentName

Returns the `EnvironmentName` a .NET publish profile sets, or `$null` when it sets none - the `{Environment}` token of `Publish-Project` (`ApiKeep`, `ApiMarker`, `UiBuild`, `UiRequire`).

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-PubxmlEnvironmentName -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "My Client Test"
```

## Related

- [`Get-PubxmlEnvironmentName` in the Helper module reference](../../../modules/helper.md#get-pubxmlenvironmentname) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
