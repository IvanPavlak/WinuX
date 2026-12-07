# Select-PublishProfiles

Picks the profiles one `Publish-Project` run builds, from `-Profile` or a multi-select menu.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Select-PublishProfiles -Available "my-client-prod", "my-client-test"
Select-PublishProfiles -Available "my-client-prod", "my-client-test" -Requested "my-client-test"
```

## Related

- [`Select-PublishProfiles` in the Helper module reference](../../../modules/helper.md#select-publishprofiles) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
