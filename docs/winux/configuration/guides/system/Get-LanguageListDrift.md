# Get-LanguageListDrift

Lists every difference between the live Windows language list and a layout set's plan, one line each.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-LanguageListDrift -Plan (Resolve-LanguageListPlan -LayoutSet "German-US")
```

## Related

- [`Get-LanguageListDrift` in the System module reference](../../../modules/system.md#get-languagelistdrift) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
- [Resolve-LanguageListPlan](Resolve-LanguageListPlan.md) - builds the plan it compares against
