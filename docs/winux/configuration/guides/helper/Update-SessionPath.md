# Update-SessionPath

Appends to the running session's PATH every entry the Machine and User PATH of the registry hold and the session lacks, so a program installed a moment ago is found without opening a new terminal. Nothing is removed or reordered, unless `-RegistryOrder` asks for the order a new terminal would have.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Update-SessionPath
Update-SessionPath -RegistryOrder
```

## Related

- [`Update-SessionPath` in the Helper module reference](../../../modules/helper.md#update-sessionpath) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
