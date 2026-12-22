# Invoke-UnelevatedCommand

Runs a program as the signed-in user without Administrator privileges, also from an elevated shell.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-UnelevatedCommand -FilePath "winget" -ArgumentList "upgrade", "--id", "sharkdp.fd", "--exact"
```

## Related

- [`Invoke-UnelevatedCommand` in the System module reference](../../../modules/system.md#invoke-unelevatedcommand) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
