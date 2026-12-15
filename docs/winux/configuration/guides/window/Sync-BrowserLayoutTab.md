# Sync-BrowserLayoutTab

Makes each titled browser layout entry findable by selecting its tab, for the browsers marked tab-aware.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

[`Set-WorkspaceWindowLayout`](Set-WorkspaceWindowLayout.md) reads `Universal.Browsers` (each browser's `TabAware` flag), `BrowserGroupMatching.BrowserProcessNames` and `BrowserGroupMatching.TabAware.TabReadMilliseconds` and passes them in as `-Browsers`, `-BrowserProcessNames` and `-TabReadMilliseconds`; its guide covers those decisions.

## Usage

```powershell
Sync-BrowserLayoutTab -LayoutEntries $config.Layout -Browsers (Get-ConfigSetting -Path 'Universal.Browsers' -Default @{})
(Sync-BrowserLayoutTab -LayoutEntries $config.Layout -Browsers $browsers -BrowserProcessNames $processNames).Unmatched
```

## Related

- [`Sync-BrowserLayoutTab` in the Window module reference](../../../modules/window.md#sync-browserlayouttab) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
- [`Set-WorkspaceWindowLayout`](Set-WorkspaceWindowLayout.md) - reads the tab-aware configuration and runs this after the wait and before each in-process retry
