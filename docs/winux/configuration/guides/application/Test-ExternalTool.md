# Test-ExternalTool

Tells whether an external program is on PATH: `$true` for a program or a script shim, `$false` otherwise. A PowerShell function or alias of the same name does not count.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Test-ExternalTool -Name yt-dlp
```

## Related

- [`Test-ExternalTool` in the Application module reference](../../../modules/application.md#test-externaltool) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
