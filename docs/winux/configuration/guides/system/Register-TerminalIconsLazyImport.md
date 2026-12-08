# Register-TerminalIconsLazyImport

Points the listing aliases at a stand-in that imports Terminal-Icons on the first listing instead of at shell start.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
# What the profile runs
Register-TerminalIconsLazyImport -ImportFile (Join-Path $functions "Import-TerminalIcons.ps1")
```

## Related

- [`Register-TerminalIconsLazyImport` in the System module reference](../../../modules/system.md#register-terminaliconslazyimport) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
