# Invoke-PersonalStepCommand

Runs one external program or script of a `BootstrapConfig.PersonalSteps` `Command` entry and returns its exit code.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. The `Command` entries it runs are configured through [Invoke-PersonalSteps](Invoke-PersonalSteps.md).

## Usage

```powershell
Invoke-PersonalStepCommand -Path "C:\Dev\MyRepo\install.ps1" -Arguments "deploy" -WorkingDirectory "C:\Dev\MyRepo"

# A program that asks something at the terminal: its output is not in the Bootstrap log
Invoke-PersonalStepCommand -Path "C:\Dev\MyRepo\setup.exe" -Interactive
```

## Related

- [`Invoke-PersonalStepCommand` in the Bootstrap module reference](../../../modules/bootstrap.md#invoke-personalstepcommand) - parameters, usage and behaviour
- [Bootstrap configuration guides](README.md) - every guide for this module
