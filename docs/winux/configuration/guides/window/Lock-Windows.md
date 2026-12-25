# Lock-Windows

Keeps chosen windows open through `Kill-All` and `Close-Workspace` for a while.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Lock-Windows
Lock-Windows "YouTube"
Lock-Windows "YouTube", "Spotify" -Until Session
```

## Related

- [`Lock-Windows` in the Window module reference](../../../modules/window.md#lock-windows) - parameters, usage and behaviour
- [`Unlock-Windows`](Unlock-Windows.md) - releases a lock before its end
- [`Resolve-VisibleWindowExclusions`](../system/Resolve-VisibleWindowExclusions.md) - the list of processes that always stay
- [Window configuration guides](README.md) - every guide for this module
