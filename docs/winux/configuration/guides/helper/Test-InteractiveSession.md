# Test-InteractiveSession

Tells whether a question can be put to the person at the keyboard: `$true` when standard input is not redirected and the host is not the `Default Host` of an unattended run.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
if (-not (Test-InteractiveSession)) { return }
```

## Related

- [`Test-InteractiveSession` in the Helper module reference](../../../modules/helper.md#test-interactivesession) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
