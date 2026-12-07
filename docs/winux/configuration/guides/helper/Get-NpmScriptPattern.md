# Get-NpmScriptPattern

Returns the `package.json` script a `UiBuild` command template runs, as a wildcard pattern.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-NpmScriptPattern -Command "npm run build:{Profile}"
```

## Related

- [`Get-NpmScriptPattern` in the Helper module reference](../../../modules/helper.md#get-npmscriptpattern) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
