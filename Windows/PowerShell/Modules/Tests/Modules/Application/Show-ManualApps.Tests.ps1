#Requires -Modules Pester

BeforeAll {
	$script:SavedConfiguration = $global:Configuration
	$script:SavedMachineType = $global:MachineType
	$script:SavedMachineSpecificPaths = $global:MachineSpecificPaths

	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Show-ManualApps.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Test-MachineTypeScope.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Expand-Hashtable.ps1"

	$script:MachineKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
	$script:Machine32Key = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
	$script:UserKey = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
}

AfterAll {
	$global:Configuration = $script:SavedConfiguration
	$global:MachineType = $script:SavedMachineType
	$global:MachineSpecificPaths = $script:SavedMachineSpecificPaths
}

Describe "Show-ManualApps" {
	BeforeEach {
		$global:MachineType = 'PC'
		$global:MachineSpecificPaths = @{ Projects = @{ Self = @{ Root = 'C:\dev\MyRepo' } } }
		$global:Configuration = @{
			BasePaths         = @{ PC = @{ Dev = 'C:\dev'; User = 'C:\Users\TestUser' } }
			ValidMachineTypes = @('PC', 'Work')
			ManualApps        = @(@{ Name = 'MyVpn'; Url = 'https://example.com/vpn' })
		}

		# Display names per uninstall key, and the paths that exist.
		$script:Registered = @{}
		$script:ExistingPaths = @()

		# Nothing here reads the real registry or file system.
		Mock Get-ChildItem {
			foreach ($key in $Path) {
				foreach ($displayName in @($script:Registered[$key])) {
					[pscustomobject]@{ DisplayName = $displayName } |
						Add-Member -MemberType ScriptMethod -Name GetValue -Value { param($ValueName) $this.$ValueName } -PassThru
				}
			}
		}
		Mock Test-Path { $script:ExistingPaths -contains $LiteralPath }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "names a missing app with its link" {
		Show-ManualApps

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*MyVpn*https://example.com/vpn*' }
		Should -Invoke Write-LogError -Times 0
	}

	It "prints nothing for an app registered under <Key>" -TestCases @(
		@{ Key = 'MachineKey' }
		@{ Key = 'Machine32Key' }
		@{ Key = 'UserKey' }
	) {
		$script:Registered[(Get-Variable -Name $Key -Scope Script -ValueOnly)] = @('Other', 'myvpn')

		Show-ManualApps

		Should -Invoke Write-LogTitle -Times 0
		Should -Invoke Write-LogWarning -Times 0
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "needs the exact registered name without InstalledName, wildcard characters included" {
		$global:Configuration.ManualApps = @(
			@{ Name = 'MyVpn'; Url = 'https://example.com/vpn' }
			@{ Name = 'Tool [x64]'; Url = 'https://example.com/tool' }
		)
		$script:Registered[$script:MachineKey] = @('MyVpn 7.0', 'Tool [x64]')

		Show-ManualApps

		Should -Invoke Write-LogWarning -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*MyVpn*' }
	}

	It "matches InstalledName as a wildcard pattern" {
		$global:Configuration.ManualApps[0].InstalledName = 'MyVpn*'
		$script:Registered[$script:MachineKey] = @('MyVpn 7.0')

		Show-ManualApps

		Should -Invoke Write-LogWarning -Times 0
	}

	It "leaves out an app of another machine type" {
		$global:Configuration.ManualApps[0].Machine = 'Work'

		Show-ManualApps

		Should -Invoke Write-LogWarning -Times 0
		Should -Invoke Write-LogError -Times 0
	}

	It "checks DetectionPath alone, with its tokens expanded" {
		$global:Configuration.ManualApps = @(
			@{ Name = 'Present'; Url = 'https://example.com/a'; DetectionPath = '{User}/Tools/Present.exe' }
			@{ Name = 'Variable'; Url = 'https://example.com/c'; DetectionPath = '%SystemRoot%\Variable.exe' }
			@{ Name = 'Absent'; Url = 'https://example.com/b'; DetectionPath = '{RepoRoot}\Absent.exe' }
		)
		$script:Registered[$script:MachineKey] = @('Absent')
		$script:ExistingPaths = @('C:\Users\TestUser\Tools\Present.exe', "$env:SystemRoot\Variable.exe")

		Show-ManualApps -All

		Should -Invoke Write-LogError -Times 0
		Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -like '*Present*' }
		Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -like '*Variable*' }
		Should -Invoke Test-Path -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\dev\MyRepo\Absent.exe' }
		Should -Invoke Write-LogWarning -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*Absent*' }
	}

	It "prints nothing and reads no registry for an empty or absent list" {
		$global:Configuration.ManualApps = @()
		Show-ManualApps
		$global:Configuration.Remove('ManualApps')
		Show-ManualApps

		Should -Invoke Get-ChildItem -Times 0
		Should -Invoke Write-LogTitle -Times 0
		Should -Invoke Write-LogStep -Times 0
		Should -Invoke Write-LogError -Times 0
	}

	It "reports an entry with <Problem>, skips it and still checks the next" -TestCases @(
		@{ Problem = 'no hashtable'; Entry = 'MyVpn' }
		@{ Problem = 'no Name'; Entry = @{ Url = 'https://example.com/x' } }
		@{ Problem = 'no Url'; Entry = @{ Name = 'Broken' } }
		@{ Problem = 'an unknown key'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; Link = 'x' } }
		@{ Problem = 'two ways to detect it'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; InstalledName = 'B*'; DetectionPath = 'C:\b.exe' } }
		@{ Problem = 'an invalid pattern'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; InstalledName = '[' } }
		@{ Problem = 'a relative path'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; DetectionPath = 'Tools\b.exe' } }
		@{ Problem = 'an unknown token in its path'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; DetectionPath = '{Nowhere}\b.exe' } }
		@{ Problem = 'an unknown machine type'; Entry = @{ Name = 'Broken'; Url = 'https://example.com/x'; Machine = 'Wrok' } }
	) {
		$global:Configuration.ManualApps = @($Entry, @{ Name = 'Good'; Url = 'https://example.com/good' })

		Show-ManualApps

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*Good*' }
	}

	It "shows the installed ones too with -All" {
		$global:Configuration.ManualApps += @{ Name = 'Absent'; Url = 'https://example.com/b' }
		$script:Registered[$script:MachineKey] = @('MyVpn')

		Show-ManualApps -All

		Should -Invoke Write-LogSuccess -Times 1 -Exactly -ParameterFilter { $Message -like '*MyVpn*' }
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*Absent*' }
	}

	It "says with -All that nothing is listed for this machine" {
		$global:Configuration.ManualApps = @()

		Show-ManualApps -All

		Should -Invoke Write-LogStep -Times 1 -Exactly
		Should -Invoke Write-LogTitle -Times 0
	}

	It "still checks the list when no machine type is resolved" {
		$global:MachineType = $null

		Show-ManualApps

		Should -Invoke Write-LogError -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*MyVpn*' }
	}

	It "reports its own failure instead of throwing" {
		Mock Get-ChildItem { throw "registry unavailable" }

		{ Show-ManualApps } | Should -Not -Throw

		Should -Invoke Write-LogError -Times 1 -Exactly
	}
}
