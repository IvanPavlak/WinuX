# Invoke-PublishApiPart

Publishes, prunes and checks the API part of one `Publish-Project` profile in a staging folder. Its settings come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-PublishApiPart -ApiProject $apiProject -Profile "my-client-test" -Settings $settings -Steps $steps -StagingPath $staging
Invoke-PublishApiPart -ApiProject $apiProject -Profile "My Client Test" -Settings $settings -Steps $steps -StagingPath $staging -Environment "my-client-test"
```

## Related

- [`Invoke-PublishApiPart` in the Helper module reference](../../../modules/helper.md#invoke-publishapipart) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
