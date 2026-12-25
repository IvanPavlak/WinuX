# Get-ProcessLineage

Returns the ID of a process and of every process above it, nearest first.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-ProcessLineage -Process (Get-Process -Id $PID)
```

## Related

- [`Get-ProcessLineage` in the System module reference](../../../modules/system.md#get-processlineage) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
