# Send-FancyZonesDragAnnouncement

Announces a drag of no length for the given windows with the cursor at one point, so FancyZones forgets their zones on that monitor.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$confirmed = @(Send-FancyZonesDragAnnouncement -WindowHandle $handles -X 860 -Y 360)
```

## Related

- [`Send-FancyZonesDragAnnouncement` in the Window module reference](../../../modules/window.md#send-fancyzonesdragannouncement) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
