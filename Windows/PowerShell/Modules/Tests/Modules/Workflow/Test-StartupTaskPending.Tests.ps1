#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Workflow\Functions\Test-StartupTaskPending.ps1"
	. "$ModuleRoot\Workflow\Functions\Get-StartupTaskDefinitions.ps1"
	. "$ModuleRoot\Workflow\Functions\Test-StartupTaskDue.ps1"
	# Dot-sourced so they exist to Mock whatever the session's imported modules hold.
	. "$ModuleRoot\Bootstrap\Functions\Test-MachineTypeScope.ps1"
	. "$ModuleRoot\Logging\Functions\Get-LogPath.ps1"

	# One configuration holding the given task entries.
	function New-TestConfiguration {
		param([object[]]$Tasks)
		@{ Startup = @{ Tasks = $Tasks } }
	}

	function Set-TestStamp {
		param(
			[Parameter(Mandatory)][string]$Name,
			[Parameter(Mandatory)][datetime]$Written
		)

		$path = Join-Path $script:Logs ".startup-task-$Name.stamp"
		Set-Content -Path $path -Value "stamp"
		(Get-Item -Path $path -Force).LastWriteTime = $Written
	}
}

Describe "Test-StartupTaskPending" {
	BeforeEach {
		$script:Logs = Join-Path $TestDrive ([System.IO.Path]::GetRandomFileName())
		New-Item -ItemType Directory -Path $script:Logs | Out-Null
		# A Tuesday at noon, far from any daylight-saving change.
		$script:Noon = [datetime]::new(2026, 3, 10, 12, 0, 0)
		$script:MachineInScope = $true
		$script:previousTaskShell = $global:WinuXStartupTaskShell
		$global:WinuXStartupTaskShell = $null

		Mock Test-MachineTypeScope { $script:MachineInScope }
		Mock Get-LogPath { $script:Logs }
	}

	AfterEach {
		$global:WinuXStartupTaskShell = $script:previousTaskShell
	}

	It "has nothing pending when no task is configured" {
		Test-StartupTaskPending -Trigger TerminalOpen -Configuration (New-TestConfiguration -Tasks @()) -Now $script:Noon | Should -BeFalse
	}

	It "is pending when a daily task has not run today" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Daily"; Command = "Get-Date"; Trigger = "TerminalOpen"; Frequency = "OncePerDay" })
		Set-TestStamp -Name "Daily" -Written $script:Noon.AddDays(-1)

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeTrue
	}

	It "has nothing pending once the daily task ran today" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Daily"; Command = "Get-Date"; Trigger = "TerminalOpen"; Frequency = "OncePerDay" })
		Set-TestStamp -Name "Daily" -Written $script:Noon.AddHours(-1)

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeFalse
	}

	It "is pending when a task never ran (no stamp)" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Daily"; Command = "Get-Date"; Trigger = "TerminalOpen"; Frequency = "OncePerDay" })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeTrue
	}

	It "is pending for an EveryTime task whatever its stamp says" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Always"; Command = "Get-Date"; Trigger = "TerminalOpen" })
		Set-TestStamp -Name "Always" -Written $script:Noon

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeTrue
	}

	It "ignores a due task of another trigger" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "AtSignIn"; Command = "Get-Date"; Trigger = "SignIn" })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeFalse
	}

	It "ignores a due task that is disabled" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Off"; Command = "Get-Date"; Trigger = "TerminalOpen"; Enabled = $false })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeFalse
	}

	It "ignores a due task outside this machine's scope" {
		$script:MachineInScope = $false
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Elsewhere"; Command = "Get-Date"; Trigger = "TerminalOpen"; Machine = "Laptop" })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeFalse
	}

	It "is pending when any task is not valid, whatever its trigger, so its error is still reported" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Broken"; Command = "Get-Date"; Trigger = "SignIn"; Frequency = "Hourly" })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeTrue
	}

	It "has nothing pending in a shell started to run a startup task" {
		$global:WinuXStartupTaskShell = $true
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Always"; Command = "Get-Date"; Trigger = "TerminalOpen" })

		Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon | Should -BeFalse
	}

	It "reads the stamp from the log directory under the task's name" {
		$configuration = New-TestConfiguration -Tasks @(@{ Name = "Daily"; Command = "Get-Date"; Trigger = "TerminalOpen"; Frequency = "OncePerDay" })
		Set-TestStamp -Name "Daily" -Written $script:Noon.AddHours(-1)

		$null = Test-StartupTaskPending -Trigger TerminalOpen -Configuration $configuration -Now $script:Noon

		Should -Invoke Get-LogPath -Times 1 -Exactly
	}
}
