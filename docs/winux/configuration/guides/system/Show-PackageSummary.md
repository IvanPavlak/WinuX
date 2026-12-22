# Show-PackageSummary

Shows what a package run did: installed, updated, current, pinned, not updatable and failed apps.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Show-PackageSummary -Result (Upgrade-All -PassThru)
```

## Related

- [`Show-PackageSummary` in the System module reference](../../../modules/system.md#show-packagesummary) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
