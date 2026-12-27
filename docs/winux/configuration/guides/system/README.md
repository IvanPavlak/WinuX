# System Module Configuration Guides

One configuration guide per exported function of the `System` module, which covers the machine itself: registry-driven Windows settings, locale and keyboard, theme and wallpaper, taskbar, power, WSL provisioning, and symbolic links.

The [System module reference](../../../modules/system.md) is the authority on what each function *does*. These guides cover what to *configure* for it.

> [!TIP]
> Working through a whole module is what [WinuXConfigurator](../../winux-configurator.md) is for - point an AI assistant at it and it walks the table below with you, one decision at a time.

## Configurable Functions

| Function | Configuration keys | Guide |
| -------- | ------------------ | ----- |
| `Configure-NerdFont` | `DefaultNerdFont`, `NerdFonts`, `Universal.Fonts` | [Configure-NerdFont](Configure-NerdFont.md) |
| `Configure-NpmConfig` | `NpmRegistries`, `PathTemplates.NpmConfig` | [Configure-NpmConfig](Configure-NpmConfig.md) |
| `Configure-NuGetConfig` | `PathTemplates.NuGetConfig` | [Configure-NuGetConfig](Configure-NuGetConfig.md) |
| `Configure-Taskbar` | `HostnameToMachineType`, `TaskbarConfiguration`, `Universal.TaskbarPinFolder`, `PathTemplates.TaskbarLayoutFile` | [Configure-Taskbar](Configure-Taskbar.md) |
| `Configure-WSL` | `DefaultWSLDistribution`, `DefaultWSLUsername` | [Configure-WSL](Configure-WSL.md) |
| `Configure-WSLSSH` | `DefaultWSLDistribution` | [Configure-WSLSSH](Configure-WSLSSH.md) |
| `Copy-LanguageSettingsToSystem` | `SystemLanguageSettings`, `BootstrapConfig.Steps.SystemLanguageSettings`, `DefaultKeyboardLayoutSet` | [Copy-LanguageSettingsToSystem](Copy-LanguageSettingsToSystem.md) |
| `Determine-DotnetDependencies` | `DotnetProjectsSearchPath` | [Determine-DotnetDependencies](Determine-DotnetDependencies.md) |
| `Format-OnefetchPanel` | `TerminalGreeting.Onefetch.Style` | [Format-OnefetchPanel](Format-OnefetchPanel.md) |
| `Get-FastfetchLogoArgument` | `Universal.FastFetchImageLogo`, `PathTemplates.SymbolicLinks` | [Get-FastfetchLogoArgument](Get-FastfetchLogoArgument.md) |
| `Get-PinnedApps` | `BootstrapConfig.DataFiles` | [Get-PinnedApps](Get-PinnedApps.md) |
| `Initialize-OhMyPosh` | `Universal.OhMyPoshThemeFile` | [Initialize-OhMyPosh](Initialize-OhMyPosh.md) |
| `Initialize-PSReadLine` | `PSReadLine` | [Initialize-PSReadLine](Initialize-PSReadLine.md) |
| `Initialize-WSLEnvironment` | `DefaultWSLDistribution`, `Universal.OhMyPoshThemeFile` | [Initialize-WSLEnvironment](Initialize-WSLEnvironment.md) |
| `Invoke-Fastfetch` | `TerminalGreeting.Fastfetch` | [Invoke-Fastfetch](Invoke-Fastfetch.md) |
| `Invoke-Onefetch` | `TerminalGreeting.Onefetch` | [Invoke-Onefetch](Invoke-Onefetch.md) |
| `Rebuild-IconCache` | `Universal.IconCacheDb`, `Universal.IconCacheFolder` | [Rebuild-IconCache](Rebuild-IconCache.md) |
| `Rename-Machine` | `HostnameToMachineType` | [Rename-Machine](Rename-Machine.md) |
| `Report-KillAllSurvivors` | `Universal.VisibleWindowExclusions`, `KillAll.EverythingExclusions` | [Report-KillAllSurvivors](Report-KillAllSurvivors.md) |
| `Resolve-KillAllSteps` | `KillAll` | [Resolve-KillAllSteps](Resolve-KillAllSteps.md) |
| `Resolve-LanguageListPlan` | `KeyboardLayoutSets`, `KeyboardLayouts` | [Resolve-LanguageListPlan](Resolve-LanguageListPlan.md) |
| `Resolve-OhMyPoshTheme` | `Universal.OhMyPoshThemeFile` | [Resolve-OhMyPoshTheme](Resolve-OhMyPoshTheme.md) |
| `Resolve-SystemThemeSteps` | `SystemTheme` | [Resolve-SystemThemeSteps](Resolve-SystemThemeSteps.md) |
| `Resolve-TerminalGreetingSettings` | `TerminalGreeting` | [Resolve-TerminalGreetingSettings](Resolve-TerminalGreetingSettings.md) |
| `Resolve-VisibleWindowExclusions` | `Universal.VisibleWindowExclusions`, `KillAll.EverythingExclusions` | [Resolve-VisibleWindowExclusions](Resolve-VisibleWindowExclusions.md) |
| `Send-WakeOnLan` | `DefaultWakeOnLanMachine`, `WakeOnLanConfig` | [Send-WakeOnLan](Send-WakeOnLan.md) |
| `Set-AutoLock` | `AutoLock` | [Set-AutoLock](Set-AutoLock.md) |
| `Set-DisplayLanguage` | `DefaultDisplayLanguage`, `DisplayLanguages`, `DefaultKeyboardLayoutSet` | [Set-DisplayLanguage](Set-DisplayLanguage.md) |
| `Set-EnvironmentVariables` | `AutoEnvironmentVariables`, `AutoPathAdditions`, `BasePaths` | [Set-EnvironmentVariables](Set-EnvironmentVariables.md) |
| `Set-ExplorerOptions` | `ExplorerOptions` | [Set-ExplorerOptions](Set-ExplorerOptions.md) |
| `Set-KeyboardLayouts` | `DefaultKeyboardLayoutSet`, `KeyboardLayouts`, `KeyboardLayoutSets` | [Set-KeyboardLayouts](Set-KeyboardLayouts.md) |
| `Set-Locale` | `DefaultLocale`, `Locales` (with `Formats`) | [Set-Locale](Set-Locale.md) |
| `Set-LockScreenWallpaper` | `WallpaperDarkSettings`, `WallpaperLightSettings`, `PathTemplates.Projects.Self.Wallpapers` | [Set-LockScreenWallpaper](Set-LockScreenWallpaper.md) |
| `Set-PowerButtonActions` | `PowerButtonActions` | [Set-PowerButtonActions](Set-PowerButtonActions.md) |
| `Set-PowerPlan` | `PowerPlans` | [Set-PowerPlan](Set-PowerPlan.md) |
| `Set-SpecialFolders` | `BasePaths`, `SpecialFolders` | [Set-SpecialFolders](Set-SpecialFolders.md) |
| `Set-SystemTheme` | `Themes` | [Set-SystemTheme](Set-SystemTheme.md) |
| `Set-TaskbarSettings` | `TaskbarSettings` | [Set-TaskbarSettings](Set-TaskbarSettings.md) |
| `Set-VisualEffects` | `VisualEffects` | [Set-VisualEffects](Set-VisualEffects.md) |
| `Set-Wallpaper` | `WallpaperDarkSettings`, `WallpaperLightSettings`, `WallpaperStyles`, `PathTemplates.Projects.Self.Wallpapers` | [Set-Wallpaper](Set-Wallpaper.md) |
| `Set-WindowsUpdate` | `WindowsUpdate` | [Set-WindowsUpdate](Set-WindowsUpdate.md) |
| `Show-TerminalGreeting` | `TerminalGreeting` | [Show-TerminalGreeting](Show-TerminalGreeting.md) |
| `SymbolicLinkMaker` | `PathTemplates.SymbolicLinks`, `DefaultWSLDistribution` | [SymbolicLinkMaker](SymbolicLinkMaker.md) |
| `Sync-AppPins` | `BootstrapConfig.DataFiles` | [Sync-AppPins](Sync-AppPins.md) |
| `Terminate-AllBrowserProcesses` | `Universal.Browsers` | [Terminate-AllBrowserProcesses](Terminate-AllBrowserProcesses.md) |
| `Terminate-AllProcessesByName` | `Universal.TerminateProcessNames`, `Universal.VisibleWindowExclusions`, `KillAll.EverythingExclusions` | [Terminate-AllProcessesByName](Terminate-AllProcessesByName.md) |
| `Terminate-AllProcessesWithVisibleWindows` | `Universal.VisibleWindowExclusions`, `KillAll.EverythingExclusions`, `Universal.Browsers` | [Terminate-AllProcessesWithVisibleWindows](Terminate-AllProcessesWithVisibleWindows.md) |
| `Test-MachineOnline` | `WakeOnLanConfig` | [Test-MachineOnline](Test-MachineOnline.md) |
| `Test-PowerPlan` | `LaptopChassisTypes` | [Test-PowerPlan](Test-PowerPlan.md) |
| `Unpin-TaskbarApps` | `PathTemplates.TaskbarLayoutFile` | [Unpin-TaskbarApps](Unpin-TaskbarApps.md) |

## Task Guides

Longer walkthroughs that cut across several functions and keys.

- [Add Symbolic Link](add-symbolic-link.md) - link shapes, placeholders and the WSL cases

## Functions With No Configuration

These read no `Configuration.psd1` keys. Their guides record that fact and show how to call them.

[Add-WindowsFormsType](Add-WindowsFormsType.md), [Clear-TaskbarPins](Clear-TaskbarPins.md), [Close-BrowserWindows](Close-BrowserWindows.md), [Display-SystemLanguageSettings](Display-SystemLanguageSettings.md), [Enable-ClassicContextMenu](Enable-ClassicContextMenu.md), [Enable-DeveloperMode](Enable-DeveloperMode.md), [Get-BrowserTitlePattern](Get-BrowserTitlePattern.md), [Get-BrowserWindowsByTarget](Get-BrowserWindowsByTarget.md), [Get-ChassisType](Get-ChassisType.md), [Get-ConsoleWindowSize](Get-ConsoleWindowSize.md), [Get-InstalledApps](Get-InstalledApps.md), [Get-LanguageListDrift](Get-LanguageListDrift.md), [Get-ProcessLineage](Get-ProcessLineage.md), [Get-SymbolicLinkEntries](Get-SymbolicLinkEntries.md), [Get-TerminalCellSize](Get-TerminalCellSize.md), [Get-VisibleWindowProcess](Get-VisibleWindowProcess.md), [Get-WinGetInstalledApps](Get-WinGetInstalledApps.md), [Get-WinGetPinnedIds](Get-WinGetPinnedIds.md), [Import-TerminalIcons](Import-TerminalIcons.md), [Install-LanguagePack](Install-LanguagePack.md), [Invoke-Clear](Invoke-Clear.md), [Invoke-PackageManagerCommand](Invoke-PackageManagerCommand.md), [Invoke-ShellStartupSample](Invoke-ShellStartupSample.md), [Invoke-TerminalIconsFirstListing](Invoke-TerminalIconsFirstListing.md), [Invoke-TerminateWindowsTerminalTabsExit](Invoke-TerminateWindowsTerminalTabsExit.md), [Invoke-TerminateWindowsTerminalTabsIncludeCurrentCleanup](Invoke-TerminateWindowsTerminalTabsIncludeCurrentCleanup.md), [Invoke-UnelevatedCommand](Invoke-UnelevatedCommand.md), [Invoke-WinGetPackage](Invoke-WinGetPackage.md), [Kill-All](Kill-All.md), [List-Drives](List-Drives.md), [Measure-ShellStartup](Measure-ShellStartup.md), [New-SixelImage](New-SixelImage.md), [New-WindowsSymbolicLink](New-WindowsSymbolicLink.md), [New-WSLSymbolicLink](New-WSLSymbolicLink.md), [Read-ShellStartupTrace](Read-ShellStartupTrace.md), [Register-TerminalIconsLazyImport](Register-TerminalIconsLazyImport.md), [Reload-PowerShellProfile](Reload-PowerShellProfile.md), [Reload-WinuXModules](Reload-WinuXModules.md), [Remove-VirtualDesktops](Remove-VirtualDesktops.md), [Repair-RpcServer](Repair-RpcServer.md), [Repair-TerminalIconsThemeCache](Repair-TerminalIconsThemeCache.md), [Restart-Explorer](Restart-Explorer.md), [Restart-Machine](Restart-Machine.md), [Send-TerminalFontKey](Send-TerminalFontKey.md), [Set-CustomExecutionPolicy](Set-CustomExecutionPolicy.md), [Set-ShortcutAumid](Set-ShortcutAumid.md), [Show-PackageSummary](Show-PackageSummary.md), [Show-PinnedAppsWarning](Show-PinnedAppsWarning.md), [Terminate-WindowsTerminalTabs](Terminate-WindowsTerminalTabs.md), [Test-FastfetchPanelOverflow](Test-FastfetchPanelOverflow.md), [Test-RpcServerHealth](Test-RpcServerHealth.md), [Test-TerminalIconsCacheFile](Test-TerminalIconsCacheFile.md), [Test-WindowTitleMatch](Test-WindowTitleMatch.md), [Upgrade-All](Upgrade-All.md), [Wait-BrowserWindowsClosed](Wait-BrowserWindowsClosed.md), [Wait-ConsoleReflow](Wait-ConsoleReflow.md)

## Related

- [System module reference](../../../modules/system.md) - what each function does
- [Configuration reference](../../configuration-reference.md) - every key, section by section
- [Configuration overview](../../overview.md) - how the configuration system fits together
- [Fork Model](../../../contributing/fork-model.md) - why your values go in `Configuration.local.psd1`
- [WinuXConfigurator](../../winux-configurator.md) - AI-assisted walkthrough of every module
