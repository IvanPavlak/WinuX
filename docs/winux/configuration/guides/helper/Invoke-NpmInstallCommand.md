# Invoke-NpmInstallCommand

Runs the UI dependency install command through `cmd.exe` in a UI folder and returns the exit code.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-NpmInstallCommand -Command "npm ci" -WorkingDirectory "C:\Repos\MyProject-UI"
```

## Related

- [`Invoke-NpmInstallCommand` in the Helper module reference](../../../modules/helper.md#invoke-npminstallcommand) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
