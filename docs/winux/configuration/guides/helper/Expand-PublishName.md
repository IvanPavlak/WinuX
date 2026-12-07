# Expand-PublishName

Expands the `{Token}` placeholders of a `Publish-Project` name or command template, throwing on an unknown token.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Expand-PublishName -Template "{Profile}-api" -Values @{ Profile = "My Client Test" } -NameTransform Kebab
```

## Related

- [`Expand-PublishName` in the Helper module reference](../../../modules/helper.md#expand-publishname) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
