# Get-CondaPendingTerms

Returns the conda channels whose Terms of Service are not accepted yet. It accepts nothing.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-CondaPendingTerms -CondaExe "$env:Conda\Scripts\conda.exe"
```

## Related

- [`Get-CondaPendingTerms` in the Application module reference](../../../modules/application.md#get-condapendingterms) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Create-CondaEnvironments`](Create-CondaEnvironments.md) - asks whether to accept them
