# Reset-FancyZonesDesktopAssignment

Clears the FancyZones zone assignment of a desktop's windows and makes sure the desktop is entered fresh, or with a single desktop that FancyZones forgets the windows in place, so `Win+Up` snaps windows FancyZones placed before instead of falling back to the slow shift-drag.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$null = Reset-FancyZonesDesktopAssignment -WindowHandle $handles -DesktopIndex 1
$null = Switch-VirtualDesktop -Index 1
```

## Related

- [`Reset-FancyZonesDesktopAssignment` in the Window module reference](../../../modules/window.md#reset-fancyzonesdesktopassignment) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
