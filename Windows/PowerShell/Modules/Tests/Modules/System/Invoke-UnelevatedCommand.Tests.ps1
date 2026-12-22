#Requires -Modules Pester

# Integration: the task's own command line is started as a real process, so the arguments, the
# output and the exit code make the whole trip. Only the Task Scheduler is replaced.
Describe "Invoke-UnelevatedCommand" -Tag 'Integration' {
	BeforeAll {
		$ModuleRoot = (Get-RepositoryPath).Modules

		. "$ModuleRoot\System\Functions\Invoke-UnelevatedCommand.ps1"
		. "$ModuleRoot\Helper\Functions\Invoke-ProcessWithTimeout.ps1"
		. "$ModuleRoot\Helper\Functions\Get-PwshPath.ps1"

		# Stand-ins, so the mocks attach to these and the real Task Scheduler is never touched.
		function New-ScheduledTaskAction { [CmdletBinding()] param($Execute, $Argument) }
		function New-ScheduledTaskPrincipal { [CmdletBinding()] param($UserId, $LogonType, $RunLevel) }
		function New-ScheduledTaskSettingsSet { [CmdletBinding()] param([switch]$AllowStartIfOnBatteries, [switch]$DontStopIfGoingOnBatteries, $ExecutionTimeLimit) }
		function Register-ScheduledTask { [CmdletBinding()] param($TaskPath, $TaskName, $Action, $Principal, $Settings, $Description) }
		function Start-ScheduledTask { [CmdletBinding()] param($TaskPath, $TaskName) }
		function Unregister-ScheduledTask { [CmdletBinding()] param($TaskPath, $TaskName, [switch]$Confirm) }

		$script:Pwsh = [System.Environment]::ProcessPath
	}

	BeforeEach {
		$script:Encoded = $null
		$script:Runner = $null

		Mock Test-AdminPrivileges { $true }
		Mock Write-LogDebug { }
		Mock New-ScheduledTaskAction { $script:Encoded = ($Argument -split '-EncodedCommand ')[1] }
		Mock New-ScheduledTaskPrincipal { }
		Mock New-ScheduledTaskSettingsSet { }
		Mock Register-ScheduledTask { }
		Mock Unregister-ScheduledTask { }
		Mock Start-ScheduledTask {
			$script:Runner = Start-Process -FilePath $script:Pwsh -ArgumentList '-NoProfile', '-NonInteractive', '-EncodedCommand', $script:Encoded -WindowStyle Hidden -PassThru
		}

		$script:FoldersBefore = @(Get-ChildItem ([System.IO.Path]::GetTempPath()) -Directory -Filter 'WinuX-Unelevated_*').Count
	}

	AfterEach {
		if ($script:Runner -and -not $script:Runner.HasExited) { $script:Runner.Kill($true) }
	}

	It "runs the program directly when the shell is not elevated" {
		Mock Test-AdminPrivileges { $false }
		Mock Invoke-ProcessWithTimeout { [pscustomobject]@{ Output = @('direct'); ExitCode = 0; TimedOut = $false } }

		(Invoke-UnelevatedCommand -FilePath 'winget' -ArgumentList '--version').Output | Should -Be 'direct'

		Should -Invoke Register-ScheduledTask -Times 0
	}

	It "registers the task without elevation, for the user of this shell" {
		Invoke-UnelevatedCommand -FilePath $script:Pwsh -ArgumentList '-NoProfile', '-Command', 'exit 0' | Out-Null

		Should -Invoke New-ScheduledTaskPrincipal -Times 1 -Exactly -ParameterFilter {
			"$RunLevel" -eq 'Limited' -and $UserId -eq [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
		}
	}

	It "brings back output and exit code, with quotes, dollar signs and accents in an argument intact" {
		$accents = "$([char]0x010D)$([char]0x017E)"
		$result = Invoke-UnelevatedCommand -FilePath $script:Pwsh -ArgumentList '-NoProfile', '-Command', "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new(); Write-Output 'a `"b`" `$env:TEMP $accents'; exit 7"

		$result.Output | Should -Be "a `"b`" `$env:TEMP $accents"
		$result.ExitCode | Should -Be 7
		$result.TimedOut | Should -BeFalse
	}

	It "stops a program that runs past the limit, and reports the timeout" {
		$result = Invoke-UnelevatedCommand -FilePath $script:Pwsh -ArgumentList '-NoProfile', '-Command', 'Start-Sleep 120' -TimeoutSeconds 2

		$result.TimedOut | Should -BeTrue
		$result.ExitCode | Should -BeNullOrEmpty
		$script:Runner.WaitForExit(10000) | Should -BeTrue
	}

	It "throws when the program does not exist" {
		{ Invoke-UnelevatedCommand -FilePath 'winux-no-such-program' } | Should -Throw '*winux-no-such-program*'
	}

	It "removes the task and the folder after a run, and after an error" {
		Invoke-UnelevatedCommand -FilePath $script:Pwsh -ArgumentList '-NoProfile', '-Command', 'exit 0' | Out-Null
		Mock Start-ScheduledTask { throw 'cannot start' }
		{ Invoke-UnelevatedCommand -FilePath 'winget' } | Should -Throw '*cannot start*'

		Should -Invoke Unregister-ScheduledTask -Times 2 -Exactly
		@(Get-ChildItem ([System.IO.Path]::GetTempPath()) -Directory -Filter 'WinuX-Unelevated_*').Count | Should -Be $script:FoldersBefore
	}
}
