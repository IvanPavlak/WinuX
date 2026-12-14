#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"

	. "$FunctionsPath\Set-WindowsUpdate.ps1"

	$script:PolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"
	$script:AuPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU"
}

Describe "Set-WindowsUpdate" {
	BeforeEach {
		Mock Test-AdminPrivileges { }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogWarning { }
		Mock Write-LogSuccess { }
		Mock Write-LogError { }
		Mock DetermineMachineType { "Laptop" }
		# No real registry writes: every provider call is mocked.
		Mock Test-Path { $true }
		Mock New-Item { }
		Mock Set-ItemProperty { }
		Mock Remove-ItemProperty { }
	}

	It "-Auto changes nothing when WindowsUpdate is empty (empty base)" {
		$global:Configuration = @{ WindowsUpdate = @{} }

		Set-WindowsUpdate -Auto

		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -like '*WindowsUpdate not configured for `[Laptop`]*' }
	}

	It "-Auto changes nothing when neither the machine type nor Default has an entry" {
		$global:Configuration = @{ WindowsUpdate = @{ PC = @{ Mode = "Disabled" } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "-Auto falls back to the Default entry" {
		$global:Configuration = @{ WindowsUpdate = @{ Default = @{ Mode = "Notify" } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:AuPath -and $Name -eq "NoAutoUpdate" -and $Value -eq 0 -and $Type -eq "DWord" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:AuPath -and $Name -eq "AUOptions" -and $Value -eq 2 -and $Type -eq "DWord" }
		Should -Invoke Set-ItemProperty -Times 2 -Exactly
		Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScheduledInstallDay" }
		Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScheduledInstallTime" }
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "-Auto prefers the machine type entry over Default" {
		$global:Configuration = @{ WindowsUpdate = @{ Default = @{ Mode = "Notify" }; Laptop = @{ Mode = "Disabled" } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "NoAutoUpdate" -and $Value -eq 1 }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Name -eq "AUOptions" }
		Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "AUOptions" }
	}

	It "Scheduled writes the install day and hour" {
		Set-WindowsUpdate -Mode Scheduled -InstallDay Sunday -InstallHour 3

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "NoAutoUpdate" -and $Value -eq 0 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "AUOptions" -and $Value -eq 4 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScheduledInstallDay" -and $Value -eq 1 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScheduledInstallTime" -and $Value -eq 3 }
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "Scheduled writes Everyday as day 0" {
		Set-WindowsUpdate -Mode Scheduled -InstallDay Everyday -InstallHour 22

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScheduledInstallDay" -and $Value -eq 0 }
	}

	It "Scheduled without a day and an hour is skipped with a warning" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Scheduled"; InstallHour = 3 } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*Scheduled needs both InstallDay and InstallHour*" }
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "ignores InstallDay and InstallHour with another mode" {
		Set-WindowsUpdate -Mode Notify -InstallDay Monday -InstallHour 4

		Should -Invoke Write-LogWarning -Times 2 -Exactly -ParameterFilter { $Message -like "*applies to Mode Scheduled only*" }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Name -like "ScheduledInstall*" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "AUOptions" -and $Value -eq 2 }
	}

	It "Disabled sets NoAutoUpdate and removes the other mode values" {
		Set-WindowsUpdate -Mode Disabled

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:AuPath -and $Name -eq "NoAutoUpdate" -and $Value -eq 1 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly
		Should -Invoke Remove-ItemProperty -Times 3 -Exactly -ParameterFilter { $Path -eq $script:AuPath }
	}

	It "Automatic removes every value it manages, active hours included, and writes nothing" {
		Set-WindowsUpdate -Mode Automatic

		Should -Invoke Set-ItemProperty -Times 0
		foreach ($valueName in @("NoAutoUpdate", "AUOptions", "ScheduledInstallDay", "ScheduledInstallTime")) {
			Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:AuPath -and $Name -eq $valueName }
		}
		foreach ($valueName in @("SetActiveHours", "ActiveHoursStart", "ActiveHoursEnd")) {
			Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:PolicyPath -and $Name -eq $valueName }
		}
	}

	It "Automatic with active hours keeps them" {
		Set-WindowsUpdate -Mode Automatic -ActiveHoursStart 8 -ActiveHoursEnd 20

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq $script:PolicyPath -and $Name -eq "SetActiveHours" -and $Value -eq 1 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ActiveHoursStart" -and $Value -eq 8 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ActiveHoursEnd" -and $Value -eq 20 }
		Should -Invoke Remove-ItemProperty -Times 0 -ParameterFilter { $Path -eq $script:PolicyPath }
	}

	It "active hours alone leave the mode values untouched" {
		Set-WindowsUpdate -ActiveHoursStart 7 -ActiveHoursEnd 23

		Should -Invoke Set-ItemProperty -Times 3 -Exactly
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Path -eq $script:AuPath }
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "accepts an active hours window that wraps past midnight" {
		Set-WindowsUpdate -ActiveHoursStart 20 -ActiveHoursEnd 8

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ActiveHoursStart" -and $Value -eq 20 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ActiveHoursEnd" -and $Value -eq 8 }
	}

	It "skips active hours that span more than 18 hours, or none" -TestCases @(
		@{ Start = 6; End = 1 }
		@{ Start = 9; End = 9 }
	) {
		param($Start, $End)

		Set-WindowsUpdate -ActiveHoursStart $Start -ActiveHoursEnd $End

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*must span 1 to 18 hours*" }
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "skips active hours with only one of the two keys" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Notify"; ActiveHoursStart = 8 } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*needs both ActiveHoursStart and ActiveHoursEnd*" }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Path -eq $script:PolicyPath }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "AUOptions" -and $Value -eq 2 }
	}

	It "explicit parameters override the configured values" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Notify" } } }

		Set-WindowsUpdate -Auto -Mode Disabled

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "NoAutoUpdate" -and $Value -eq 1 }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Name -eq "AUOptions" }
	}

	It "an explicit mode drops a configured schedule without warning" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Scheduled"; InstallDay = "Sunday"; InstallHour = 3 } } }

		Set-WindowsUpdate -Auto -Mode Notify

		Should -Invoke Write-LogWarning -Times 0
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "AUOptions" -and $Value -eq 2 }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Name -like "ScheduledInstall*" }
	}

	It "a machine type entry wins over Default even when it is invalid" {
		$global:Configuration = @{ WindowsUpdate = @{ Default = @{ Mode = "Notify" }; Laptop = @{ Mode = "Never" } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*WindowsUpdate.Laptop.Mode must be one of*" }
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "a machine type entry that is not a hashtable is skipped, not replaced by Default" {
		$global:Configuration = @{ WindowsUpdate = @{ Default = @{ Mode = "Notify" }; Laptop = "Disabled" } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*WindowsUpdate.Laptop must be a hashtable*" }
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "warns about InstallDay and InstallHour configured without a mode" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ InstallDay = "Sunday"; InstallHour = 3; ActiveHoursStart = 8; ActiveHoursEnd = 20 } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -Times 2 -Exactly -ParameterFilter { $Message -like "*applies to Mode Scheduled only*" }
		Should -Invoke Set-ItemProperty -Times 3 -Exactly -ParameterFilter { $Path -eq $script:PolicyPath }
		Should -Invoke Set-ItemProperty -Times 0 -ParameterFilter { $Path -eq $script:AuPath }
	}

	It "rejects an hour that is not a whole number" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Scheduled"; InstallDay = "Sunday"; InstallHour = 3.6 } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*InstallHour must be an hour*" }
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "skips an unknown key and a value of the wrong type with a warning" {
		$global:Configuration = @{ WindowsUpdate = @{ Laptop = @{ Mode = "Never"; Deferral = 7; ActiveHoursStart = "8"; ActiveHoursEnd = 20 } } }

		Set-WindowsUpdate -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*Deferral is not a known setting*" }
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*Mode must be one of*" }
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*ActiveHoursStart must be an hour*" }
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
	}

	It "creates a missing policy key before writing" {
		Mock Test-Path { $false }

		Set-WindowsUpdate -Mode Notify

		Should -Invoke New-Item -Times 2 -Exactly -ParameterFilter { $Path -eq $script:AuPath }
		Should -Invoke Remove-ItemProperty -Times 0 -Because "nothing can be removed from a key that does not exist"
	}

	It "without -Auto and without parameters changes nothing and reads no configuration" {
		Mock Get-ConfigSetting { }

		Set-WindowsUpdate

		Should -Invoke Get-ConfigSetting -Times 0
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Remove-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -like "No Windows Update setting passed*" }
	}

	It "reports a failed write as an error instead of throwing" {
		# The real cmdlet reports a failed write as a non-terminating error.
		Mock Set-ItemProperty { Write-Error "Access denied" }

		{ Set-WindowsUpdate -Mode Notify } | Should -Not -Throw

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Access denied*" }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "never writes to the console directly" {
		Set-WindowsUpdate -Mode Notify

		Should -Invoke Write-Host -Times 0
	}
}
