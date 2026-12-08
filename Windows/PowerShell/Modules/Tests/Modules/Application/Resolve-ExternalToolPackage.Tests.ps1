#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-ConfigSetting.ps1"
	. "$ModuleRoot\Application\Functions\Get-ExternalToolSettings.ps1"
	. "$ModuleRoot\Application\Functions\Resolve-ExternalToolPackage.ps1"

	# Which package managers this machine has is decided by each test, never by the real PATH.
	function Test-ExternalTool { param([string]$Name) }
}

Describe "Resolve-ExternalToolPackage" {
	BeforeEach {
		$script:InstalledManagers = @('winget', 'scoop', 'choco')
		Mock Test-ExternalTool { $script:InstalledManagers -contains $Name }

		$script:Configuration = @{
			PackageManagers = @("WinGet", "Scoop")
			ExternalTools   = @{
				Tools = @{
					'winux-tool'      = @{ WinGet = 'Vendor.Tool'; Scoop = 'tool'; Chocolatey = 'tool-choco' }
					'winux-scoop'     = @{ Scoop = 'scoop-only' }
					'winux-choco'     = @{ Chocolatey = 'choco-only' }
					'winux-hinted'    = @{ WinGet = 'Vendor.Hinted'; Hint = 'read the install page first' }
					'winux-hint-only' = @{ Hint = 'install it by hand' }
				}
			}
		}
	}

	It "takes the first configured package manager that has an id" {
		$package = Resolve-ExternalToolPackage -Name winux-tool -Configuration $script:Configuration

		$package.PackageManager | Should -Be 'WinGet'
		$package.Id | Should -Be 'Vendor.Tool'
		$package.CanInstall | Should -BeTrue
		$package.Hint | Should -Be 'winget install Vendor.Tool'
	}

	It "follows the order of PackageManagers" {
		$script:Configuration.PackageManagers = @("Scoop", "WinGet")

		$package = Resolve-ExternalToolPackage -Name winux-tool -Configuration $script:Configuration

		$package.PackageManager | Should -Be 'Scoop'
		$package.Id | Should -Be 'tool'
	}

	It "skips a configured package manager that is not installed" {
		$script:InstalledManagers = @('scoop')

		$package = Resolve-ExternalToolPackage -Name winux-tool -Configuration $script:Configuration

		$package.PackageManager | Should -Be 'Scoop'
		$package.Hint | Should -Be 'scoop install tool'
	}

	It "skips a package manager without an id for the tool" {
		$package = Resolve-ExternalToolPackage -Name winux-scoop -Configuration $script:Configuration

		$package.PackageManager | Should -Be 'Scoop'
		$package.Id | Should -Be 'scoop-only'
	}

	It "never installs with a package manager that is not in PackageManagers, but still names it in the hint" {
		$package = Resolve-ExternalToolPackage -Name winux-choco -Configuration $script:Configuration

		$package.CanInstall | Should -BeFalse
		$package.PackageManager | Should -BeNullOrEmpty
		$package.Hint | Should -Be 'choco install choco-only'
	}

	It "cannot install when no package manager is installed, and hints at the first configured one with an id" {
		$script:InstalledManagers = @()

		$package = Resolve-ExternalToolPackage -Name winux-tool -Configuration $script:Configuration

		$package.CanInstall | Should -BeFalse
		$package.Hint | Should -Be 'winget install Vendor.Tool'
	}

	It "lets the entry's own Hint replace the install command" {
		$package = Resolve-ExternalToolPackage -Name winux-hinted -Configuration $script:Configuration

		$package.CanInstall | Should -BeTrue
		$package.Hint | Should -Be 'read the install page first'
	}

	It "reports a tool with a Hint and no id without offering it" {
		$package = Resolve-ExternalToolPackage -Name winux-hint-only -Configuration $script:Configuration

		$package.CanInstall | Should -BeFalse
		$package.Hint | Should -Be 'install it by hand'
	}

	It "returns no package and no hint for a tool the catalog does not list" {
		$package = Resolve-ExternalToolPackage -Name winux-unknown -Configuration $script:Configuration

		$package.Name | Should -Be 'winux-unknown'
		$package.CanInstall | Should -BeFalse
		$package.Hint | Should -Be ''
	}

	It "finds the tool whatever the case of its name" {
		(Resolve-ExternalToolPackage -Name WINUX-TOOL -Configuration $script:Configuration).CanInstall | Should -BeTrue
	}

	It "cannot install when the configuration has no ExternalTools section" {
		(Resolve-ExternalToolPackage -Name winux-tool -Configuration @{ PackageManagers = @("WinGet") }).CanInstall | Should -BeFalse
	}
}
