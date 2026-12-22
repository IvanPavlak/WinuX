#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Invoke-WinGetPackage.ps1"
	. "$ModuleRoot\System\Functions\Invoke-UnelevatedCommand.ps1"
	. "$ModuleRoot\System\Functions\Invoke-PackageManagerCommand.ps1"

	# A stand-in, so the tests neither need winget nor ever run it.
	function winget { }
}

Describe "Invoke-WinGetPackage" {
	BeforeEach {
		Mock Test-AdminPrivileges { $true }
		Mock Write-LogStep { }
		Mock Invoke-UnelevatedCommand { [pscustomobject]@{ Output = @('done'); ExitCode = 0; TimedOut = $false } }
		Mock Invoke-PackageManagerCommand { '0x1 : CODE'; 'What the code means' } -ParameterFilter { $Arguments[0] -eq 'error' }

		# The exit codes winget answers with, one per call; the last one repeats.
		$script:ExitCodes = @(0)
		$script:Calls = [System.Collections.Generic.List[string]]::new()
		Mock winget {
			$script:Calls.Add("$args")
			$global:LASTEXITCODE = $script:ExitCodes[[Math]::Min($script:Calls.Count, $script:ExitCodes.Count) - 1]
			'some output'
			'Installer failed with exit code: 1603'
		}
	}

	It "updates the exact app, unattended, and returns only the result object" {
		$result = @(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade -Source winget)

		$result.Count | Should -Be 1
		$result[0].Outcome | Should -Be 'Updated'
		$script:Calls.Count | Should -Be 1
		$script:Calls[0] | Should -BeLike 'upgrade --id Some.App --exact --include-unknown --silent --source winget*--disable-interactivity'
	}

	It "passes version and scope to an install" {
		$result = Invoke-WinGetPackage -AppId 'Some.App' -Action Install -Version '1.2' -Scope machine

		$result.Outcome | Should -Be 'Installed'
		$script:Calls[0] | Should -BeLike 'install Some.App --version 1.2 --scope machine*'
	}

	It "never combines an interactive run with --disable-interactivity or --silent" {
		Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade -Interactive | Out-Null

		$script:Calls[0] | Should -BeLike '*--interactive*'
		$script:Calls[0] | Should -Not -BeLike '*--disable-interactivity*'
		$script:Calls[0] | Should -Not -BeLike '*--silent*'
	}

	It "runs a per-user app winget refuses as administrator once more without the privileges" {
		$script:ExitCodes = @(-1978335107)

		$result = Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade

		$result.Outcome | Should -Be 'Updated'
		$result.Unelevated | Should -BeTrue
		$script:Calls.Count | Should -Be 1
		Should -Invoke Invoke-UnelevatedCommand -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'winget' -and $ArgumentList -contains 'Some.App' }
	}

	It "reports a failure when the run without the privileges is refused as well, instead of looping" {
		$script:ExitCodes = @(-1978335107)
		Mock Invoke-UnelevatedCommand { [pscustomobject]@{ Output = @(); ExitCode = -1978335107; TimedOut = $false } }

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Outcome | Should -Be 'Failed'

		Should -Invoke Invoke-UnelevatedCommand -Times 1 -Exactly
	}

	It "reports a failure with the reason when the run without the privileges times out" {
		$script:ExitCodes = @(-1978335107)
		Mock Invoke-UnelevatedCommand { [pscustomobject]@{ Output = @(); ExitCode = $null; TimedOut = $true } }

		$result = Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade

		$result.Outcome | Should -Be 'Failed'
		$result.Reason | Should -Not -BeNullOrEmpty
	}

	It "reports a failure with the reason when the run without the privileges cannot start" {
		$script:ExitCodes = @(-1978335107)
		Mock Invoke-UnelevatedCommand { throw 'no signed-in user' }

		$result = Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade

		$result.Outcome | Should -Be 'Failed'
		$result.Reason | Should -BeLike '*no signed-in user*'
	}

	It "installs for the user without the privileges from the start" {
		(Invoke-WinGetPackage -AppId 'Some.App' -Action Install -Scope user).Outcome | Should -Be 'Installed'

		$script:Calls.Count | Should -Be 0
		Should -Invoke Invoke-UnelevatedCommand -Times 1 -Exactly
	}

	It "tries the English installer when no installer fits the languages of Windows" {
		$script:ExitCodes = @(-1978335189, 0)

		$result = Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade

		$result.Outcome | Should -Be 'Updated'
		$script:Calls.Count | Should -Be 2
		$script:Calls[1] | Should -BeLike '*--locale en'
	}

	It "gives up after both English tags, and says winget cannot update the app" {
		$script:ExitCodes = @(-1978335189)

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Outcome | Should -Be 'NotSupported'

		$script:Calls.Count | Should -Be 3
		$script:Calls[2] | Should -BeLike '*--locale en-US'
	}

	It "takes an install of an app that is already there as current" -ForEach @(
		@{ Code = -1978335189 }
		@{ Code = -1978335135 }
	) {
		$script:ExitCodes = @($Code)

		(Invoke-WinGetPackage -AppId 'moniker' -Action Install).Outcome | Should -Be 'Current'

		$script:Calls.Count | Should -Be 1
	}

	It "maps exit code <Code> to <Outcome>" -ForEach @(
		@{ Code = -1978334967; Outcome = 'Updated' }
		@{ Code = -1978335090; Outcome = 'NotSupported' }
		@{ Code = -1978334956; Outcome = 'NotSupported' }
		@{ Code = -1978335212; Outcome = 'Failed' }
	) {
		$script:ExitCodes = @($Code)

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Outcome | Should -Be $Outcome
	}

	It "gives winget's description of the code as the reason" {
		$script:ExitCodes = @(-1978335212)

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Reason | Should -Be 'What the code means'
	}

	It "adds winget's last line when the installer itself failed" {
		$script:ExitCodes = @(-1978335226)

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Reason | Should -BeLike 'What the code means*1603'
	}

	It "falls back to winget's last line when the code has no description" {
		$script:ExitCodes = @(42)
		Mock Invoke-PackageManagerCommand { throw 'stalled' } -ParameterFilter { $Arguments[0] -eq 'error' }

		(Invoke-WinGetPackage -AppId 'Some.App' -Action Upgrade).Reason | Should -BeLike '*1603'
	}
}
