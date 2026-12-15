# Get-BrowserTabRepairPlan

Works out which window holds a browser group and what it lacks, from tab lists alone.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-BrowserTabRepairPlan -Windows $windows -Specs $specs -Browser Firefox
```

## Related

- [`Get-BrowserTabRepairPlan` in the Application module reference](../../../modules/application.md#get-browsertabrepairplan) - parameters, usage and behaviour
- [Application configuration guides](README.md) - every guide for this module
- [`Find-BrowserTabForUrl`](Find-BrowserTabForUrl.md) - the tab matching this plan relies on, which reads `BrowserGroupMatching.TabAware.RepositoryHosts`
- [`Get-BrowserTabAssignment`](Get-BrowserTabAssignment.md) - the one-to-one matching of URLs to tabs this plan uses
