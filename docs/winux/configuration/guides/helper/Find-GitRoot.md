# Find-GitRoot

Returns the root folder of the git working tree that holds a path, reading the filesystem only.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Find-GitRoot
Find-GitRoot -Path "C:\Repos\MyProject\src"
```

## Related

- [`Find-GitRoot` in the Helper module reference](../../../modules/helper.md#find-gitroot) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
