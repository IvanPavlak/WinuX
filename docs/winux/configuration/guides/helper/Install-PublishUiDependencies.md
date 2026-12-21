# Install-PublishUiDependencies

Installs the UI dependencies for `Publish-Project`: skipped when `node_modules` is current, and a failed `npm ci` is retried as `npm install --no-save`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$exitCode = Install-PublishUiDependencies -Command "npm ci" -UiPath "C:\Repos\MyProject-UI"
```

## Related

- [`Install-PublishUiDependencies` in the Helper module reference](../../../modules/helper.md#install-publishuidependencies) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
