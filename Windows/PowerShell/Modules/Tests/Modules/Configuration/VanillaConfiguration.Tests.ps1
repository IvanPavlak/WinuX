#Requires -Modules Pester

BeforeAll {
	# The raw base configuration, WITHOUT the Configuration.local.psd1 overlay.
	# This suite is the regression fence for the empty-by-default contract: a vanilla
	# WinuX install (no local override) must apply nothing user-specific, so every
	# personal section here has to stay empty. If one of these assertions fails, a
	# personal default leaked back into the tracked base.
	# (Get-RepositoryPath).Modules is <RepoRoot>\Windows\PowerShell\Modules; the base
	# config sits in its parent folder.
	$ModuleRoot = (Get-RepositoryPath).Modules
	$script:BaseConfig = Import-PowerShellDataFile (Join-Path (Split-Path $ModuleRoot -Parent) "Configuration.psd1")

	. "$ModuleRoot\Configuration\Functions\Test-ConfigurationKeyPath.ps1"
	. "$ModuleRoot\Configuration\Functions\Test-ConfigurationSchema.ps1"
}

Describe "Vanilla Configuration (empty-by-default contract)" {
	Context "Personal sections ship empty" {
		It "Should ship <Key> empty" -ForEach @(
			@{ Key = "Themes" }
			@{ Key = "WallpaperDarkSettings" }
			@{ Key = "WallpaperLightSettings" }
			@{ Key = "PowerPlans" }
			@{ Key = "PowerTimeouts" }
			@{ Key = "PowerButtonActions" }
			@{ Key = "AutoLock" }
			@{ Key = "WindowsUpdate" }
			@{ Key = "KeyboardLayouts" }
			@{ Key = "DisplayLanguages" }
			@{ Key = "AutoEnvironmentVariables" }
			@{ Key = "VisualEffects" }
			@{ Key = "TaskbarSettings" }
		) {
			$script:BaseConfig[$Key] | Should -BeOfType [hashtable]
			$script:BaseConfig[$Key].Count | Should -Be 0 -Because "$Key must stay empty in the tracked base"
		}

		It "Should ship <Key> as an empty list" -ForEach @(
			# The ordered sections ship as empty LISTS, not hashtables: an ordered section is
			# an array of single-key hashtables, so its empty value is @().
			@{ Key = "Locales" }
			@{ Key = "KeyboardLayoutSets" }
			@{ Key = "NerdFonts" }
			@{ Key = "WakeOnLanConfig" }
			@{ Key = "SpecialFolders" }
			@{ Key = "ExplorerOptions" }
			@{ Key = "AutoPathAdditions" }
			@{ Key = "TaskbarConfiguration" }
		) {
			@($script:BaseConfig[$Key]).Count | Should -Be 0 -Because "$Key must stay empty in the tracked base"
		}

		It "Should ship <Key> blank" -ForEach @(
			@{ Key = "DefaultWSLDistribution" }
			@{ Key = "DefaultWSLUsername" }
			@{ Key = "DefaultWakeOnLanMachine" }
			@{ Key = "DefaultLocale" }
			@{ Key = "DefaultKeyboardLayoutSet" }
			@{ Key = "DefaultDisplayLanguage" }
			@{ Key = "DefaultNerdFont" }
			@{ Key = "DotnetEFVersion" }
		) {
			$script:BaseConfig[$Key] | Should -BeNullOrEmpty -Because "$Key must stay blank in the tracked base"
		}

		It "Should ship Universal.DefaultBrowser blank" {
			$script:BaseConfig.Universal.DefaultBrowser | Should -BeNullOrEmpty
		}

		It "Should ship CondaUpdateBase off" {
			$script:BaseConfig.CondaUpdateBase | Should -BeFalse
			$script:BaseConfig.ContainsKey("CondaUpdateBase") | Should -BeTrue
		}

		It "Should ship the personal executable paths blank" {
			foreach ($key in @(
					"SteamExe", "DbeaverExe", "TeamViewerExe", "NotepadPlusPlusExe", "VisualStudio2026Exe",
					"VirtualBoxExe")) {
				$script:BaseConfig.Universal[$key] | Should -BeNullOrEmpty -Because "Universal.$key must stay blank in the tracked base"
			}
		}

		It "Should ship an empty PersonalSteps list" {
			@($script:BaseConfig.BootstrapConfig.PersonalSteps).Count | Should -Be 0
		}

		It "Should ship AI profiles off (no profile, host, default, owner or shared repository)" {
			$script:BaseConfig.AiProfiles.Profiles.Count | Should -Be 0
			$script:BaseConfig.AiProfiles.Hosts.Count | Should -Be 0
			$script:BaseConfig.AiProfiles.Default | Should -BeNullOrEmpty
			$script:BaseConfig.AiProfiles.DefaultOwner | Should -BeNullOrEmpty
			@($script:BaseConfig.AiProfiles.Shared).Count | Should -Be 0
		}

		It "Should ship no checkout or manifest AI artifact source" {
			$script:BaseConfig.AiArtifacts.Checkouts.Count | Should -Be 0
			$script:BaseConfig.AiArtifacts.Manifests.Count | Should -Be 0
		}

		It "Should ship blank Git identity" {
			$script:BaseConfig.GitConfig.UserName | Should -BeNullOrEmpty
			$script:BaseConfig.GitConfig.UserEmail | Should -BeNullOrEmpty
		}
	}

	Context "Framework essentials stay in the base" {
		It "Should keep the PowerShell profile symlink (persists WinuX into new shells)" {
			$links = $script:BaseConfig.PathTemplates.SymbolicLinks
			$links.PowerShell.Profile.Path | Should -Not -BeNullOrEmpty
			$links.PowerShell.Profile.Target | Should -Match "Microsoft\.PowerShell_profile\.ps1"
			$links.PowerShell.Configuration.Target | Should -Match "Configuration\.psd1"
		}

		It "Should keep the PowerToys FancyZones symlink trio" {
			$powerToys = $script:BaseConfig.PathTemplates.SymbolicLinks.PowerToys
			foreach ($key in @("Settings", "CustomLayouts", "LayoutHotkeys")) {
				$powerToys[$key].Path | Should -Not -BeNullOrEmpty -Because "the FancyZones $key link backs the window machinery"
			}
		}

		It "Should keep only the framework symlink groups" {
			@($script:BaseConfig.PathTemplates.SymbolicLinks.Keys) | Sort-Object | Should -Be @("PowerShell", "PowerToys")
		}

		It "Should keep all four browser definitions" {
			@($script:BaseConfig.Universal.Browsers.Keys) | Sort-Object | Should -Be @("Brave", "Chrome", "Edge", "Firefox")
		}

		It "Should keep the Kill-All defaults" {
			$script:BaseConfig.Universal.TerminateProcessNames | Should -Not -BeNullOrEmpty
			$script:BaseConfig.Universal.VisibleWindowExclusions | Should -Contain "PowerToys.FancyZones"
			# Without these, Kill-All -Everything takes down its own shell or half of PowerToys.
			$script:BaseConfig.KillAll.EverythingExclusions | Should -Be @("WindowsTerminal", "PowerToys", "PowerToys.FancyZones", "PowerToys.Settings")
		}

		It "Should ship the PSReadLine section with the profile's historical behaviour" {
			# The defaults the profile hardcoded before the section existed. A vanilla shell must
			# behave identically after the move into configuration.
			$psrl = $script:BaseConfig.PSReadLine
			$psrl | Should -BeOfType [hashtable]
			$psrl.EditMode | Should -Be "Windows"
			$psrl.KeyHandlers.UpArrow | Should -Be "HistorySearchBackward"
			$psrl.KeyHandlers.DownArrow | Should -Be "HistorySearchForward"
			$psrl.HistoryNoDuplicates | Should -BeTrue
			$psrl.PredictionSource | Should -Be "History"
			$psrl.PredictionViewStyle | Should -Be "ListView"
		}

		It "Should leave the PSReadLine history limits untouched in the base" {
			# $null means Initialize-PSReadLine does not call Set-PSReadLineOption for the key at all,
			# so a vanilla install keeps PSReadLine's own 4096 cap and default history file.
			$script:BaseConfig.PSReadLine.ContainsKey("MaximumHistoryCount") | Should -BeTrue
			$script:BaseConfig.PSReadLine.MaximumHistoryCount | Should -BeNullOrEmpty
			$script:BaseConfig.PSReadLine.ContainsKey("HistorySavePath") | Should -BeTrue
			$script:BaseConfig.PSReadLine.HistorySavePath | Should -BeNullOrEmpty
		}

		It "Should leave the PSReadLine list colours untouched in the base" {
			$script:BaseConfig.PSReadLine.ContainsKey("Colors") | Should -BeTrue
			$script:BaseConfig.PSReadLine.Colors | Should -BeNullOrEmpty
		}

		It "Should ship the TerminalGreeting section with the resolver's built-in defaults" {
			# Resolve-TerminalGreetingSettings falls back to these values when the section is
			# missing; the base must ship the same ones or the documented defaults become a
			# lie for anyone reading either place.
			$greeting = $script:BaseConfig.TerminalGreeting
			$greeting | Should -BeOfType [hashtable]
			$greeting.Clear.Enabled | Should -BeTrue
			$greeting.Fastfetch.Enabled | Should -BeTrue
			$greeting.Fastfetch.AutoFit.Enabled | Should -BeTrue
			$greeting.Fastfetch.AutoFit.MaxShrinkSteps | Should -Be 10
			$greeting.Fastfetch.AutoFit.ReflowTimeoutMilliseconds | Should -Be 10
			$greeting.Fastfetch.AutoFit.PromptReserve | Should -Be 1
			$greeting.Onefetch.IncludeInAutoFit | Should -BeTrue
			$greeting.Onefetch.InProjectTerminals | Should -BeTrue
			$greeting.Onefetch.Arguments | Should -BeNullOrEmpty
			$greeting.Onefetch.Style.Separator | Should -BeNullOrEmpty
			$greeting.Onefetch.Style.Colors.Count | Should -Be 0
		}

		It "Should ship the onefetch panel restyling disabled" {
			# Opt-in upstream, twice over: it needs the all-hosts profile linked and a terminal
			# that renders a true colour, and it changes how the panel looks. A vanilla install
			# gets onefetch's own output, untouched.
			$script:BaseConfig.TerminalGreeting.Onefetch.Style.Enabled | Should -BeFalse
		}

		It "Should ship the onefetch greeting step disabled" {
			# Opt-in upstream: the panel is only meaningful inside a git repository and needs a
			# binary a vanilla install does not have. A fork turns it on in Configuration.local.psd1.
			$script:BaseConfig.TerminalGreeting.Onefetch.Enabled | Should -BeFalse
		}

		It "Should no longer ship the replaced FastfetchAutoFit section" {
			# Moved under TerminalGreeting.Fastfetch.AutoFit in 0.1.68, with no fallback - a stray
			# top-level section left in the base would read as still supported.
			$script:BaseConfig.ContainsKey("FastfetchAutoFit") | Should -BeFalse
		}
	}

	Context "Display-aware window sizing" {
		# All three sections resolve through engine fallbacks, and an explicit config value beats
		# the fallback - so the base values and the built-in defaults must agree or the documented
		# defaults become a lie for anyone reading the resolvers.
		It "Should ship CenterTerminalSizing in the keyed shape" {
			# Keyed, not flat: Resolve-CenterTerminalSizing treats a section carrying TargetWidthPx
			# as the legacy flat shape and returns it whole, which would bypass the rows entirely.
			$sizing = $script:BaseConfig.CenterTerminalSizing
			$sizing | Should -BeOfType [hashtable]
			$sizing.ContainsKey('TargetWidthPx') | Should -BeFalse -Because "a TargetWidthPx at section level is the legacy flat shape"
			$sizing.ContainsKey('Default') | Should -BeTrue
		}

		It "Should ship CenterTerminalSizing.Default.<Key> as <Expected>" -ForEach @(
			@{ Key = "TargetWidthPx"; Expected = 1376 }
			@{ Key = "TargetHeightPx"; Expected = 700 }
			@{ Key = "MinWidthPercent"; Expected = 25 }
			@{ Key = "MaxWidthPercent"; Expected = 72 }
			@{ Key = "MinHeightPercent"; Expected = 35 }
			@{ Key = "MaxHeightPercent"; Expected = 75 }
		) {
			# 1376x700 is what 40% x 50% yields on a 3440x1440 ultrawide - the anchor that keeps
			# the vanilla terminal size unchanged from before the section existed.
			$script:BaseConfig.CenterTerminalSizing.Default[$Key] | Should -Be $Expected
		}

		It "Should ship ResizeWindowsPercent.Default matching Resolve-ResizeWindowsPercent's built-in" {
			$script:BaseConfig.ResizeWindowsPercent.Default | Should -Be 70
		}

		It "Should ship no personal SmallDisplay row" {
			# A gentler shrink on a laptop panel is a personal tuning choice; the tracked base
			# must behave the same on every display.
			$script:BaseConfig.ResizeWindowsPercent.ContainsKey('SmallDisplay') | Should -BeFalse
			$script:BaseConfig.CenterTerminalSizing.ContainsKey('SmallDisplay') | Should -BeFalse
		}

		It "Should ship SnapInsetPercent matching Get-WindowInsetPercent's built-in" {
			$script:BaseConfig.SnapInsetPercent | Should -Be 0.05
		}
	}

	Context "ExternalTools defaults" {
		It "Should ship Mode matching Get-ExternalToolSettings' built-in" {
			$helper = Join-Path (Get-RepositoryPath).Modules "Helper\Functions"
			$application = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
			. "$helper\Get-ConfigSetting.ps1"
			. "$application\Get-ExternalToolSettings.ps1"

			$script:BaseConfig.ExternalTools.Mode | Should -Be (Get-ExternalToolSettings -Configuration @{}).Mode
		}

		It "Should give every catalog entry an id for the base package manager, or a hint" {
			# The base ships WinGet alone, so an entry without a WinGet id could never be
			# offered on a vanilla install: it must say how to get the tool instead.
			$script:BaseConfig.ExternalTools.Tools.Count | Should -BeGreaterThan 0
			foreach ($tool in $script:BaseConfig.ExternalTools.Tools.Keys) {
				$entry = $script:BaseConfig.ExternalTools.Tools[$tool]
				"$($entry.WinGet)$($entry.Hint)" | Should -Not -BeNullOrEmpty -Because "$tool needs a WinGet id or a Hint"
			}
		}

		It "Should resolve every catalog entry to an install or a hint" {
			$helper = Join-Path (Get-RepositoryPath).Modules "Helper\Functions"
			$application = Join-Path (Get-RepositoryPath).Modules "Application\Functions"
			. "$helper\Get-ConfigSetting.ps1"
			. "$application\Get-ExternalToolSettings.ps1"
			. "$application\Resolve-ExternalToolPackage.ps1"

			foreach ($tool in $script:BaseConfig.ExternalTools.Tools.Keys) {
				$package = Resolve-ExternalToolPackage -Name $tool -Configuration $script:BaseConfig
				$package.Hint | Should -Not -BeNullOrEmpty -Because "$tool must tell the user how to get it"
			}
		}
	}

	Context "Transcript defaults" {
		It "Should ship the Transcript values matching Get-TranscriptSettings' built-ins" {
			# Compared with what the function returns for an empty configuration, so a default
			# changed on one side only fails here.
			$functions = Join-Path (Get-RepositoryPath).Modules "Helper\Functions"
			. "$functions\Get-ConfigSetting.ps1"
			. "$functions\Get-TranscriptSettings.ps1"
			$builtIn = Get-TranscriptSettings -Configuration @{}

			$builtIn.Keys.Count | Should -Be 5
			foreach ($key in $builtIn.Keys) {
				$script:BaseConfig.Transcript.ContainsKey($key) | Should -BeTrue -Because "the base ships $key"
				$script:BaseConfig.Transcript[$key] | Should -Be $builtIn[$key] -Because "$key is the built-in default"
			}
		}

		It "Should ship the YouTube site block empty" {
			# The block is the worked example of a site override; a value in it would change
			# what a vanilla install does for one site.
			$script:BaseConfig.Transcript.YouTube.Count | Should -Be 0
		}
	}

	Context "Workspace benchmark opt-in" {
		# Measurement is opt-in: a vanilla open must print exactly what it printed before the
		# benchmark existed, so the base ships the key present but disabled.
		It "Should ship WorkspaceBenchmark disabled, with the Table display and ten rows" {
			$benchmark = $script:BaseConfig.WorkspaceBenchmark
			$benchmark | Should -BeOfType [hashtable]
			$benchmark.Enabled | Should -BeFalse
			$benchmark.Display | Should -Be 'Table'
			$benchmark.Last | Should -Be 10
		}
	}

	Context "FancyZones apply method" {
		# Zone layouts reach FancyZones through applied-layouts.json by default; "Hotkeys" is the
		# escape hatch back to the desktop-switching shortcut pass.
		It "Should ship FancyZonesApplyMethod as File" {
			$script:BaseConfig.FancyZonesApplyMethod | Should -Be 'File'
		}

		It "Should ship WorkspaceLayoutPipelining enabled" {
			$script:BaseConfig.WorkspaceLayoutPipelining | Should -BeTrue
		}

		It "Should ship WorkspaceLayoutPrepareEarly enabled" {
			$script:BaseConfig.WorkspaceLayoutPrepareEarly | Should -BeTrue
		}
	}

	Context "Workspace groups" {
		BeforeAll {
			$helperFunctions = Join-Path $ModuleRoot "Helper\Functions"
			. "$helperFunctions\Get-OrderedNames.ps1"
			. "$helperFunctions\Split-MenuSection.ps1"
			. "$helperFunctions\Expand-MenuGroups.ps1"
			$script:Grouped = @{ WorkspaceActions = $script:BaseConfig.WorkspaceActions }
			Expand-MenuGroups -Configuration $script:Grouped
		}

		It "Should ship the sample workspaces inside a group, as the example of one" {
			Get-OrderedNames $script:BaseConfig.WorkspaceActions | Should -Be @("Default", "Samples", "WinuX")
			Get-OrderedNames $script:Grouped.WorkspaceActions | Should -Be @("Default", "Example", "Fullscreen", "Empty", "WinuX")
		}

		It "Should ship no name twice and a DefaultWorkspace that is a workspace" {
			$script:Grouped.MenuGroupErrors.Count | Should -Be 0
			Get-OrderedNames $script:Grouped.WorkspaceActions | Should -Contain $script:BaseConfig.DefaultWorkspace
		}
	}

	Context "Menus" {
		It "Should show 15 options at a time" {
			$script:BaseConfig.MenuPageSize | Should -Be 15
		}

		It "Should open the top level of nested menus only" {
			$script:BaseConfig.MenuOpenLevels | Should -Be 1
		}
	}

	Context "Administrator elevation" {
		# Relaunching elevated without the confirmation question is a per-fork opt-in.
		It "Should ship AutoElevate disabled" {
			$script:BaseConfig.ContainsKey('AutoElevate') | Should -BeTrue
			$script:BaseConfig.AutoElevate | Should -BeFalse
		}
	}

	Context "Startup tasks" {
		# A vanilla install runs nothing on its own: Tasks ships empty, and Network is only the
		# example condition a fork's task can require.
		It "Should ship no startup task" {
			$script:BaseConfig.Startup | Should -BeOfType [hashtable]
			$script:BaseConfig.Startup.ContainsKey('Tasks') | Should -BeTrue
			@($script:BaseConfig.Startup.Tasks).Count | Should -Be 0 -Because "Startup.Tasks must stay empty in the tracked base"
		}

		It "Should ship exactly one condition, Network" {
			$conditions = $script:BaseConfig.Startup.Conditions
			$conditions | Should -BeOfType [hashtable]
			@($conditions.Keys) | Should -Be @('Network')
			$conditions.Network | Should -BeOfType [hashtable]
		}

		It "Should ship a Network test that is a command line PowerShell can parse" {
			$test = $script:BaseConfig.Startup.Conditions.Network.Test
			$test | Should -BeOfType [string]
			[string]::IsNullOrWhiteSpace($test) | Should -BeFalse -Because "a condition without a Test can never be met"

			$tokens = $null
			$parseErrors = $null
			$null = [System.Management.Automation.Language.Parser]::ParseInput($test, [ref]$tokens, [ref]$parseErrors)
			@($parseErrors).Count | Should -Be 0 -Because "Test-StartupCondition runs the text as PowerShell: $(@($parseErrors | ForEach-Object { $_.Message }) -join '; ')"
		}

		It "Should ship the Network condition waiting 60 seconds and looking every 2, matching Test-StartupCondition's defaults" {
			$script:BaseConfig.Startup.Conditions.Network.Timeout | Should -Be 60
			$script:BaseConfig.Startup.Conditions.Network.Interval | Should -Be 2
		}

		It "Should ship FailureReport as Tab" {
			$script:BaseConfig.Startup.FailureReport | Should -Be 'Tab'
		}

		It "Should carry no Startup key the startup tasks do not read" {
			@($script:BaseConfig.Startup.Keys) | Sort-Object | Should -Be @("Conditions", "FailureReport", "Tasks")
		}

		It "Should carry no RepositoryUpdate.Startup block (removed in 3.0.0; the update is a startup task)" {
			$script:BaseConfig.RepositoryUpdate.ContainsKey('Startup') | Should -BeFalse
		}
	}

	Context "Schema validation of the untouched base" {
		# The vanilla base must be a VALID configuration, not a broken one: the schema
		# validator may only require framework keys. The two GitConfig entries are the
		# documented exception - the base ships them blank and Initialize-Configuration
		# writes them into Configuration.local.psd1 on the first run.
		It "Should report only the first-run Git identity keys" {
			$warnings = @()
			Test-ConfigurationSchema -Configuration $script:BaseConfig -WarningVariable warnings -WarningAction SilentlyContinue

			$text = $warnings -join "`n"
			$text | Should -Match "GitConfig\.UserName"
			$text | Should -Match "GitConfig\.UserEmail"

			# No user-specific section may be treated as required - they all ship empty.
			foreach ($optIn in @("DefaultLocale", "Locales", "KeyboardLayouts", "Themes", "NerdFonts", "WakeOnLan", "SpecialFolders", "TaskbarConfiguration", "DefaultBrowser")) {
				$text | Should -Not -Match $optIn -Because "$optIn ships empty by design and must not be a required key"
			}

			# A vanilla configuration must not warn about deprecated keys: only a fork that still
			# sets one hears about it.
			$text | Should -Not -Match "deprecated"
		}
	}

	Context "Bootstrap step toggles" {
		It "Should carry the Steps section with the WSL machine-type map" {
			$steps = $script:BaseConfig.BootstrapConfig.Steps
			$steps | Should -BeOfType [hashtable]
			$steps.WSL.Default | Should -BeTrue
			$steps.WSL.Test | Should -BeFalse
		}

		It "Should no longer carry the deprecated toggles" {
			$script:BaseConfig.BootstrapConfig.ContainsKey("PromptForActivation") | Should -BeFalse
			$script:BaseConfig.BootstrapConfig.ContainsKey("PromptForDebloat") | Should -BeFalse
		}
	}

	Context "Set-SystemTheme step toggles" {
		# The base spells every step out, and an explicit config value beats the
		# resolver's built-in default - so the two must agree or the documented
		# defaults become a lie for anyone reading Resolve-SystemThemeSteps.
		It "Should ship <Key> as <Expected>, matching the Resolve-SystemThemeSteps default" -ForEach @(
			@{ Key = "RefreshBrowserTabs"; Expected = $false }
			@{ Key = "RestartExplorer"; Expected = $true }
			@{ Key = "SetWallpaper"; Expected = $true }
			@{ Key = "SetLockScreenWallpaper"; Expected = $true }
		) {
			$steps = $script:BaseConfig.SystemTheme.Steps
			$steps | Should -BeOfType [hashtable]
			$steps[$Key] | Should -Be $Expected -Because "the base value and the built-in default must not drift"
		}

		It "Should carry no step the resolver does not know about" {
			@($script:BaseConfig.SystemTheme.Steps.Keys) | Sort-Object |
				Should -Be @("RefreshBrowserTabs", "RestartExplorer", "SetLockScreenWallpaper", "SetWallpaper")
		}
	}
}
