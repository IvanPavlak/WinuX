# Helper Module Configuration Guides

One configuration guide per exported function of the `Helper` module, which covers the shared utilities everything else is built from: selection prompts, path and step resolution, retries, .NET and EF Core helpers, and the function reference tooling.

The [Helper module reference](../../../modules/helper.md) is the authority on what each function *does*. These guides cover what to *configure* for it.

> [!TIP]
> Working through a whole module is what [WinuXConfigurator](../../winux-configurator.md) is for - point an AI assistant at it and it walks the table below with you, one decision at a time.

## Configurable Functions

| Function | Configuration keys | Guide |
| -------- | ------------------ | ----- |
| `Backup-RepositoryItem` | `Backups.Retention` | [Backup-RepositoryItem](Backup-RepositoryItem.md) |
| `Clear-OldBackups` | `Backups.Retention` | [Clear-OldBackups](Clear-OldBackups.md) |
| `Confirm-ConfigValue` | caller-supplied | [Confirm-ConfigValue](Confirm-ConfigValue.md) |
| `DotnetPublish` | `PublishProject` (API keys, `Steps`), `PathTemplates.Projects`, `ProjectTerminals`, `Universal.Desktop` | [DotnetPublish](DotnetPublish.md) |
| `Expand-MenuGroups` | `WorkspaceActions` | [Expand-MenuGroups](Expand-MenuGroups.md) |
| `Expand-WorkspaceTemplates` | `WorkspaceActions`, `WorkspaceTemplates` | [Expand-WorkspaceTemplates](Expand-WorkspaceTemplates.md) |
| `Get-ConfigSetting` | caller-supplied | [Get-ConfigSetting](Get-ConfigSetting.md) |
| `Get-OrderedEntry` | caller-supplied | [Get-OrderedEntry](Get-OrderedEntry.md) |
| `Get-OrderedNames` | caller-supplied | [Get-OrderedNames](Get-OrderedNames.md) |
| `Get-PublishPathTokens` | `Universal.Desktop`, `BasePaths` | [Get-PublishPathTokens](Get-PublishPathTokens.md) |
| `Get-PublishProjectSettings` | `PublishProject.Defaults`, `PublishProject.Projects` | [Get-PublishProjectSettings](Get-PublishProjectSettings.md) |
| `Get-TranscriptSettings` | `Transcript` | [Get-TranscriptSettings](Get-TranscriptSettings.md) |
| `Get-VideoTranscript` | `Transcript` | [Get-VideoTranscript](Get-VideoTranscript.md) |
| `Invoke-GoogleTranslate` | `DefaultTranslateLanguages` | [Invoke-GoogleTranslate](Invoke-GoogleTranslate.md) |
| `List-Functions` | `FunctionDiscrepancyExclusions`, `ListFunctionsColors`, `PathTemplates.Projects.Self` | [List-Functions](List-Functions.md) |
| `Loading-Spinner` | `DefaultSpinner`, `LoadingSpinners` | [Loading-Spinner](Loading-Spinner.md) |
| `NpmRunBuild` | `PublishProject` (UI keys, `Steps`), `PathTemplates.Projects`, `ProjectTerminals`, `Universal.Desktop` | [NpmRunBuild](NpmRunBuild.md) |
| `Preview-LoadingSpinners` | `LoadingSpinners` | [Preview-LoadingSpinners](Preview-LoadingSpinners.md) |
| `Publish-Project` | `PublishProject`, `PathTemplates.Projects`, `ProjectTerminals`, `Universal.Desktop`, `BasePaths` | [Publish-Project](Publish-Project.md) |
| `Resolve-ProjectPath` | `ProjectTerminals`, `RepositoryGroups`, `Universal.GitHub`, `PathTemplates.Projects` | [Resolve-ProjectPath](Resolve-ProjectPath.md) |
| `Resolve-ProjectTerminalTab` | `ProjectTerminals`, `DefaultWSLDistribution` | [Resolve-ProjectTerminalTab](Resolve-ProjectTerminalTab.md) |
| `Resolve-PublishProjectPaths` | `PathTemplates.Projects`, `ProjectTerminals` | [Resolve-PublishProjectPaths](Resolve-PublishProjectPaths.md) |
| `Resolve-PublishProjectSteps` | `PublishProject.Steps` | [Resolve-PublishProjectSteps](Resolve-PublishProjectSteps.md) |
| `Resolve-RunProjectSteps` | `RunProject` | [Resolve-RunProjectSteps](Resolve-RunProjectSteps.md) |
| `Resolve-Selection` | `MenuPageSize`, `MenuOpenLevels` | [Resolve-Selection](Resolve-Selection.md) |
| `Resolve-WorkspaceTemplate` | `WorkspaceTemplates`, `WorkspaceActions` | [Resolve-WorkspaceTemplate](Resolve-WorkspaceTemplate.md) |
| `Run-Project` | `ProjectTerminals`, `RunnableProjectMappings` | [Run-Project](Run-Project.md) |
| `Show-FunctionDetails` | `ShowFunctionDetailsColors` | [Show-FunctionDetails](Show-FunctionDetails.md) |
| `Test-AdminPrivileges` | `AutoElevate` | [Test-AdminPrivileges](Test-AdminPrivileges.md) |
| `Test-ConfigValue` | caller-supplied | [Test-ConfigValue](Test-ConfigValue.md) |
| `Test-ManifestCompleteness` | `PathTemplates.Projects.Self.Modules` | [Test-ManifestCompleteness](Test-ManifestCompleteness.md) |
| `Test-WSLDistributionInstalled` | `DefaultWSLDistribution` | [Test-WSLDistributionInstalled](Test-WSLDistributionInstalled.md) |

## Functions With No Configuration

These read no `Configuration.psd1` keys. Their guides record that fact and show how to call them.

[BranchExists](BranchExists.md), [Cd-Desktop](Cd-Desktop.md), [Clear-PublishPackageFolder](Clear-PublishPackageFolder.md), [Close-WindowsTerminalTab](Close-WindowsTerminalTab.md), [Collect-BrowserUrls](Collect-BrowserUrls.md), [Complete-DeferredActions](Complete-DeferredActions.md), [Complete-StartupStage](Complete-StartupStage.md), [Convert-GlobalVariablesToParameters](Convert-GlobalVariablesToParameters.md), [ConvertTo-TranscriptText](ConvertTo-TranscriptText.md), [Countdown](Countdown.md), [Create-CenteredBorder](Create-CenteredBorder.md), [Create-Executable](Create-Executable.md), [Custom-ReadHost](Custom-ReadHost.md), [DotnetBuildAndRun](DotnetBuildAndRun.md), [DotnetRun](DotnetRun.md), [Expand-PublishName](Expand-PublishName.md), [Find-EfMigrationProjects](Find-EfMigrationProjects.md), [Find-EfStartupProject](Find-EfStartupProject.md), [Find-GitRoot](Find-GitRoot.md), [Find-Item](Find-Item.md), [Find-NpmBuildCandidates](Find-NpmBuildCandidates.md), [Find-PublishApiProjects](Find-PublishApiProjects.md), [Format-MenuView](Format-MenuView.md), [Format-PublishSummary](Format-PublishSummary.md), [Get-DatabaseTypeFromProject](Get-DatabaseTypeFromProject.md), [Get-DbContextFromSnapshot](Get-DbContextFromSnapshot.md), [Get-DbContextsFromProject](Get-DbContextsFromProject.md), [Get-DocsReferenceMarker](Get-DocsReferenceMarker.md), [Get-DotnetVersionFromTFM](Get-DotnetVersionFromTFM.md), [Get-EfCoreDbContexts](Get-EfCoreDbContexts.md), [Get-EfCurrentDatabaseType](Get-EfCurrentDatabaseType.md), [Get-EfMigrations](Get-EfMigrations.md), [Get-FilteredParams](Get-FilteredParams.md), [Get-FunctionFileBundle](Get-FunctionFileBundle.md), [Get-MenuRow](Get-MenuRow.md), [Get-NpmBuildScripts](Get-NpmBuildScripts.md), [Get-NpmScriptPattern](Get-NpmScriptPattern.md), [Get-PowerShellFunctionDependencies](Get-PowerShellFunctionDependencies.md), [Get-PublishPartVersion](Get-PublishPartVersion.md), [Get-PublishUiProfiles](Get-PublishUiProfiles.md), [Get-PubxmlBuildConfiguration](Get-PubxmlBuildConfiguration.md), [Get-PubxmlEnvironmentName](Get-PubxmlEnvironmentName.md), [Get-PubxmlPublishMethod](Get-PubxmlPublishMethod.md), [Get-PwshPath](Get-PwshPath.md), [Get-RepositoryName](Get-RepositoryName.md), [Get-RepositoryPath](Get-RepositoryPath.md), [Get-RpcRetryPolicy](Get-RpcRetryPolicy.md), [Get-ShellProcessName](Get-ShellProcessName.md), [Get-TargetTerminalWindow](Get-TargetTerminalWindow.md), [Get-TerminalTabSnapshot](Get-TerminalTabSnapshot.md), [Get-TranscriptFileName](Get-TranscriptFileName.md), [Get-TranscriptHeader](Get-TranscriptHeader.md), [Get-TranscriptStats](Get-TranscriptStats.md), [Get-TranscriptToolError](Get-TranscriptToolError.md), [Get-UniqueLabel](Get-UniqueLabel.md), [Get-WindowsTerminalTabTitles](Get-WindowsTerminalTabTitles.md), [Get-WindowsTerminalWindow](Get-WindowsTerminalWindow.md), [Get-WinuXCachePath](Get-WinuXCachePath.md), [Get-WindowTitleCandidates](Get-WindowTitleCandidates.md), [Initialize-Directory](Initialize-Directory.md), [Install-PublishUiDependencies](Install-PublishUiDependencies.md), [Invoke-DotnetPublishCommand](Invoke-DotnetPublishCommand.md), [Invoke-NpmBuildCommand](Invoke-NpmBuildCommand.md), [Invoke-NpmInstallCommand](Invoke-NpmInstallCommand.md), [Invoke-ProcessWithTimeout](Invoke-ProcessWithTimeout.md), [Invoke-PublishApiPart](Invoke-PublishApiPart.md), [Invoke-PublishUiPart](Invoke-PublishUiPart.md), [Invoke-RerunLastCommandExit](Invoke-RerunLastCommandExit.md), [Invoke-WithOptionalRetry](Invoke-WithOptionalRetry.md), [Invoke-WithRetry](Invoke-WithRetry.md), [List-AvailableColors](List-AvailableColors.md), [New-PublishArchive](New-PublishArchive.md), [New-WaitClock](New-WaitClock.md), [NpmInstallAndStart](NpmInstallAndStart.md), [ProcessGroupRecursive](ProcessGroupRecursive.md), [Read-MenuSelection](Read-MenuSelection.md), [Refresh-BrowserTabs](Refresh-BrowserTabs.md), [Register-DeferredAction](Register-DeferredAction.md), [Remove-PrunedAppSettings](Remove-PrunedAppSettings.md), [ReRun-LastCommand](ReRun-LastCommand.md), [Resolve-EfMigrationDbContext](Resolve-EfMigrationDbContext.md), [Resolve-HostingTerminalTab](Resolve-HostingTerminalTab.md), [Resolve-MenuAnswer](Resolve-MenuAnswer.md), [Resolve-NpmInstallCommand](Resolve-NpmInstallCommand.md), [Resolve-PublishPackageLayout](Resolve-PublishPackageLayout.md), [Resolve-PublishUiBuild](Resolve-PublishUiBuild.md), [Resolve-Steps](Resolve-Steps.md), [Resolve-TranscriptTrack](Resolve-TranscriptTrack.md), [Restore-ShellPrompt](Restore-ShellPrompt.md), [Save-PublishPackage](Save-PublishPackage.md), [Select-PublishApiProject](Select-PublishApiProject.md), [Select-PublishProfiles](Select-PublishProfiles.md), [Select-PublishUiBuildCommand](Select-PublishUiBuildCommand.md), [Select-PublishUiFolder](Select-PublishUiFolder.md), [Select-WindowsTerminalTab](Select-WindowsTerminalTab.md), [Show-Image](Show-Image.md), [Split-ConsoleText](Split-ConsoleText.md), [Split-MenuSection](Split-MenuSection.md), [Step-MenuState](Step-MenuState.md), [Test-AppNotInstalled](Test-AppNotInstalled.md), [Test-HasEfCoreDesign](Test-HasEfCoreDesign.md), [Test-InteractiveSession](Test-InteractiveSession.md), [Test-MenuKeyInput](Test-MenuKeyInput.md), [Test-NpmDependenciesCurrent](Test-NpmDependenciesCurrent.md), [Test-PublishOutput](Test-PublishOutput.md), [Test-PublishUiRequire](Test-PublishUiRequire.md), [Test-RegistryValue](Test-RegistryValue.md), [Test-RpcUnavailableError](Test-RpcUnavailableError.md), [Test-StartupStage](Test-StartupStage.md), [Test-TcpPortReachable](Test-TcpPortReachable.md), [Test-WindowTitleCandidates](Test-WindowTitleCandidates.md), [Test-WSLEnabled](Test-WSLEnabled.md), [Update-SessionPath](Update-SessionPath.md), [Wait-Until](Wait-Until.md), [Write-ManualInstructionsToDesktop](Write-ManualInstructionsToDesktop.md), [Write-PublishPartOutput](Write-PublishPartOutput.md)

## Related

- [Helper module reference](../../../modules/helper.md) - what each function does
- [Configuration reference](../../configuration-reference.md) - every key, section by section
- [Configuration overview](../../overview.md) - how the configuration system fits together
- [Fork Model](../../../contributing/fork-model.md) - why your values go in `Configuration.local.psd1`
- [WinuXConfigurator](../../winux-configurator.md) - AI-assisted walkthrough of every module
