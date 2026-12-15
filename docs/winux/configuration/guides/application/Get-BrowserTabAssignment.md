# Get-BrowserTabAssignment

Gives as many of a browser group's URLs as possible a tab of their own.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-BrowserTabAssignment -Candidates @(, @(0, 1)), @(, @(0)) -TabCount 2
```

## Related

- [`Get-BrowserTabAssignment` in the Application module reference](../../../modules/application.md#get-browsertabassignment) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Get-BrowserTabRepairPlan`](Get-BrowserTabRepairPlan.md) - the plan that calls this assignment
