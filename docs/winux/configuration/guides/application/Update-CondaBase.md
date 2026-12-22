# Update-CondaBase

Updates conda in the base environment to the newest version offered, and returns whether base has it.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Update-CondaBase -CondaExe "$env:Conda\Scripts\conda.exe"
Update-CondaBase -CondaExe "$env:Conda\Scripts\conda.exe" -DryRun
```

## Related

- [`Update-CondaBase` in the Application module reference](../../../modules/application.md#update-condabase) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Create-CondaEnvironments`](Create-CondaEnvironments.md) - runs this function when `CondaUpdateBase` is on
