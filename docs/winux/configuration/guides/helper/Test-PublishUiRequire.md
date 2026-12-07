# Test-PublishUiRequire

Returns the files a UI build needs (the `UiRequire` templates of `Publish-Project`) that are missing from the UI folder. Its templates come from the caller (`Get-PublishProjectSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Test-PublishUiRequire -UiPath "C:\Repos\MyProject\ui" -Patterns "env\.env.{Profile}.local" -Values @{ Profile = "my-client-test" }
```

## Related

- [`Test-PublishUiRequire` in the Helper module reference](../../../modules/helper.md#test-publishuirequire) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
