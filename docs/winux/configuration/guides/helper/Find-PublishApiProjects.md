# Find-PublishApiProjects

Finds the .NET projects under a folder that carry publish profiles, with their `.pubxml` profile names.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Find-PublishApiProjects -Path "C:\Repos\MyProject"
```

## Related

- [`Find-PublishApiProjects` in the Helper module reference](../../../modules/helper.md#find-publishapiprojects) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
