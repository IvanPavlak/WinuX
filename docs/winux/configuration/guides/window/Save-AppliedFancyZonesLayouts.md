# Save-AppliedFancyZonesLayouts

Replaces the entries of FancyZones' `applied-layouts.json` in one atomic write that FancyZones notices and reloads.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$saved = Save-AppliedFancyZonesLayouts -Entries $entries
if (-not $saved.Written) { $saved.Error }
```

## Related

- [`Save-AppliedFancyZonesLayouts` in the Window module reference](../../../modules/window.md#save-appliedfancyzoneslayouts) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
