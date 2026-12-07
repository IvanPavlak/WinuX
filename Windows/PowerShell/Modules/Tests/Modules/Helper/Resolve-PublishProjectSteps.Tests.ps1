#Requires -Modules Pester

BeforeAll {
	$script:OriginalMachineType = $global:MachineType

	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Resolve-Steps.ps1"
	. "$FunctionsPath\Resolve-PublishProjectSteps.ps1"
}

AfterAll {
	$global:MachineType = $script:OriginalMachineType
}

Describe "Resolve-PublishProjectSteps" {
	BeforeEach {
		$global:MachineType = "Test"

		Mock Write-LogWarning { }
	}

	Context "Boolean steps" {
		It "Should turn every boolean step on and ask for OpenFolder when nothing is configured" {
			$states = Resolve-PublishProjectSteps -Configuration @{}

			$states.InstallDependencies | Should -BeTrue
			$states.PruneAppSettings | Should -BeTrue
			$states.VerifyMarkers | Should -BeTrue
			$states.UiRequire | Should -BeTrue
			$states.OpenFolder | Should -Be "Ask"
		}

		It "Should return the steps in a fixed order" {
			$states = Resolve-PublishProjectSteps -Configuration @{}

			@($states.Keys) | Should -Be @("InstallDependencies", "PruneAppSettings", "UiRequire", "VerifyMarkers", "OpenFolder")
		}

		It "Should read a plain boolean from PublishProject.Steps" {
			$configuration = @{ PublishProject = @{ Steps = @{ PruneAppSettings = $false } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).PruneAppSettings | Should -BeFalse
		}

		It "Should read a per-machine-type value with a Default fallback" {
			$configuration = @{ PublishProject = @{ Steps = @{ InstallDependencies = @{ Default = $true; Test = $false } } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).InstallDependencies | Should -BeFalse

			$global:MachineType = "Laptop"
			(Resolve-PublishProjectSteps -Configuration $configuration).InstallDependencies | Should -BeTrue
		}

		It "Should force a step off with Skip" {
			(Resolve-PublishProjectSteps -Skip VerifyMarkers -Configuration @{}).VerifyMarkers | Should -BeFalse
		}

		It "Should force a config-disabled step on with Include" {
			$configuration = @{ PublishProject = @{ Steps = @{ VerifyMarkers = $false } } }

			(Resolve-PublishProjectSteps -Include VerifyMarkers -Configuration $configuration).VerifyMarkers | Should -BeTrue
		}

		It "Should let Skip win over Include" {
			(Resolve-PublishProjectSteps -Skip PruneAppSettings -Include PruneAppSettings -Configuration @{}).PruneAppSettings | Should -BeFalse
		}
	}

	Context "OpenFolder tri-state" {
		It "Should read <Value> from config as <Expected>" -ForEach @(
			@{ Value = $true; Expected = $true }
			@{ Value = $false; Expected = $false }
			@{ Value = "Ask"; Expected = "Ask" }
		) {
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = $Value } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).OpenFolder | Should -Be $Expected
		}

		It "Should fall back to Ask on an unrecognised config value" {
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = "Sometimes" } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).OpenFolder | Should -Be "Ask"
		}

		It "Should read the machine type's value of a per-machine-type hashtable" {
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = @{ Default = "Ask"; Test = $false } } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).OpenFolder | Should -BeFalse
		}

		It "Should fall back to Default when the machine type is not mapped" {
			$global:MachineType = "Laptop"
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = @{ Default = $true; Test = $false } } } }

			(Resolve-PublishProjectSteps -Configuration $configuration).OpenFolder | Should -BeTrue
		}

		It "Should turn OpenFolder off with Skip, even over a config `$true" {
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = $true } } }

			(Resolve-PublishProjectSteps -Skip OpenFolder -Configuration $configuration).OpenFolder | Should -BeFalse
		}

		It "Should turn OpenFolder on with Include, even over a config `$false" {
			$configuration = @{ PublishProject = @{ Steps = @{ OpenFolder = $false } } }

			(Resolve-PublishProjectSteps -Include OpenFolder -Configuration $configuration).OpenFolder | Should -BeTrue
		}

		It "Should let Skip win over Include for OpenFolder and warn" {
			(Resolve-PublishProjectSteps -Skip OpenFolder -Include OpenFolder -Configuration @{}).OpenFolder | Should -BeFalse

			Should -Invoke Write-LogWarning -Times 1 -Exactly
		}
	}
}
