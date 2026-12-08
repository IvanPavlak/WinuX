#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Application\Functions\Get-ExternalToolSettings.ps1"
}

Describe "Get-ExternalToolSettings" {
	It "returns Ask and an empty catalog when the section is absent" {
		$settings = Get-ExternalToolSettings -Configuration @{}

		$settings.Mode | Should -Be "Ask"
		$settings.Tools.Count | Should -Be 0
		@($settings.Keys | Sort-Object) | Should -Be @("Mode", "Tools")
	}

	It "returns Ask when the section has no Mode" {
		(Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Tools = @{} } }).Mode | Should -Be "Ask"
	}

	It "reads Mode whatever its case and returns the canonical spelling" {
		(Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Mode = "never" } }).Mode | Should -BeExactly "Never"
		(Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Mode = " ASK " } }).Mode | Should -BeExactly "Ask"
	}

	It "throws for any other Mode" {
		{ Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Mode = "Always" } } } | Should -Throw
		{ Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Mode = "" } } } | Should -Throw
	}

	It "returns the catalog entries" {
		$configuration = @{ ExternalTools = @{ Tools = @{ 'winux-tool' = @{ WinGet = 'Vendor.Tool' } } } }

		$settings = Get-ExternalToolSettings -Configuration $configuration

		$settings.Tools['winux-tool'].WinGet | Should -Be 'Vendor.Tool'
	}

	It "leaves out an entry that is not a hashtable" {
		$configuration = @{ ExternalTools = @{ Tools = @{ 'winux-tool' = 'Vendor.Tool'; 'winux-other' = @{ Scoop = 'other' } } } }

		$settings = Get-ExternalToolSettings -Configuration $configuration

		@($settings.Tools.Keys) | Should -Be @('winux-other')
	}

	It "returns an empty catalog when Tools is not a hashtable" {
		(Get-ExternalToolSettings -Configuration @{ ExternalTools = @{ Tools = "yt-dlp" } }).Tools.Count | Should -Be 0
	}
}
