#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineType = $global:MachineType

	$ModuleRoot = (Get-RepositoryPath).Modules

	# Resolve-BootstrapSteps delegates the resolution loop to the shared Resolve-Steps.
	. "$ModuleRoot\Helper\Functions\Resolve-Steps.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Resolve-BootstrapSteps.ps1"
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineType = $script:OriginalMachineType
}

Describe "Resolve-BootstrapSteps" {
	BeforeEach {
		$global:Configuration = @{}
		$global:MachineType = "Test"

		Mock Write-LogWarning { }
	}

	Context "Built-in defaults" {
		It "Should default every step on except the opt-in steps" {
			$states = Resolve-BootstrapSteps

			foreach ($name in @(
					"RenameMachine", "ExecutionPolicy", "PowerPlan", "PowerButtonActions", "AutoLock", "WindowsUpdate", "SystemTheme",
					"KeyboardLayouts", "Locale", "DisplayLanguage", "NerdFont", "PowerShellModules",
					"SpecialFolders", "WSL", "WinGetApps", "ScoopApps", "ChocolateyApps",
					"DotnetEf", "EnvironmentVariables", "CondaEnvironments", "Taskbar", "SymbolicLinks", "StartupTasks", "LoginItems")) {
				$states[$name] | Should -BeTrue -Because "step [$name] defaults to on"
			}
			foreach ($name in @("MicrosoftActivationScripts", "Win11Debloat", "RepositoryUpdate", "DeveloperMode", "ClassicContextMenu", "SystemLanguageSettings", "NuGetConfig", "NpmConfig", "UpgradeAll", "AiArtifacts", "AiMarketplaces", "AiMcpServers", "AiProfileInit", "ObsidianCli", "VSCodeProfiles", "LockedStartLayout")) {
				$states[$name] | Should -BeFalse -Because "step [$name] is opt-in"
			}
		}

		It "Should keep RepositoryUpdate off until it is opted into" {
			# Cloning and pulling every repository the scope names reaches outside this
			# repository the moment the step runs, so it is opt-in like UpgradeAll.
			(Resolve-BootstrapSteps)["RepositoryUpdate"] | Should -BeFalse

			$global:Configuration.BootstrapConfig = @{ Steps = @{ RepositoryUpdate = $true } }

			(Resolve-BootstrapSteps)["RepositoryUpdate"] | Should -BeTrue
		}

		It "Should keep UpgradeAll off until it is opted into" {
			# Upgrade-All runs `winget upgrade --all` and its Scoop/Chocolatey equivalents, so it
			# touches every package already on the machine, not only the ones WinuX installs.
			(Resolve-BootstrapSteps)["UpgradeAll"] | Should -BeFalse

			$global:Configuration.BootstrapConfig = @{ Steps = @{ UpgradeAll = $true } }

			(Resolve-BootstrapSteps)["UpgradeAll"] | Should -BeTrue
		}

		It "Should keep StartupTasks on until it is switched off" {
			# Set-StartupTasks registers nothing while Startup.Tasks is empty, so the step is safe
			# to run on a vanilla configuration and is on like SymbolicLinks.
			(Resolve-BootstrapSteps)["StartupTasks"] | Should -BeTrue

			$global:Configuration.BootstrapConfig = @{ Steps = @{ StartupTasks = $false } }

			(Resolve-BootstrapSteps)["StartupTasks"] | Should -BeFalse
			(Resolve-BootstrapSteps -Include @("StartupTasks"))["StartupTasks"] | Should -BeTrue
		}

		It "Should list the steps in Bootstrap execution order" {
			$states = Resolve-BootstrapSteps

			@($states.Keys) -join "," | Should -Be "RenameMachine,MicrosoftActivationScripts,Win11Debloat,RepositoryUpdate,ExecutionPolicy,DeveloperMode,ClassicContextMenu,PowerPlan,PowerButtonActions,AutoLock,WindowsUpdate,SystemTheme,KeyboardLayouts,Locale,DisplayLanguage,SystemLanguageSettings,NerdFont,PowerShellModules,SpecialFolders,WSL,WinGetApps,ScoopApps,ChocolateyApps,UpgradeAll,DotnetEf,EnvironmentVariables,CondaEnvironments,NuGetConfig,NpmConfig,Taskbar,SymbolicLinks,StartupTasks,LoginItems,AiArtifacts,AiMarketplaces,AiMcpServers,AiProfileInit,ObsidianCli,VSCodeProfiles,LockedStartLayout"
		}

		It "Should return the defaults when Configuration itself is null" {
			$global:Configuration = $null

			$states = Resolve-BootstrapSteps

			$states["WSL"] | Should -BeTrue
			$states["DeveloperMode"] | Should -BeFalse
		}

		It "Should return the default for steps absent from a partial Steps section" {
			# UpgradeAll is set to the OPPOSITE of its default so the assertion proves the config
			# was read, not merely that the built-in default happens to match.
			$global:Configuration.BootstrapConfig = @{ Steps = @{ UpgradeAll = $true } }

			$states = Resolve-BootstrapSteps

			$states["UpgradeAll"] | Should -BeTrue
			$states["WinGetApps"] | Should -BeTrue
		}
	}

	Context "Parameter overrides" {
		It "Should force a step off with Skip" {
			$states = Resolve-BootstrapSteps -Skip @("WinGetApps")

			$states["WinGetApps"] | Should -BeFalse
		}

		It "Should force an opt-in step on with Include" {
			$states = Resolve-BootstrapSteps -Include @("DeveloperMode")

			$states["DeveloperMode"] | Should -BeTrue
		}

		It "Should let Skip win over Include and warn once per conflicting step" {
			$states = Resolve-BootstrapSteps -Skip @("WSL") -Include @("WSL")

			$states["WSL"] | Should -BeFalse
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "WSL" }
		}
	}

	Context "Config resolution" {
		It "Should use a plain boolean config value" {
			$global:Configuration.BootstrapConfig = @{ Steps = @{ MicrosoftActivationScripts = $true } }

			(Resolve-BootstrapSteps)["MicrosoftActivationScripts"] | Should -BeTrue
		}

		It "Should use the machine type key of a hashtable value" {
			$global:Configuration.BootstrapConfig = @{ Steps = @{ WSL = @{ Default = $true; Test = $false } } }

			(Resolve-BootstrapSteps)["WSL"] | Should -BeFalse
		}

		It "Should fall back to Default when the machine type is not mapped" {
			$global:MachineType = "Laptop"
			$global:Configuration.BootstrapConfig = @{ Steps = @{ WSL = @{ Default = $false; Test = $true } } }

			(Resolve-BootstrapSteps)["WSL"] | Should -BeFalse
		}
	}
}
