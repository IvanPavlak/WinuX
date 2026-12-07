# Invoke-PublishUiPart

Builds and checks the UI part of one `Publish-Project` profile, refusing a stale output folder. Its settings come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Invoke-PublishUiPart -UiPath $uiFolder -Profile "my-client-test" -Command "npm run build -- --mode {Profile}" -Settings $settings -Steps $steps
Invoke-PublishUiPart -UiPath $uiFolder -Profile "My Client Test" -Command "npm run build -- --mode {Environment}" -Settings $settings -Steps $steps -Environment "my-client-test"
```

## Related

- [`Invoke-PublishUiPart` in the Helper module reference](../../../modules/helper.md#invoke-publishuipart) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
