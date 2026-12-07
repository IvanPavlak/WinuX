# Invoke-DotnetPublishCommand

Runs `dotnet publish` for one project and publish profile into an output folder and returns the exit code.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-DotnetPublishCommand -ProjectFile $csproj -Profile "my-client-test" -OutputPath $staging
```

## Related

- [`Invoke-DotnetPublishCommand` in the Helper module reference](../../../modules/helper.md#invoke-dotnetpublishcommand) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
