# Resolve-PublishUiBuild

Picks the `UiBuild` command template for one profile from a single template or a per-profile table.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Resolve-PublishUiBuild -UiBuild "npm run build -- --mode {Profile}" -Profile "my-client-test"
Resolve-PublishUiBuild -UiBuild @{ Default = "npm run build"; "my-client-prod" = "npm run build:prod" } -Profile "my-client-prod"
```

## Related

- [`Resolve-PublishUiBuild` in the Helper module reference](../../../modules/helper.md#resolve-publishuibuild) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
