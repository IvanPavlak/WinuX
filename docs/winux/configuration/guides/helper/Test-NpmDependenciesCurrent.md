# Test-NpmDependenciesCurrent

Tells whether a UI folder's `node_modules` was installed after its `package.json` and lockfile last changed.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Test-NpmDependenciesCurrent -UiPath "C:\Repos\MyProject-UI"
```

## Related

- [`Test-NpmDependenciesCurrent` in the Helper module reference](../../../modules/helper.md#test-npmdependenciescurrent) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
