# Clear-FancyZonesWindowZoneMap

Has FancyZones itself forget which zones the given windows are in, without leaving the desktop, so `Win+Up` snaps them again when there is no second virtual desktop to switch to.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. It does read FancyZones' own settings: it does nothing when FancyZones shows its zones without Shift, and nothing when FancyZones restores a window's size on leaving a zone.

## Usage

```powershell
$released = @(Clear-FancyZonesWindowZoneMap -WindowHandle $handles)
```

## Related

- [`Clear-FancyZonesWindowZoneMap` in the Window module reference](../../../modules/window.md#clear-fancyzoneswindowzonemap) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
