# Test-CachedConfigurationSchema

Runs the configuration schema check, or repeats the warnings it gave last time when neither the configuration files nor the checking code changed.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. What the check looks for is described on the [`Test-ConfigurationSchema`](Test-ConfigurationSchema.md) guide.

## Usage

```powershell
Test-CachedConfigurationSchema -CacheFile (Get-WinuXCachePath -Name ConfigurationSchema.psd1) -SourceFile $config, $localConfig -WarningAction Continue
```

## Related

- [`Test-CachedConfigurationSchema` in the Configuration module reference](../../../modules/configuration.md#test-cachedconfigurationschema) - parameters, usage and behaviour
- [Configuration configuration guides](README.md) - every guide for this module
