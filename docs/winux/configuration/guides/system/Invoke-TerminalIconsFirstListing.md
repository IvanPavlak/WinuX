# Invoke-TerminalIconsFirstListing

The stand-in the listing aliases point at until the first listing of a shell: restores them, imports Terminal-Icons, then lists.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
# Not called by name: the first ls, dir or gci of a shell runs it
ls -Force
```

## Related

- [`Invoke-TerminalIconsFirstListing` in the System module reference](../../../modules/system.md#invoke-terminaliconsfirstlisting) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
