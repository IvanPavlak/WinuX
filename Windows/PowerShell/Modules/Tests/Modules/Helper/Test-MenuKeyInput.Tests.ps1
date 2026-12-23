#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Test-InteractiveSession.ps1"
	. "$ModuleRoot\Helper\Functions\Test-MenuKeyInput.ps1"
}

Describe "Test-MenuKeyInput" {
	It "is false when nobody can answer" {
		Mock Test-InteractiveSession { $false }

		Test-MenuKeyInput | Should -BeFalse
	}

	It "is false when the check itself fails" {
		Mock Test-InteractiveSession { throw 'no console' }

		Test-MenuKeyInput | Should -BeFalse
	}

	It "is false in a shell whose output is redirected" {
		$functions = "$ModuleRoot\Helper\Functions"
		$result = & ([System.Environment]::ProcessPath) -NoProfile -Command ". '$functions\Test-InteractiveSession.ps1'; . '$functions\Test-MenuKeyInput.ps1'; Test-MenuKeyInput"

		"$result".Trim() | Should -Be "False"
	}
}

Describe "Test-MenuKeyInput in a console of its own" -Tag 'Integration' {
	It "is false in a shell started with <Switch>" -ForEach @(
		@{ Switch = '-NonInteractive' }
		@{ Switch = '-noni' }
	) {
		# Not redirected, so only the switch can turn the keys off.
		$child = Join-Path $TestDrive 'check.ps1'
		$resultPath = Join-Path $TestDrive 'check.txt'
		Set-Content -LiteralPath $child -Value @(
			'param($Functions, $ResultPath)'
			'. "$Functions\Test-InteractiveSession.ps1"; . "$Functions\Test-MenuKeyInput.ps1"'
			'"$([Console]::IsOutputRedirected) $(Test-MenuKeyInput)" | Set-Content -LiteralPath $ResultPath'
		)

		$process = Start-Process -FilePath ([System.Environment]::ProcessPath) -WindowStyle Hidden -PassThru -ArgumentList @(
			'-NoProfile', $Switch, '-ExecutionPolicy', 'Bypass', '-File', "`"$child`"", "`"$ModuleRoot\Helper\Functions`"", "`"$resultPath`"")
		if (-not $process.WaitForExit(30000)) { $process.Kill() }

		Get-Content -LiteralPath $resultPath | Should -Be 'False False'
	}
}
