# Invoke-NpmBuildCommand

Runs a UI build command through `cmd.exe` in a UI folder and returns the exit code.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-NpmBuildCommand -Command "npm run build -- --mode my-client-test" -WorkingDirectory "C:\Repos\MyProject-UI"
```

## Related

- [`Invoke-NpmBuildCommand` in the Helper module reference](../../../modules/helper.md#invoke-npmbuildcommand) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
