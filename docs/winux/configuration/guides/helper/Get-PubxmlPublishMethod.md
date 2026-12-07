# Get-PubxmlPublishMethod

Returns the `WebPublishMethod` a .NET publish profile sets (`FileSystem`, `MSDeploy`, `FTP`, ...), or `$null` when it sets none. `Publish-Project` packages `FileSystem` profiles only, so building a package never deploys anything.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-PubxmlPublishMethod -ProjectFile "C:\Repos\MyProject\src\Api\Api.csproj" -Profile "my-client-test"
```

## Related

- [`Get-PubxmlPublishMethod` in the Helper module reference](../../../modules/helper.md#get-pubxmlpublishmethod) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
