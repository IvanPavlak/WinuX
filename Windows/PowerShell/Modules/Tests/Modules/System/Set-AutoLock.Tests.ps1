#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$ModuleRoot\Helper\Functions\Test-ConfigValue.ps1"

	. "$FunctionsPath\Set-AutoLock.ps1"
}

Describe "Set-AutoLock" {
	BeforeEach {
		Mock Test-AdminPrivileges { }
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogWarning { }
		Mock Write-LogSuccess { }
		Mock Write-LogError { }
		Mock DetermineMachineType { "Laptop" }
		# A mocked powercfg sets no exit code, so start every test from a clean one.
		$global:LASTEXITCODE = 0
		Mock powercfg {
			if ($args[0] -eq "/list") {
				"Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced) *"
				"Power Scheme GUID: 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c  (High performance)"
			}
		}
		# No real registry writes: every provider call is mocked.
		Mock Test-Path { $true }
		Mock New-Item { }
		Mock Set-ItemProperty { }
		Mock Get-ItemProperty { $null }
	}

	It "-Auto changes nothing when AutoLock is empty (empty base)" {
		$global:Configuration = @{ AutoLock = @{} }

		Set-AutoLock -Auto

		Should -Invoke powercfg -Times 0
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -like '*AutoLock not configured for `[Laptop`]*' }
	}

	It "-Auto changes nothing when the machine type has no entry" {
		$global:Configuration = @{ AutoLock = @{ PC = @{ ScreenSaver = $false } } }

		Set-AutoLock -Auto

		Should -Invoke powercfg -Times 0
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "-Auto applies a full never-lock entry to every power scheme and the registry" {
		$global:Configuration = @{
			AutoLock = @{
				Laptop = @{
					RequireSignInPluggedIn = $false
					RequireSignInOnBattery = $false
					ScreenSaver            = $false
					ScreenSaverLock        = $false
					InactivityLockSeconds  = 0
					DynamicLock            = $false
				}
			}
		}

		Set-AutoLock -Auto

		Should -Invoke powercfg -Times 2 -Exactly -ParameterFilter { $args[0] -eq "/SETACVALUEINDEX" -and $args[2] -eq "SUB_NONE" -and $args[3] -eq "CONSOLELOCK" -and $args[4] -eq 0 }
		Should -Invoke powercfg -Times 2 -Exactly -ParameterFilter { $args[0] -eq "/SETDCVALUEINDEX" -and $args[2] -eq "SUB_NONE" -and $args[3] -eq "CONSOLELOCK" -and $args[4] -eq 0 }
		Should -Invoke powercfg -Times 1 -Exactly -ParameterFilter { $args[0] -eq "/SETACTIVE" }

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq "HKCU:\Control Panel\Desktop" -and $Name -eq "DelayLockInterval" -and $Value -eq -1 -and $Type -eq "DWord" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq "HKCU:\Control Panel\Desktop" -and $Name -eq "ScreenSaveActive" -and $Value -eq "0" -and $Type -eq "String" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -eq "HKCU:\Control Panel\Desktop" -and $Name -eq "ScreenSaverIsSecure" -and $Value -eq "0" -and $Type -eq "String" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -like "HKLM:*\Policies\System" -and $Name -eq "InactivityTimeoutSecs" -and $Value -eq 0 -and $Type -eq "DWord" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Path -like "HKCU:*\Winlogon" -and $Name -eq "EnableGoodbye" -and $Value -eq 0 -and $Type -eq "DWord" }
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "leaves a setting that is left out unmanaged" {
		$global:Configuration = @{ AutoLock = @{ Laptop = @{ ScreenSaver = $false } } }

		Set-AutoLock -Auto

		Should -Invoke powercfg -Times 0 -Because "no sign-in key was configured"
		Should -Invoke Set-ItemProperty -Times 1 -Exactly
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScreenSaveActive" }
	}

	It "does not touch DelayLockInterval when only one power state turns sign-in off" {
		$global:Configuration = @{ AutoLock = @{ Laptop = @{ RequireSignInPluggedIn = $false } } }

		Set-AutoLock -Auto

		Should -Invoke powercfg -Times 2 -Exactly -ParameterFilter { $args[0] -eq "/SETACVALUEINDEX" -and $args[3] -eq "CONSOLELOCK" }
		Should -Invoke powercfg -Times 0 -ParameterFilter { $args[0] -eq "/SETDCVALUEINDEX" }
		Should -Invoke Set-ItemProperty -Times 0
	}

	It "turns DelayLockInterval from Never back to every time when sign-in is required again" {
		Mock Get-ItemProperty { [PSCustomObject]@{ DelayLockInterval = -1 } }

		Set-AutoLock -RequireSignInPluggedIn $true

		Should -Invoke powercfg -Times 2 -Exactly -ParameterFilter { $args[0] -eq "/SETACVALUEINDEX" -and $args[3] -eq "CONSOLELOCK" -and $args[4] -eq 1 }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "DelayLockInterval" -and $Value -eq 0 }
	}

	It "explicit parameters override the configured values" {
		$global:Configuration = @{ AutoLock = @{ Laptop = @{ ScreenSaver = $false; DynamicLock = $false } } }

		Set-AutoLock -Auto -DynamicLock $true

		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "ScreenSaveActive" -and $Value -eq "0" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "EnableGoodbye" -and $Value -eq 1 }
	}

	It "skips an unknown key and a value of the wrong type with a warning" {
		$global:Configuration = @{ AutoLock = @{ Laptop = @{ LockSoon = $true; ScreenSaver = "no"; InactivityLockSeconds = -5; DynamicLock = $false } } }

		Set-AutoLock -Auto

		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*LockSoon*" }
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*ScreenSaver must be*" }
		Should -Invoke Write-LogWarning -ParameterFilter { $Message -like "*InactivityLockSeconds must be*" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "EnableGoodbye" }
	}

	It "creates a missing registry key before writing" {
		Mock Test-Path { $false }

		Set-AutoLock -InactivityLockSeconds 900

		Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { $Path -like "HKLM:*\Policies\System" }
		Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq "InactivityTimeoutSecs" -and $Value -eq 900 }
	}

	It "without -Auto and without parameters changes nothing and reads no configuration" {
		Mock Get-ConfigSetting { }

		Set-AutoLock

		Should -Invoke Get-ConfigSetting -Times 0
		Should -Invoke powercfg -Times 0
		Should -Invoke Set-ItemProperty -Times 0
		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -like "No lock setting passed*" }
	}

	It "reports a failed write as an error instead of logging success" {
		# The real cmdlet reports a failed write as a non-terminating error.
		Mock Set-ItemProperty { Write-Error "Access denied" }

		{ Set-AutoLock -ScreenSaver $false } | Should -Not -Throw

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Access denied*" }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "reports a failed powercfg call as an error instead of logging success" {
		Mock powercfg {
			if ($args[0] -eq "/list") {
				"Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced) *"
			}
			elseif ($args[0] -eq "/SETACVALUEINDEX") {
				$global:LASTEXITCODE = 1
				"Access denied."
			}
		}

		Set-AutoLock -RequireSignInPluggedIn $false

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*RequireSignInPluggedIn*exit code 1*Access denied*" }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "never writes to the console directly" {
		Set-AutoLock -ScreenSaver $false

		Should -Invoke Write-Host -Times 0
	}
}
