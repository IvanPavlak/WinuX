# Resolve-NpmInstallCommand

Returns the dependency install command to run in a UI folder (`npm ci` becomes `npm install` without a lockfile).

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Resolve-NpmInstallCommand -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"
```

## Related

- [`Resolve-NpmInstallCommand` in the Helper module reference](../../../modules/helper.md#resolve-npminstallcommand) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
