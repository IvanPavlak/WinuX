# Test-StartupTaskPending

Tells whether Invoke-StartupTasks has anything to do for a trigger, without loading the Workflow module.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. It decides on the tasks of [`Startup.Tasks`](../../configuration-reference.md#startup-tasks), read through [`Get-StartupTaskDefinitions`](Get-StartupTaskDefinitions.md) and configured on the [`Invoke-StartupTasks`](Invoke-StartupTasks.md) guide.

## Usage

```powershell
if (Test-StartupTaskPending -Trigger TerminalOpen) { Invoke-StartupTasks -Trigger TerminalOpen }
```

## Related

- [`Test-StartupTaskPending` in the Workflow module reference](../../../modules/workflow.md#test-startuptaskpending) - parameters, usage and behaviour
- [Workflow configuration guides](README.md) - every guide for this module
