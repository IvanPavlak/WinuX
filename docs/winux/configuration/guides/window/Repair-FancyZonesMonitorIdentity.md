# Repair-FancyZonesMonitorIdentity

Makes FancyZones tell monitors of the same model apart again by correcting their entries in `applied-layouts.json`. `Apply-FancyZones` runs it on every apply.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$identity = Get-MonitorDeviceIdentityMap
$repair = Repair-FancyZonesMonitorIdentity -DisplayToEdidMap $identity.Edid -DisplayToInstanceMap $identity.Instance
$repair.Repaired
```

## Related

- [`Repair-FancyZonesMonitorIdentity` in the Window module reference](../../../modules/window.md#repair-fancyzonesmonitoridentity) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
