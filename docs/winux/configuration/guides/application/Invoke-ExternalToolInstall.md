# Invoke-ExternalToolInstall

Installs one package with winget, scoop or choco, inline and with no time limit, and returns the installer's exit code. The package manager and the id come from the caller (`Confirm-ExternalTool`, which resolves them from `ExternalTools`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-ExternalToolInstall -PackageManager WinGet -Id yt-dlp.yt-dlp
```

## Related

- [`Invoke-ExternalToolInstall` in the Application module reference](../../../modules/application.md#invoke-externaltoolinstall) - parameters, usage and behaviour
- [`Confirm-ExternalTool` configuration guide](Confirm-ExternalTool.md) - the keys that decide what is installed
- [Application configuration guides](README.md) - every guide for this module
