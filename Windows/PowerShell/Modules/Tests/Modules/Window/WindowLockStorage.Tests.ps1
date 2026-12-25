#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Get-WindowLock.ps1"
	. "$FunctionsPath\Save-WindowLock.ps1"

	function Get-SignInTime { }
	function Test-WindowExists { param([IntPtr]$Handle, [int]$ProcessId) }

	$script:TestDirectory = Join-Path $env:TEMP ("WindowLockTests_" + $PID)
	$script:TestPath = Join-Path $script:TestDirectory "WindowLocks.json"
	$script:ShellStart = (Get-Process -Id $PID).StartTime.ToUniversalTime()

	function New-TestLock {
		param($Name, $Pattern = '', $Until = 'Login', $CreatedUtc = [datetime]::UtcNow, $OwnerId = $PID, $ShellStartUtc = $script:ShellStart, $Handle = 11)
		[PSCustomObject]@{
			Name = $Name; Pattern = $Pattern; Until = $Until; CreatedUtc = $CreatedUtc; ShellId = $OwnerId; ShellStartUtc = $ShellStartUtc
			Windows = @([PSCustomObject]@{ Handle = $Handle; ProcessId = 1; ProcessName = 'firefox'; Title = $Name })
		}
	}
}

Describe "Window lock storage" {
	BeforeEach {
		if (Test-Path $script:TestDirectory) { Remove-Item $script:TestDirectory -Recurse -Force }
		Mock Write-LogWarning { }
		Mock Get-SignInTime { [datetime]::UtcNow.AddHours(-1) }
		Mock Test-WindowExists { $true }
	}

	AfterAll {
		if (Test-Path $script:TestDirectory) { Remove-Item $script:TestDirectory -Recurse -Force }
	}

	It "returns nothing, without a warning, when nothing was ever locked" {
		@(Get-WindowLock -Path $script:TestPath).Count | Should -Be 0
		Should -Invoke Write-LogWarning -Times 0
	}

	It "reads back what was saved and leaves no temporary file" {
		Save-WindowLock -Path $script:TestPath -Lock @((New-TestLock -Name 'Mail'), (New-TestLock -Name 'YouTube' -Pattern 'YouTube'))

		$locks = @(Get-WindowLock -Path $script:TestPath)

		$locks.Name | Should -Be @('Mail', 'YouTube')
		$locks[0].Windows[0].Handle | Should -Be 11
		@(Get-ChildItem $script:TestDirectory).Name | Should -Be @('WindowLocks.json')
	}

	It "releases everything when an empty list is saved" {
		Save-WindowLock -Path $script:TestPath -Lock @((New-TestLock -Name 'Mail'))
		Save-WindowLock -Path $script:TestPath -Lock @()

		@(Get-WindowLock -Path $script:TestPath).Count | Should -Be 0
	}

	It "throws when it cannot write, so no caller reports a lock that does not exist" {
		New-Item -ItemType Directory -Path $script:TestDirectory -Force | Out-Null
		$notAFolder = Join-Path $script:TestDirectory "file"
		Set-Content -LiteralPath $notAFolder -Value 'x'

		{ Save-WindowLock -Path (Join-Path $notAFolder "WindowLocks.json") -Lock @() } | Should -Throw
	}

	It "warns and locks nothing when the file cannot be read" {
		New-Item -ItemType Directory -Path $script:TestDirectory -Force | Out-Null
		Set-Content -LiteralPath $script:TestPath -Value '{ broken'

		@(Get-WindowLock -Path $script:TestPath).Count | Should -Be 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "ends every lock made before the current sign-in" {
		Save-WindowLock -Path $script:TestPath -Lock @(
			(New-TestLock -Name 'before' -Pattern 'a' -CreatedUtc ([datetime]::UtcNow.AddHours(-2))),
			(New-TestLock -Name 'since' -Pattern 'b' -CreatedUtc ([datetime]::UtcNow.AddMinutes(-30)))
		)

		@(Get-WindowLock -Path $script:TestPath).Name | Should -Be @('since')
	}

	It "ends a Session lock with its shell, and does not take a reused process ID for that shell" {
		$ended = Start-Process -FilePath "$env:SystemRoot\System32\cmd.exe" -ArgumentList '/c exit' -WindowStyle Hidden -PassThru
		$ended.WaitForExit()
		Save-WindowLock -Path $script:TestPath -Lock @(
			(New-TestLock -Name 'open shell' -Pattern 'a' -Until 'Session'),
			(New-TestLock -Name 'closed shell' -Pattern 'b' -Until 'Session' -OwnerId $ended.Id),
			(New-TestLock -Name 'other process' -Pattern 'c' -Until 'Session' -ShellStartUtc $script:ShellStart.AddHours(-1))
		)

		@(Get-WindowLock -Path $script:TestPath).Name | Should -Be @('open shell')
	}

	It "keeps a Session lock while its shell runs but hides its start time, as an elevated one does" {
		Mock Get-Process {
			[PSCustomObject]@{ Id = $Id } | Add-Member -MemberType ScriptProperty -Name StartTime -Value { throw "Access is denied" } -PassThru
		}
		Save-WindowLock -Path $script:TestPath -Lock @((New-TestLock -Name 'elevated shell' -Pattern 'a' -Until 'Session'))

		@(Get-WindowLock -Path $script:TestPath).Name | Should -Be @('elevated shell')
	}

	It "ends a picked window's lock with the window, and keeps the lock on a text" {
		Mock Test-WindowExists { $false }
		Save-WindowLock -Path $script:TestPath -Lock @((New-TestLock -Name 'Mail'), (New-TestLock -Name 'YouTube' -Pattern 'YouTube'))

		@(Get-WindowLock -Path $script:TestPath).Name | Should -Be @('YouTube')
	}
}
