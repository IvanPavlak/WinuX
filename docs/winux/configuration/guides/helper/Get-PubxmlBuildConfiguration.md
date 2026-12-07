# Get-PubxmlBuildConfiguration

Returns the build configuration a .NET publish profile names in `LastUsedBuildConfiguration` (`Release`, `Debug`, ...), or `$null` when it names none. `Publish-Project` passes it to `dotnet publish`, which does not read it from the profile, and builds `Release` when the profile names none.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-PubxmlBuildConfiguration -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "my-client-test"
```

## Related

- [`Get-PubxmlBuildConfiguration` in the Helper module reference](../../../modules/helper.md#get-pubxmlbuildconfiguration) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
