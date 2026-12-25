#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	# The International cmdlets may be missing on a CI runner, and the real ones must never run
	# here: script-scope stubs shadow them (no typed parameters, so mock objects bind), and every
	# test mocks the stubs.
	function script:New-WinUserLanguageList { [CmdletBinding()] param([string]$Language) }
	function script:Set-WinUserLanguageList { [CmdletBinding()] param($LanguageList, [switch]$Force) }
	function script:Set-WinDefaultInputMethodOverride { [CmdletBinding()] param([string]$InputTip) }
	function script:Get-WinUILanguageOverride { [CmdletBinding()] param() }
	function script:Set-WinUILanguageOverride { [CmdletBinding()] param($Language) }

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Confirm-ConfigValue.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedNames.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Resolve-LanguageListPlan.ps1"
	. "$FunctionsPath\Get-LanguageListDrift.ps1"
	. "$FunctionsPath\Set-KeyboardLayouts.ps1"

	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Set-KeyboardLayouts" {
	BeforeEach {
		$global:Configuration = @{
			KeyboardLayoutSets       = @(
				@{ "German-US" = @("German", "US") }
			)
			KeyboardLayouts          = @{
				German = "00000407"
				US     = "00000409"
			}
			DefaultKeyboardLayoutSet = "German-US"
		}

		# First drift read finds a difference, the read after the write finds none.
		$script:DriftReads = 0
		$script:DriftBefore = @("Language [de-DE] is missing from the language list")
		$script:DriftAfter = @()
		Mock Get-LanguageListDrift {
			$script:DriftReads++
			if ($script:DriftReads -eq 1) { $script:DriftBefore } else { $script:DriftAfter }
		}

		$script:OverrideReads = 0
		$script:OverrideBefore = [PSCustomObject]@{ Name = "en-US" }
		$script:OverrideAfter = [PSCustomObject]@{ Name = "en-US" }
		Mock Get-WinUILanguageOverride {
			$script:OverrideReads++
			if ($script:OverrideReads -eq 1) { $script:OverrideBefore } else { $script:OverrideAfter }
		}

		Mock New-WinUserLanguageList {
			$list = [System.Collections.Generic.List[object]]::new()
			$list.Add([PSCustomObject]@{ LanguageTag = $Language; InputMethodTips = [System.Collections.Generic.List[string]]@("STALE:00000000") })
			, $list
		}
		$script:AppliedList = $null
		Mock Set-WinUserLanguageList { $script:AppliedList = $LanguageList }
		Mock Set-WinDefaultInputMethodOverride { }
		Mock Set-WinUILanguageOverride { }

		Mock Test-Path { $true } -ParameterFilter { $Path -like "*Keyboard Layout\Preload" }
		Mock New-Item { }
		Mock Get-ItemProperty { [PSCustomObject]@{ "1" = "00000409"; "2" = "0000040C"; "3" = "00000407" } } -ParameterFilter { $Path -like "*Keyboard Layout\Preload" }
		Mock Remove-ItemProperty { }
		Mock Set-ItemProperty { }

		Mock Resolve-Selection { "German-US" }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogList { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "returns when explicitly requested layout set does not exist" {
		{ Set-KeyboardLayouts -LayoutSet "MissingSet" } | Should -Not -Throw
		Should -Invoke Resolve-Selection -Times 0
		Should -Invoke Write-LogError -Times 1
		Should -Invoke Set-WinUserLanguageList -Times 0
	}

	It "writes nothing when the list already matches the set" {
		$script:DriftBefore = @()

		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Set-WinUserLanguageList -Times 0
		Should -Invoke Set-WinDefaultInputMethodOverride -Times 0
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*already configured*" }
	}

	It "applies exactly the set's languages and input methods in one list write" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke New-WinUserLanguageList -Times 2 -Exactly
		Should -Invoke Set-WinUserLanguageList -Times 1 -Exactly
		(@($script:AppliedList | ForEach-Object { $_.LanguageTag }) -join ',') | Should -Be "de-DE,en-US"
		(@($script:AppliedList[0].InputMethodTips) -join ',') | Should -Be "0407:00000407"
		(@($script:AppliedList[1].InputMethodTips) -join ',') | Should -Be "0409:00000409"
	}

	It "sets the default input method to the set's first layout" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Set-WinDefaultInputMethodOverride -Times 1 -Exactly -ParameterFilter { $InputTip -eq "0407:00000407" }
	}

	It "rewrites Preload: removes the old numbered values and writes the set in list order" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Remove-ItemProperty -Times 3 -Exactly
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "1" -and $Value -eq "00000407" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "2" -and $Value -eq "00000409" }
		Should -Invoke Set-ItemProperty -Times 2 -Exactly
	}

	It "logs success only when no drift is left" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Get-LanguageListDrift -Times 2 -Exactly
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
		Should -Invoke Write-LogError -Times 0
	}

	It "logs an error listing the drift left after the write, and no success" {
		$script:DriftAfter = @("Default input method is [0409:00000409] - expected [0407:00000407]")

		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogList -ParameterFilter { @($Items) -contains $script:DriftAfter[0] }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "applies with -Override even when the list already matches" {
		$script:DriftBefore = @()

		Set-KeyboardLayouts -LayoutSet "German-US" -Override

		Should -Invoke Set-WinUserLanguageList -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "restores the display language override when the list write cleared it" {
		$script:OverrideAfter = $null

		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Set-WinUILanguageOverride -Times 1 -Exactly -ParameterFilter { $Language -eq "en-US" }
	}

	It "leaves the display language override alone when the list write kept it" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Set-WinUILanguageOverride -Times 0
	}

	It "uses DefaultKeyboardLayoutSet when Enter is pressed in the menu" {
		Mock Resolve-Selection { "" }

		Set-KeyboardLayouts

		Should -Invoke Resolve-Selection -Times 1 -Exactly
		Should -Invoke Set-WinUserLanguageList -Times 1 -Exactly
	}

	It "never writes to the host" {
		Set-KeyboardLayouts -LayoutSet "German-US"

		Should -Invoke Write-Host -Times 0
	}

	It "hands the groups of the section to the menu" {
		$global:Configuration.MenuGroups = @{ KeyboardLayoutSets = @(, @{ Work = @(, @{ "German-US" = "German-US" }) }) }

		$null = Set-KeyboardLayouts

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { @($OptionGroups).Count -eq 1 -and $OptionGroups[0].ContainsKey("Work") }
	}
}
