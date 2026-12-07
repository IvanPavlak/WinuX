# Get-PublishPartVersion

Reads the version of a .NET project file (its own `<Version>`) or of an npm `package.json`, or `$null` when it names none - the `{Version}` token of `Publish-Project`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-PublishPartVersion -Path "C:\Repos\MyProject\api\src\Api\Api.csproj"
Get-PublishPartVersion -Path "C:\Repos\MyProject\ui\package.json"
```

## Related

- [`Get-PublishPartVersion` in the Helper module reference](../../../modules/helper.md#get-publishpartversion) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
