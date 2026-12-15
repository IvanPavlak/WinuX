# Send-KeyStroke

Sends a keystroke to the foreground window and waits until it is processed.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
# Sends the key only once the window is confirmed in front; $false when it is not
if (-not (Send-KeyStroke -KeySequence '^+r' -WindowHandle $handle)) { return }

if (Confirm-WindowForeground -WindowHandle $handle) { Send-KeyStroke -KeySequence '^+{PGUP}' }
```

## Related

- [`Send-KeyStroke` in the Window module reference](../../../modules/window.md#send-keystroke) - parameters, usage and behaviour
- [Window configuration guides](README.md) - every guide for this module
