#Requires -Modules Pester

BeforeAll {
	$script:OriginalMachineSpecificPaths = $global:MachineSpecificPaths
	$script:OriginalConfiguration = $global:Configuration

	$ModuleRoot = (Get-RepositoryPath).Modules
	$BootstrapFunctionsPath = Join-Path $ModuleRoot "Bootstrap\Functions"
	. "$BootstrapFunctionsPath\Bootstrap.ps1"
	# Dot-source the personal-steps runner so it exists to Mock even in sessions whose imported
	# Bootstrap module predates the Invoke-PersonalSteps export.
	. "$BootstrapFunctionsPath\Invoke-PersonalSteps.ps1"
	# The questions of the run and the PATH refresh, likewise.
	. "$BootstrapFunctionsPath\Request-BootstrapAnswers.ps1"
	. "$ModuleRoot\Helper\Functions\Update-SessionPath.ps1"
	# Bootstrap gates its steps through Resolve-BootstrapSteps (which delegates to the
	# shared Resolve-Steps).
	. "$ModuleRoot\Helper\Functions\Resolve-Steps.ps1"
	. "$BootstrapFunctionsPath\Resolve-BootstrapSteps.ps1"
	# Bootstrap gates the package-manager steps through Resolve-PackageManagers; dot-source it so it
	# exists to Mock even in sessions whose imported Bootstrap module predates the export.
	. "$BootstrapFunctionsPath\Resolve-PackageManagers.ps1"
	# Bootstrap reads the repository scope through Resolve-RepositoryUpdateScope; dot-sourced so
	# it exists even in sessions whose imported Bootstrap module predates the export. Left
	# unmocked on purpose - the scope shapes are exactly what these tests are about.
	. "$BootstrapFunctionsPath\Resolve-RepositoryUpdateScope.ps1"
	# The opt-in Obsidian CLI step; dot-sourced so it exists to Mock in every session.
	. "$ModuleRoot\Application\Functions\Enable-ObsidianCli.ps1"
	# The opt-in AI artifacts step; dot-sourced so it exists to Mock even in sessions whose
	# imported AI module predates the export.
	. "$ModuleRoot\AI\Functions\Deploy-AiArtifacts.ps1"
	# The schema check Bootstrap runs first (deprecation warnings), likewise.
	. "$ModuleRoot\Configuration\Functions\Test-ConfigurationSchema.ps1"
	# The opt-in AI marketplaces step, likewise.
	. "$ModuleRoot\AI\Functions\Deploy-AiMarketplaces.ps1"
	# The opt-in AI MCP servers step, likewise.
	. "$ModuleRoot\AI\Functions\Deploy-AiMcpServers.ps1"
	# The opt-in VS Code profiles step, likewise.
	. "$ModuleRoot\Application\Functions\Deploy-VSCodeProfiles.ps1"
	# The startup tasks step, on by default; dot-sourced so it exists to Mock in every session.
	# It must ALWAYS be mocked here: unmocked, a Bootstrap run would register real scheduled tasks.
	. "$BootstrapFunctionsPath\Set-StartupTasks.ps1"
	# The login items step, on by default; unmocked it would write to the real Run key.
	. "$BootstrapFunctionsPath\Set-LoginItems.ps1"
	# The opt-in sign-in screen copy of the language settings; dot-sourced so it exists to Mock
	# even in sessions whose imported System module predates the export.
	. "$ModuleRoot\System\Functions\Copy-LanguageSettingsToSystem.ps1"
	# The package steps and their summary, likewise: Bootstrap calls them with -PassThru.
	. "$ModuleRoot\Application\Functions\Install-WingetApps.ps1"
	. "$ModuleRoot\Application\Functions\Install-ChocolateyApps.ps1"
	. "$ModuleRoot\System\Functions\Upgrade-All.ps1"
	. "$ModuleRoot\System\Functions\Show-PackageSummary.ps1"
	# Unmocked it would read the real registry.
	. "$ModuleRoot\Application\Functions\Show-ManualApps.ps1"
}

AfterAll {
	$global:MachineSpecificPaths = $script:OriginalMachineSpecificPaths
	$global:Configuration = $script:OriginalConfiguration
	$global:startTime = $null
}

Describe "Bootstrap" {
	BeforeEach {
		$global:MachineSpecificPaths = @{ Projects = @{ Self = @{ Root = 'C:\Repo\WinuX' } } }
		$global:Configuration = @{
			DefaultLocale            = 'en-US'
			DefaultDisplayLanguage   = 'en-US'
			DefaultKeyboardLayoutSet = 'US'
			DefaultNerdFont          = 'JetBrainsMono'
		}
		$global:startTime = $null

		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Invoke-PersonalSteps { }
		Mock Request-BootstrapAnswers { @{} }
		Mock Update-SessionPath { }
		Mock Test-AdminPrivileges { }
		Mock Start-Logging { $global:startTime = Get-Date }
		Mock Stop-Logging { }
		Mock Load-PathConfiguration { @{ Ok = $true } }
		Mock Initialize-Configuration { }
		Mock Rename-Machine { }
		Mock Start-MicrosoftActivationScripts { }
		Mock Start-Win11Debloat { }
		Mock Update-Repositories { }
		Mock Set-CustomExecutionPolicy { }
		Mock Enable-DeveloperMode { }
		Mock Enable-ClassicContextMenu { }
		Mock Set-PowerPlan { }
		Mock Set-PowerButtonActions { }
		Mock Set-AutoLock { }
		Mock Set-WindowsUpdate { }
		Mock Set-SystemTheme { param([switch]$Auto, [switch]$KeepTerminalOpen) }
		$script:LanguageSteps = [System.Collections.Generic.List[string]]::new()
		Mock Set-Locale { $script:LanguageSteps.Add("Locale") }
		Mock Set-DisplayLanguage { $script:LanguageSteps.Add("DisplayLanguage") }
		Mock Set-KeyboardLayouts { $script:LanguageSteps.Add("KeyboardLayouts") }
		Mock Copy-LanguageSettingsToSystem { $script:LanguageSteps.Add("SystemLanguageSettings") }
		Mock Display-SystemLanguageSettings { }
		Mock Configure-NerdFont { }
		Mock Install-PowerShellModules { }
		Mock Set-SpecialFolders { }
		Mock Restart-Explorer { }
		Mock Configure-WSL { }
		# All three in play by default, so the step-toggle tests below exercise the toggles alone.
		Mock Resolve-PackageManagers { @('WinGet', 'Scoop', 'Chocolatey') }
		Mock Install-WinGetPackageManager { }
		Mock Install-WinGetApps { }
		Mock Install-ScoopPackageManager { }
		Mock Install-ScoopApps { }
		Mock Install-ChocolateyPackageManager { }
		Mock Install-ChocolateyApps { }
		Mock Upgrade-All { }
		Mock Show-PackageSummary { }
		Mock Show-ManualApps { }
		Mock Install-DotnetEF { }
		Mock Set-EnvironmentVariables { }
		Mock Create-CondaEnvironments { }
		Mock Configure-NuGetConfig { }
		Mock Configure-NpmConfig { }
		Mock Configure-Taskbar { }
		Mock Initialize-WSLEnvironment { }
		Mock SymbolicLinkMaker { }
		Mock Set-StartupTasks { }
		Mock Set-LoginItems { }
		Mock Configure-WSLSSH { }
		Mock Set-ItemProperty { }
		Mock Restart-Machine { }
		Mock Enable-ObsidianCli { }
		Mock Deploy-AiArtifacts { }
		Mock Test-ConfigurationSchema { }
		Mock Deploy-AiMarketplaces { }
		Mock Deploy-AiMcpServers { }
		Mock Resolve-AiProfile { @{ Enabled = $false; Name = '' } }
		Mock Initialize-AiProfile { }
		Mock Deploy-VSCodeProfiles { }
	}

	It "reports a missing git identity as restored only when git <Outcome> it" -ForEach @(
		@{ Outcome = "saves"; ExitCode = 0; Restored = 2; Errors = 0 }
		@{ Outcome = "cannot save"; ExitCode = 255; Restored = 0; Errors = 2 }
	) {
		$global:MachineType = 'Laptop'
		$global:Configuration.GitConfig = @{ UserName = 'Your Name'; UserEmail = 'you@example.com' }
		$script:SaveExitCode = $ExitCode
		# Reading (three arguments) finds nothing; writing (four) ends as the case says.
		Mock git { $global:LASTEXITCODE = if ($args.Count -gt 3) { $script:SaveExitCode } else { 1 } }

		Bootstrap

		Should -Invoke git -Times 2 -Exactly -ParameterFilter { $args.Count -eq 4 }
		Should -Invoke Write-LogWarning -Times $Restored -Exactly -ParameterFilter { $Message -like "*restored from configuration*" }
		Should -Invoke Write-LogError -Times $Errors -Exactly -ParameterFilter { $Message -like "*could not be restored from configuration*" }
	}

	It "keeps the AI profile sign-ins off by default and only names Initialize-AiProfile, so a run stays unattended" {
		$global:MachineType = 'Laptop'
		Mock Resolve-AiProfile { @{ Enabled = $true; Name = 'Personal' } }

		Bootstrap

		Should -Invoke Initialize-AiProfile -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*Initialize-AiProfile*AiProfileInit*" }
	}

	It "walks the AI profile sign-ins when BootstrapConfig.Steps.AiProfileInit is on and a profile is active" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ AiProfileInit = $true } }
		Mock Resolve-AiProfile { @{ Enabled = $true; Name = 'Personal' } }

		Bootstrap

		Should -Invoke Initialize-AiProfile -Times 1 -Exactly
	}

	It "neither walks nor names the sign-ins without an active AI profile" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ AiProfileInit = $true } }
		Mock Resolve-AiProfile { @{ Enabled = $false; Name = '' } }

		Bootstrap

		Should -Invoke Initialize-AiProfile -Times 0
		Should -Invoke Write-LogWarning -Times 0 -ParameterFilter { $Message -like "*Initialize-AiProfile*" }
	}

	It "runs initial-setup steps and leaves the repository update off until it is opted into" {
		$global:MachineType = 'Laptop'

		Bootstrap -WithInitialSetup

		Should -Invoke Rename-Machine -Times 1 -Exactly
		Should -Invoke Update-Repositories -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "Repository update skipped - opt in via BootstrapConfig.Steps.RepositoryUpdate" }
		Should -Invoke Set-SystemTheme -Times 1 -Exactly -ParameterFilter { $Auto -and $KeepTerminalOpen }
	}

	It "keeps MAS and Win11Debloat off by default even with -WithInitialSetup (opt-in steps)" {
		$global:MachineType = 'Laptop'

		Bootstrap -WithInitialSetup

		Should -Invoke Start-MicrosoftActivationScripts -Times 0
		Should -Invoke Start-Win11Debloat -Times 0
	}

	It "runs MAS and Win11Debloat when BootstrapConfig.Steps enables them" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ MicrosoftActivationScripts = $true; Win11Debloat = $true } }

		Bootstrap -WithInitialSetup

		Should -Invoke Start-MicrosoftActivationScripts -Times 1 -Exactly
		Should -Invoke Start-Win11Debloat -Times 1 -Exactly
	}

	It "keeps the other opt-in steps off by default (DeveloperMode, ClassicContextMenu, NuGetConfig, NpmConfig, AiArtifacts, AiMarketplaces, AiMcpServers, ObsidianCli, VSCodeProfiles, LockedStartLayout)" {
		$global:MachineType = 'Laptop'

		Bootstrap

		Should -Invoke Enable-DeveloperMode -Times 0
		Should -Invoke Enable-ClassicContextMenu -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "Classic context menu skipped - opt in via BootstrapConfig.Steps.ClassicContextMenu" }
		Should -Invoke Configure-NuGetConfig -Times 0
		Should -Invoke Configure-NpmConfig -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "npm config skipped - opt in via BootstrapConfig.Steps.NpmConfig" }
		Should -Invoke Enable-ObsidianCli -Times 0
		Should -Invoke Deploy-AiArtifacts -Times 0
		Should -Invoke Deploy-AiMarketplaces -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "AI marketplaces skipped - opt in via BootstrapConfig.Steps.AiMarketplaces" }
		Should -Invoke Deploy-AiMcpServers -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "AI MCP servers skipped - opt in via BootstrapConfig.Steps.AiMcpServers" }
		Should -Invoke Deploy-VSCodeProfiles -Times 0
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -eq "VS Code profiles skipped - opt in via BootstrapConfig.Steps.VSCodeProfiles" }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Name -eq 'LockedStartLayout' }
	}

	It "runs the opt-in steps when BootstrapConfig.Steps enables them" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ DeveloperMode = $true; ClassicContextMenu = $true; NuGetConfig = $true; NpmConfig = $true; AiArtifacts = $true; AiMarketplaces = $true; AiMcpServers = $true; ObsidianCli = $true; VSCodeProfiles = $true; LockedStartLayout = $true } }

		Bootstrap

		Should -Invoke Enable-DeveloperMode -Times 1 -Exactly
		Should -Invoke Enable-ClassicContextMenu -Times 1 -Exactly
		Should -Invoke Configure-NuGetConfig -Times 1 -Exactly
		Should -Invoke Configure-NpmConfig -Times 1 -Exactly
		Should -Invoke Enable-ObsidianCli -Times 1 -Exactly -ParameterFilter { $CreateIfMissing }
		Should -Invoke Deploy-AiArtifacts -Times 1 -Exactly
		Should -Invoke Deploy-AiMarketplaces -Times 1 -Exactly
		Should -Invoke Deploy-AiMcpServers -Times 1 -Exactly
		Should -Invoke Deploy-VSCodeProfiles -Times 1 -Exactly
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'LockedStartLayout' }
	}

	It "registers the startup tasks by default, with no switch of its own" {
		$global:MachineType = 'Laptop'

		Bootstrap

		Should -Invoke Set-StartupTasks -Times 1 -Exactly -ParameterFilter { -not $List -and -not $Remove }
	}

	It "skips the startup tasks when BootstrapConfig.Steps.StartupTasks is off, and says so" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ StartupTasks = $false } }

		Bootstrap

		Should -Invoke Set-StartupTasks -Times 0 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*BootstrapConfig.Steps.StartupTasks*" }
		Should -Invoke SymbolicLinkMaker -Times 1 -Exactly
	}

	It "skips the startup tasks with -Skip StartupTasks" {
		$global:MachineType = 'Laptop'

		Bootstrap -Skip StartupTasks

		Should -Invoke Set-StartupTasks -Times 0 -Exactly
	}

	It "honours a machine-type map for the startup tasks step" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ StartupTasks = @{ Default = $true; Test = $false } } }

		Bootstrap

		Should -Invoke Set-StartupTasks -Times 0 -Exactly
	}

	It "adds the login items by default, with no switch of its own" {
		$global:MachineType = 'Laptop'

		Bootstrap

		Should -Invoke Set-LoginItems -Times 1 -Exactly -ParameterFilter { -not $List -and -not $DryRun }
	}

	It "skips the login items when BootstrapConfig.Steps.LoginItems is off, and says so" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ LoginItems = $false } }

		Bootstrap

		Should -Invoke Set-LoginItems -Times 0 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*BootstrapConfig.Steps.LoginItems*" }
	}

	It "skips the login items with -Skip LoginItems" {
		$global:MachineType = 'Laptop'

		Bootstrap -Skip LoginItems

		Should -Invoke Set-LoginItems -Times 0 -Exactly
	}

	It "checks the configuration schema once before the steps run" {
		$global:MachineType = 'Laptop'

		Bootstrap

		Should -Invoke Test-ConfigurationSchema -Times 1 -Exactly
	}

	It "skips a default-on step when -Skip forces it off" {
		$global:MachineType = 'Laptop'

		Bootstrap -Skip PowerPlan

		Should -Invoke Set-PowerPlan -Times 0
		Should -Invoke Set-PowerButtonActions -Times 1 -Exactly
		Should -Invoke Set-AutoLock -Times 1 -Exactly -ParameterFilter { $Auto }
		Should -Invoke Set-WindowsUpdate -Times 1 -Exactly -ParameterFilter { $Auto }
	}

	It "skips a config-disabled step (plain boolean in Steps)" {
		$global:MachineType = 'Laptop'
		# WinGetApps defaults ON, so switching it off here proves the config was actually read.
		# UpgradeAll would not: it defaults OFF, so the assertion would hold either way.
		$global:Configuration.BootstrapConfig = @{ Steps = @{ WinGetApps = $false } }

		Bootstrap

		Should -Invoke Install-WinGetApps -Times 0
		Should -Invoke Install-ScoopApps -Times 1 -Exactly
	}

	It "installs only the package managers that are in play" {
		$global:MachineType = 'Laptop'
		Mock Resolve-PackageManagers { @('WinGet') }

		Bootstrap

		Should -Invoke Install-WinGetPackageManager -Times 1 -Exactly
		Should -Invoke Install-WinGetApps -Times 1 -Exactly
		Should -Invoke Install-ScoopPackageManager -Times 0
		Should -Invoke Install-ScoopApps -Times 0
		Should -Invoke Install-ChocolateyPackageManager -Times 0
		Should -Invoke Install-ChocolateyApps -Times 0
	}

	It "does not install a package manager an enabled step asks for when it is not in play" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ ScoopApps = $true } }
		Mock Resolve-PackageManagers { @('WinGet') }

		Bootstrap

		Should -Invoke Install-ScoopPackageManager -Times 0
		Should -Invoke Install-ScoopApps -Times 0
	}

	It "installs no package manager when none is in play" {
		$global:MachineType = 'Laptop'
		Mock Resolve-PackageManagers { @() }

		Bootstrap

		Should -Invoke Install-WinGetPackageManager -Times 0
		Should -Invoke Install-ScoopPackageManager -Times 0
		Should -Invoke Install-ChocolateyPackageManager -Times 0
		# Nothing installed means nothing to upgrade either.
		Should -Invoke Upgrade-All -Times 0
	}

	It "hands the resolved managers to Upgrade-All instead of letting it resolve again" {
		$global:MachineType = 'Laptop'
		# UpgradeAll is opt-in, so it has to be switched on for the step to run at all.
		$global:Configuration.BootstrapConfig = @{ Steps = @{ UpgradeAll = $true } }
		Mock Resolve-PackageManagers { @('WinGet', 'Scoop') }

		Bootstrap

		Should -Invoke Upgrade-All -Times 1 -Exactly -ParameterFilter {
			$PackageManager.Count -eq 2 -and $PackageManager -contains 'WinGet' -and $PackageManager -contains 'Scoop'
		}
	}

	It "shows one summary with the results of every package step" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ UpgradeAll = $true } }
		Mock Install-WinGetApps { [pscustomobject]@{ App = 'a' } } -ParameterFilter { $PassThru }
		Mock Install-ChocolateyApps { [pscustomobject]@{ App = 'b' } } -ParameterFilter { $PassThru }
		Mock Upgrade-All { [pscustomobject]@{ App = 'c' } } -ParameterFilter { $PassThru }

		Bootstrap

		Should -Invoke Show-PackageSummary -Times 1 -Exactly
		Should -Invoke Show-PackageSummary -Times 1 -Exactly -ParameterFilter { ($Result.App -join ',') -eq 'a,b,c' }
	}

	It "names the missing manual apps once, after the package summary" {
		$global:MachineType = 'Laptop'
		$script:EndOfRun = [System.Collections.Generic.List[string]]::new()
		Mock Show-PackageSummary { $script:EndOfRun.Add('summary') }
		Mock Show-ManualApps { $script:EndOfRun.Add('manual') }
		Mock Restart-Machine { $script:EndOfRun.Add('restart') }

		Bootstrap

		$script:EndOfRun -join ',' | Should -Be 'summary,manual,restart'
	}

	It "passes the machine type's group to Update-Repositories -Group" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{
			Steps                 = @{ RepositoryUpdate = $true }
			RepositoryUpdateScope = @{ Default = 'All'; Test = 'Private' }
		}

		Bootstrap

		Should -Invoke Rename-Machine -Times 0
		Should -Invoke Update-Repositories -Times 1 -Exactly -ParameterFilter { $Group -contains 'Private' -and $Quiet }
		Should -Invoke Set-SystemTheme -Times 1 -Exactly -ParameterFilter { $Auto -and $KeepTerminalOpen }
	}

	It "uses Update-Repositories -All when the resolved scope is All" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{
			Steps                 = @{ RepositoryUpdate = $true }
			RepositoryUpdateScope = @{ Default = 'All' }
		}

		Bootstrap

		Should -Invoke Update-Repositories -Times 1 -Exactly -ParameterFilter { $All -and $Quiet }
	}

	It "splits a comma-separated scope into several groups" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{
			Steps                 = @{ RepositoryUpdate = $true }
			RepositoryUpdateScope = @{ Test = 'Work, Private' }
		}

		Bootstrap

		Should -Invoke Update-Repositories -Times 1 -Exactly -ParameterFilter {
			$Group.Count -eq 2 -and $Group[0] -eq 'Work' -and $Group[1] -eq 'Private'
		}
	}

	It "accepts an array scope as well as a string" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{
			Steps                 = @{ RepositoryUpdate = $true }
			RepositoryUpdateScope = @{ Test = @('Work', 'Private') }
		}

		Bootstrap

		Should -Invoke Update-Repositories -Times 1 -Exactly -ParameterFilter {
			$Group.Count -eq 2 -and $Group[0] -eq 'Work' -and $Group[1] -eq 'Private'
		}
	}

	It "honours -Skip RepositoryUpdate over an enabled step" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ RepositoryUpdate = $true } }

		Bootstrap -Skip RepositoryUpdate

		Should -Invoke Update-Repositories -Times 0
	}

	It "skips WSL steps when BootstrapConfig.Steps.WSL disables them for the machine type" {
		$global:MachineType = 'Test'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ WSL = @{ Default = $true; Test = $false } } }

		Bootstrap

		Should -Invoke Configure-WSL -Times 0
		Should -Invoke Initialize-WSLEnvironment -Times 0
		Should -Invoke Configure-WSLSSH -Times 0
		Should -Invoke SymbolicLinkMaker -Times 1 -Exactly
		Should -Invoke Update-Repositories -Times 0
	}

	It "runs WSL steps when Steps.WSL does not cover the machine type and has no Default" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ WSL = @{ Test = $false } } }

		Bootstrap

		Should -Invoke Configure-WSL -Times 1 -Exactly
		Should -Invoke Initialize-WSLEnvironment -Times 1 -Exactly
		Should -Invoke Configure-WSLSSH -Times 1 -Exactly
	}

	It "runs the language steps keyboard first, passing the default layout set as -LayoutSet" {
		$global:MachineType = 'Laptop'
		$global:Configuration.BootstrapConfig = @{ Steps = @{ SystemLanguageSettings = $true } }

		Bootstrap

		($script:LanguageSteps -join ',') | Should -Be "KeyboardLayouts,Locale,DisplayLanguage,SystemLanguageSettings"
		Should -Invoke Set-KeyboardLayouts -Times 1 -Exactly -ParameterFilter { $LayoutSet -eq 'US' }
		Should -Invoke Set-Locale -Times 1 -Exactly -ParameterFilter { $Locale -eq 'en-US' }
		Should -Invoke Set-DisplayLanguage -Times 1 -Exactly -ParameterFilter { $Language -eq 'en-US' }
	}

	It "keeps the sign-in screen copy of the language settings off by default and says so" {
		$global:MachineType = 'Laptop'

		Bootstrap

		Should -Invoke Copy-LanguageSettingsToSystem -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*BootstrapConfig.Steps.SystemLanguageSettings*" }
	}

	It "runs the fork-defined personal steps via Invoke-PersonalSteps" {
		$global:MachineType = 'Test'

		Bootstrap

		Should -Invoke Invoke-PersonalSteps -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -eq 'Bootstrap completed' }
	}

	It "finishes with an error instead of success when personal steps failed, and still completes the run" {
		$global:MachineType = 'Test'
		Mock Invoke-PersonalSteps { 'Install-MyTool'; 'C:\Dev\MyRepo\install.ps1' }

		Bootstrap

		Should -Invoke Write-LogSuccess -Times 0 -ParameterFilter { $Message -eq 'Bootstrap completed' }
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*Install-MyTool*' -and $Message -like '*MyRepo*' }
		Should -Invoke Restart-Machine -Times 1 -Exactly
	}

	It "asks every question before the first step and hands each answer to its step" {
		$global:MachineType = 'Laptop'
		$script:Order = [System.Collections.Generic.List[string]]::new()
		Mock Request-BootstrapAnswers { $script:Order.Add('Questions'); @{ 'Start-Win11Debloat' = @{ Selection = "Don't debloat" }; 'Restart-Machine' = @{ Selection = 'No' } } }
		Mock Initialize-Configuration { $script:Order.Add('Initialize') }
		Mock Start-Win11Debloat { $script:Order.Add('Win11Debloat') }

		Bootstrap -WithInitialSetup -Include Win11Debloat

		$script:Order | Should -Be @('Initialize', 'Questions', 'Win11Debloat')
		Should -Invoke Request-BootstrapAnswers -Times 1 -Exactly -ParameterFilter { $WithInitialSetup }
		Should -Invoke Start-Win11Debloat -Times 1 -Exactly -ParameterFilter { $Selection -eq "Don't debloat" }
		Should -Invoke Restart-Machine -Times 1 -Exactly -ParameterFilter { $Selection -eq 'No' }
		Should -Invoke Invoke-PersonalSteps -Times 1 -Exactly -ParameterFilter { $Answers.ContainsKey('Restart-Machine') }
	}

	It "puts the session PATH in registry order after the packages and after the personal steps" {
		$global:MachineType = 'Laptop'

		$script:Order = [System.Collections.Generic.List[string]]::new()
		Mock Install-WinGetApps { $script:Order.Add('Packages') }
		Mock Invoke-PersonalSteps { $script:Order.Add('PersonalSteps') }
		Mock Update-SessionPath { $script:Order.Add('Path') } -ParameterFilter { $RegistryOrder }

		Bootstrap

		$script:Order | Should -Be @('Packages', 'Path', 'PersonalSteps', 'Path')
	}


	It "asks about the restart again when a personal step failed after an early <Early>: <Again>" -ForEach @(
		@{ Early = 'Yes'; Again = $true }
		@{ Early = 'No'; Again = $false }
	) {
		$global:MachineType = 'Test'
		$script:Early = $Early
		Mock Request-BootstrapAnswers { @{ 'Restart-Machine' = @{ Selection = $script:Early } } }
		Mock Invoke-PersonalSteps { 'Install-MyTool' }

		Bootstrap

		Should -Invoke Restart-Machine -Times 1 -Exactly
		Should -Invoke Restart-Machine -Times ([int]$Again) -Exactly -ParameterFilter { -not $Selection }
	}
}
