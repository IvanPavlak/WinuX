# Split-ConsoleText

Splits text into the rows it takes up on a console of a given width.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
@(Split-ConsoleText -Text $prompt -Width ([Console]::WindowWidth)).Count
```

## Related

- [`Split-ConsoleText` in the Helper module reference](../../../modules/helper.md#split-consoletext) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
