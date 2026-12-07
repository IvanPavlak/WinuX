# Get-NpmBuildScripts

Lists the scripts of a `package.json` that match a wildcard pattern.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI"
Get-NpmBuildScripts -Path "C:\Repos\MyProject-UI" -Pattern "build:*"
```

## Related

- [`Get-NpmBuildScripts` in the Helper module reference](../../../modules/helper.md#get-npmbuildscripts) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
