# Application Module Configuration Guides

One configuration guide per exported function of the `Application` module, which covers installing and launching applications - package-manager installs, browsers, editors, and the WSL tab helpers.

The [Application module reference](../../../modules/application.md) is the authority on what each function *does*. These guides cover what to *configure* for it.

> [!TIP]
> Working through a whole module is what [WinuXConfigurator](../../winux-configurator.md) is for - point an AI assistant at it and it walks the table below with you, one decision at a time.

## Configurable Functions

| Function | Configuration keys | Guide |
| -------- | ------------------ | ----- |
| `Confirm-ExternalTool` | `ExternalTools`, `PackageManagers` | [Confirm-ExternalTool](Confirm-ExternalTool.md) |
| `Create-CondaEnvironments` | `BootstrapConfig.DataFiles.CondaEnvironments`, `CondaUpdateBase`, `PathTemplates.Projects.Self.Root`, `AutoEnvironmentVariables.Conda`, `BootstrapConfig.Steps` | [Create-CondaEnvironments](Create-CondaEnvironments.md) |
| `Deploy-VSCodeProfiles` | `VSCodeProfiles`, `BootstrapConfig.Steps` | [Deploy-VSCodeProfiles](Deploy-VSCodeProfiles.md) |
| `Export-VSCodeProfile` | `VSCodeProfiles` | [Export-VSCodeProfile](Export-VSCodeProfile.md) |
| `Find-BrowserTabForUrl` | `BrowserGroupMatching.TabAware.RepositoryHosts`, `BrowserGroupMatching.TabAware.TitleHints` | [Find-BrowserTabForUrl](Find-BrowserTabForUrl.md) |
| `Get-ExternalToolSettings` | `ExternalTools` | [Get-ExternalToolSettings](Get-ExternalToolSettings.md) |
| `Get-VSCodeProfileLocation` | `VSCodeProfiles.UserData` | [Get-VSCodeProfileLocation](Get-VSCodeProfileLocation.md) |
| `Get-VSCodeWorkspaceNames` | `PathTemplates.Projects.Self.VSCodeWorkspaces` | [Get-VSCodeWorkspaceNames](Get-VSCodeWorkspaceNames.md) |
| `Install-ChocolateyApps` | `BootstrapConfig.DataFiles`, `PackageManagers` | [Install-ChocolateyApps](Install-ChocolateyApps.md) |
| `Install-DotnetEf` | `DotnetEFVersion` | [Install-DotnetEf](Install-DotnetEf.md) |
| `Install-ScoopApps` | `BootstrapConfig.DataFiles`, `PackageManagers` | [Install-ScoopApps](Install-ScoopApps.md) |
| `Install-VSCodeLocalExtensions` | `VSCodeProfiles.Extensions` | [Install-VSCodeLocalExtensions](Install-VSCodeLocalExtensions.md) |
| `Install-WingetApps` | `BootstrapConfig.DataFiles` | [Install-WingetApps](Install-WingetApps.md) |
| `Open-Acrobat` | `AcrobatPdfGroups`, `PathTemplates` | [Open-Acrobat](Open-Acrobat.md) |
| `Open-Browser` | `BrowserGroups`, `Universal.DefaultBrowser`, `Universal.Browsers` (including `TabAware`) | [Open-Browser](Open-Browser.md) |
| `Open-NotepadPlusPlus` | `Universal.NotepadPlusPlusExe` | [Open-NotepadPlusPlus](Open-NotepadPlusPlus.md) |
| `Open-Obsidian` | `PathTemplates.ObsidianDirectory`, `Obsidian`, `AutoPathAdditions` | [Open-Obsidian](Open-Obsidian.md) |
| `Open-Steam` | `Universal.SteamExe` | [Open-Steam](Open-Steam.md) |
| `Open-VisualStudio` | `Universal.VisualStudio2026Exe`, `VisualStudioSolutions`, `PathTemplates.Projects` | [Open-VisualStudio](Open-VisualStudio.md) |
| `Open-VSCode` | `VSCodeProjects`, `PathTemplates.Projects` | [Open-VSCode](Open-VSCode.md) |
| `Open-VSCodeWorkspace` | `PathTemplates.Projects.Self.VSCodeWorkspaces` | [Open-VSCodeWorkspace](Open-VSCodeWorkspace.md) |
| `Open-WSLTab` | `DefaultWSLDistribution` | [Open-WSLTab](Open-WSLTab.md) |
| `Repair-BrowserGroupTab` | `Universal.Browsers.<Name>.Exe`, `Universal.Browsers.<Name>.NewTabArg`, `BrowserGroupMatching.BrowserProcessNames`, `BrowserGroupMatching.TabAware` | [Repair-BrowserGroupTab](Repair-BrowserGroupTab.md) |
| `Resolve-ExternalToolPackage` | `ExternalTools.Tools`, `PackageManagers` | [Resolve-ExternalToolPackage](Resolve-ExternalToolPackage.md) |
| `Resolve-VSCodeProfilesConfig` | `VSCodeProfiles` | [Resolve-VSCodeProfilesConfig](Resolve-VSCodeProfilesConfig.md) |
| `Show-ManualApps` | `ManualApps`, `BasePaths`, `ValidMachineTypes` | [Show-ManualApps](Show-ManualApps.md) |
| `Start-Application` | `Universal.<ConfigKey>` (the `*Exe` paths of the `ConfigPath` launchers) | [Start-Application](Start-Application.md) |
| `Start-Win11Debloat` | `BootstrapConfig.LocalScripts.Win11Debloat`, `PathTemplates.Projects.Self.Root`, `BootstrapConfig.Steps` | [Start-Win11Debloat](Start-Win11Debloat.md) |
| `Sync-Win11DebloatSettings` | `PathTemplates.Projects.Self.Root` | [Sync-Win11DebloatSettings](Sync-Win11DebloatSettings.md) |
| `Test-BrowserGroupAlreadyOpen` | `BrowserGroupMatching` | [Test-BrowserGroupAlreadyOpen](Test-BrowserGroupAlreadyOpen.md) |
| `Update-Win11DebloatVendor` | `PathTemplates.Projects.Self.Root` | [Update-Win11DebloatVendor](Update-Win11DebloatVendor.md) |

## Task Guides

Longer walkthroughs that cut across several functions and keys.

- [Add Browser Group](add-browser-group.md) - browser groups, nesting, unique names, search and per-browser selection

## Functions With No Configuration

These read no `Configuration.psd1` keys. Their guides record that fact and show how to call them.

[Complete-ObsidianWorkspaceLoad](Complete-ObsidianWorkspaceLoad.md), [ConvertFrom-VSCodeExtensionLine](ConvertFrom-VSCodeExtensionLine.md), [Enable-ObsidianCli](Enable-ObsidianCli.md), [Get-BrowserTabAssignment](Get-BrowserTabAssignment.md), [Get-BrowserTabRepairPlan](Get-BrowserTabRepairPlan.md), [Get-CondaPendingTerms](Get-CondaPendingTerms.md), [Get-ObsidianCliPath](Get-ObsidianCliPath.md), [Get-ObsidianExecutablePath](Get-ObsidianExecutablePath.md), [Get-ObsidianWorkspaceNames](Get-ObsidianWorkspaceNames.md), [Get-VSCodeCliPath](Get-VSCodeCliPath.md), [Get-VSCodeExecutablePath](Get-VSCodeExecutablePath.md), [Get-VSCodeInstalledExtensions](Get-VSCodeInstalledExtensions.md), [Get-VSCodeLocalExtensions](Get-VSCodeLocalExtensions.md), [Get-VSCodeProfileItems](Get-VSCodeProfileItems.md), [Install-ChocolateyPackageManager](Install-ChocolateyPackageManager.md), [Install-FromExecutable](Install-FromExecutable.md), [Install-PowerShellModules](Install-PowerShellModules.md), [Install-ScoopPackageManager](Install-ScoopPackageManager.md), [Invoke-Browser](Invoke-Browser.md), [Invoke-ExternalToolInstall](Invoke-ExternalToolInstall.md), [Invoke-ObsidianCli](Invoke-ObsidianCli.md), [Invoke-ObsidianWorkspaceLoad](Invoke-ObsidianWorkspaceLoad.md), [Merge-VSCodeExtensionList](Merge-VSCodeExtensionList.md), [Open-ClaudeDesktop](Open-ClaudeDesktop.md), [Open-DBeaver](Open-DBeaver.md), [Open-Discord](Open-Discord.md), [Open-Docker](Open-Docker.md), [Open-Outlook](Open-Outlook.md), [Open-Slack](Open-Slack.md), [Open-T3Code](Open-T3Code.md), [Open-TeamViewer](Open-TeamViewer.md), [Open-Terminal](Open-Terminal.md), [Open-VirtualBox](Open-VirtualBox.md), [Open-WhatsApp](Open-WhatsApp.md), [Start-FancyZones](Start-FancyZones.md), [Start-MicrosoftActivationScripts](Start-MicrosoftActivationScripts.md), [Start-ObsidianDetached](Start-ObsidianDetached.md), [Start-ProcessDetached](Start-ProcessDetached.md), [Start-VSCodeDetached](Start-VSCodeDetached.md), [Stop-PowerToysCompletely](Stop-PowerToysCompletely.md), [Test-ExternalTool](Test-ExternalTool.md), [Test-ProjectAlreadyOpen](Test-ProjectAlreadyOpen.md), [Update-CondaBase](Update-CondaBase.md), [Wait-BrowserWindowReady](Wait-BrowserWindowReady.md), [Wait-ObsidianCli](Wait-ObsidianCli.md)

## Related

- [Application module reference](../../../modules/application.md) - what each function does
- [Configuration reference](../../configuration-reference.md) - every key, section by section
- [Configuration overview](../../overview.md) - how the configuration system fits together
- [Fork Model](../../../contributing/fork-model.md) - why your values go in `Configuration.local.psd1`
- [WinuXConfigurator](../../winux-configurator.md) - AI-assisted walkthrough of every module
