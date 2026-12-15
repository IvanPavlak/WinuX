# Select-BrowserTab

Makes a browser tab the active tab of its window, through UI Automation.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$tabs = @(Get-BrowserTab -WindowHandle $handle)
Select-BrowserTab -Tab $tabs[0]
```

## Related

- [`Select-BrowserTab` in the Window module reference](../../../modules/window.md#select-browsertab) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
