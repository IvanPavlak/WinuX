# Get-BrowserTab

Reads a browser window's own tabs, in tab strip order, through UI Automation.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-BrowserTab -WindowHandle $window.Handle | Select-Object Index, Name, IsSelected
Get-BrowserTab -WindowHandle $handle -TimeoutMilliseconds 0
```

## Related

- [`Get-BrowserTab` in the Window module reference](../../../modules/window.md#get-browsertab) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
