# Invoke-LoggedCommand

Runs a program so that its output is shown on the console and kept in the Bootstrap log.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
# 2>&1 goes after the program, inside the block: its errors are logged only then
Invoke-LoggedCommand { choco upgrade all -y 2>&1 }
if ($LASTEXITCODE -ne 0) { Write-LogError "Chocolatey reported errors" }
```

Call a program that asks something at the terminal, or that prints a secret, directly instead.

## Related

- [`Invoke-LoggedCommand` in the Logging module reference](../../../modules/logging.md#invoke-loggedcommand) - parameters, usage and behaviour
- [Logging configuration guides](README.md) - every guide for this module
