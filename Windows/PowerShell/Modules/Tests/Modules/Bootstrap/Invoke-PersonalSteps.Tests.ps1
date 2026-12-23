#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineType = $global:MachineType

	$BootstrapFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions"
	. "$BootstrapFunctionsPath\Invoke-PersonalSteps.ps1"
	# Dot-source the machine-scope gate so gating resolves even in sessions whose imported
	# Bootstrap module predates the Test-MachineTypeScope export.
	. "$BootstrapFunctionsPath\Test-MachineTypeScope.ps1"
	# The process seam and the placeholder expansion, likewise.
	. "$BootstrapFunctionsPath\Invoke-PersonalStepCommand.ps1"
	. "$BootstrapFunctionsPath\Expand-Hashtable.ps1"
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineType = $script:OriginalMachineType
}

Describe "Invoke-PersonalSteps" {
	BeforeEach {
		$global:MachineType = 'Test'
		$global:Configuration = @{ BootstrapConfig = @{ PersonalSteps = @() } }

		Mock Write-Host { }
		Mock Test-AdminPrivileges { }
		Mock Write-LogTitle { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogDebug { }
		Mock Write-LogStep { }
		# The process seam: no test in this file starts a real process.
		Mock Invoke-PersonalStepCommand { 0 }
		# Rename-Machine / Start-Win11Debloat are real exported commands that nothing in this
		# test file calls otherwise, so they cleanly probe which entries actually ran.
		Mock Rename-Machine { }
		Mock Start-Win11Debloat { }
	}

	It "verifies administrator privileges before running any step" {
		Invoke-PersonalSteps

		Should -Invoke Test-AdminPrivileges -Times 1 -Exactly
	}

	It "runs resolvable string entries and warns on unresolvable ones" {
		$global:Configuration.BootstrapConfig = @{ PersonalSteps = @('Rename-Machine', 'Install-MissingPersonalTool') }

		Invoke-PersonalSteps

		Should -Invoke Rename-Machine -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*Install-MissingPersonalTool*" }
	}

	It "warns and runs nothing when no personal steps are configured" {
		Invoke-PersonalSteps

		$global:Configuration = @{ BootstrapConfig = @{ } }
		Invoke-PersonalSteps

		Should -Invoke Rename-Machine -Times 0
		Should -Invoke Write-LogWarning -Times 2 -Exactly -ParameterFilter { $Message -like "*No personal steps configured*" }
		Should -Invoke Write-LogError -Times 0
	}

	It "warns when no configured step applies to the machine type" {
		$global:Configuration.ValidMachineTypes = @('PC', 'Laptop', 'Work', 'Test')
		$global:Configuration.BootstrapConfig = @{
			PersonalSteps = @(
				@{ Function = 'Rename-Machine'; Machine = 'PC/Laptop' },
				@{ Function = 'Start-Win11Debloat'; Machine = 'Work' }
			)
		}

		Invoke-PersonalSteps

		Should -Invoke Rename-Machine -Times 0
		Should -Invoke Start-Win11Debloat -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*No personal steps configured for this ?Test? machine*" }
	}

	It "runs hashtable entries whose Machine scope covers the machine type and skips the rest" {
		$global:Configuration.ValidMachineTypes = @('PC', 'Laptop', 'Work', 'Test')
		$global:Configuration.BootstrapConfig = @{
			PersonalSteps = @(
				@{ Function = 'Rename-Machine'; Machine = 'Test' },
				@{ Function = 'Start-Win11Debloat'; Machine = 'PC/Laptop' }
			)
		}

		Invoke-PersonalSteps

		Should -Invoke Rename-Machine -Times 1 -Exactly
		Should -Invoke Start-Win11Debloat -Times 0
		Should -Invoke Write-LogWarning -Times 0
	}

	It "reports invalid machine tokens in an entry scope and does not run the step" {
		$global:Configuration.ValidMachineTypes = @('PC', 'Laptop', 'Work', 'Test')
		$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Function = 'Rename-Machine'; Machine = 'Tset' }) }

		Invoke-PersonalSteps

		Should -Invoke Rename-Machine -Times 0
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Tset*" }
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*No personal steps configured*" }
	}

	It "skips an entry with neither a Function nor a Command" {
		$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Machine = 'All' }) }

		$failed = @(Invoke-PersonalSteps)

		$failed.Count | Should -Be 0
		Should -Invoke Invoke-PersonalStepCommand -Times 0
		Should -Invoke Write-LogError -Times 0
	}

	Context "Command entries" {
		BeforeEach {
			$script:RepoFolder = Join-Path $TestDrive 'Dev\MyRepo'
			New-Item -ItemType Directory -Path $script:RepoFolder -Force | Out-Null
			$script:Installer = Join-Path $script:RepoFolder 'install.ps1'
			Set-Content -LiteralPath $script:Installer -Value 'exit 0'
			$global:Configuration.ValidMachineTypes = @('PC', 'Laptop', 'Work', 'Test')
			$global:Configuration.BasePaths = @{ Test = @{ Dev = (Join-Path $TestDrive 'Dev'); User = $TestDrive } }
		}

		It "runs the command with its arguments in the script's own folder, placeholders expanded" {
			$global:Configuration.BootstrapConfig = @{
				PersonalSteps = @(@{ Command = '{Dev}\MyRepo\install.ps1'; Arguments = @('deploy', '{Dev}\MyRepo\out'); Machine = 'Test' })
			}

			$failed = @(Invoke-PersonalSteps)

			$failed.Count | Should -Be 0
			$expectedOut = Join-Path $script:RepoFolder 'out'
			Should -Invoke Invoke-PersonalStepCommand -Times 1 -Exactly -ParameterFilter {
				$Path -eq $script:Installer -and $WorkingDirectory -eq $script:RepoFolder -and
				$Arguments.Count -eq 2 -and $Arguments[0] -eq 'deploy' -and $Arguments[1] -eq $expectedOut
			}
		}

		It "turns forward slashes in the command into backslashes before expanding" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = '{Dev}/MyRepo/install.ps1' }) }

			@(Invoke-PersonalSteps).Count | Should -Be 0

			Should -Invoke Invoke-PersonalStepCommand -Times 1 -Exactly -ParameterFilter { $Path -eq $script:Installer }
		}

		It "fails an entry whose command exits non-zero and still runs the next entry" {
			$second = Join-Path $script:RepoFolder 'second.ps1'
			Set-Content -LiteralPath $second -Value 'exit 0'
			Mock Invoke-PersonalStepCommand { 3 } -ParameterFilter { $Path -eq $script:Installer }
			$global:Configuration.BootstrapConfig = @{
				PersonalSteps = @(@{ Command = $script:Installer }, @{ Command = $second })
			}

			$failed = @(Invoke-PersonalSteps)

			$failed | Should -Be @($script:Installer)
			Should -Invoke Invoke-PersonalStepCommand -Times 2 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
		}

		It "fails an entry whose path does not exist, without running it" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = '{Dev}\MyRepo\missing.ps1' }) }

			$failed = @(Invoke-PersonalSteps)

			$failed | Should -Be @('{Dev}\MyRepo\missing.ps1')
			Should -Invoke Invoke-PersonalStepCommand -Times 0
		}

		It "fails an entry whose path is relative after expansion, even when the file is there" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = 'MyRepo\install.ps1' }) }
			Push-Location (Join-Path $TestDrive 'Dev')
			try {
				$failed = @(Invoke-PersonalSteps)
			}
			finally {
				Pop-Location
			}

			$failed.Count | Should -Be 1
			Should -Invoke Invoke-PersonalStepCommand -Times 0
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*must be absolute*' }
		}

		It "fails an entry whose file type cannot report an exit code, before announcing it" {
			$notes = Join-Path $script:RepoFolder 'notes.txt'
			Set-Content -LiteralPath $notes -Value 'x'
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = $notes }) }

			$failed = @(Invoke-PersonalSteps)

			$failed.Count | Should -Be 1
			Should -Invoke Invoke-PersonalStepCommand -Times 0
			Should -Invoke Write-LogStep -Times 0
		}

		It "skips a bare program name that is not on PATH with a warning" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = 'my-missing-tool-4711' }) }

			$failed = @(Invoke-PersonalSteps)

			$failed.Count | Should -Be 0
			Should -Invoke Invoke-PersonalStepCommand -Times 0
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*my-missing-tool-4711*" }
		}

		It "runs a bare program name found on PATH in the current folder" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = 'cmd'; Arguments = '/c' }) }

			@(Invoke-PersonalSteps).Count | Should -Be 0

			Should -Invoke Invoke-PersonalStepCommand -Times 1 -Exactly -ParameterFilter {
				$Path -like '*\cmd.exe' -and -not $WorkingDirectory -and $Arguments[0] -eq '/c'
			}
		}

		# Each entry would run if its one fault were not caught: the Command points at the real
		# installer and the Function at a command that exists.
		It "rejects invalid entries without running them: <Case>" -ForEach @(
			@{ Case = 'unknown key'; Entry = @{ Command = '{Dev}\MyRepo\install.ps1'; Argument = 'deploy' }; Expected = '*unknown key ?Argument?*' }
			@{ Case = 'Function and Command'; Entry = @{ Function = 'Rename-Machine'; Command = '{Dev}\MyRepo\install.ps1' }; Expected = '*not both*' }
			@{ Case = 'Elevation on a Function'; Entry = @{ Function = 'Rename-Machine'; Elevation = 'Administrator' }; Expected = '*Elevation is only allowed*' }
			@{ Case = 'Arguments on a Function'; Entry = @{ Function = 'Rename-Machine'; Arguments = @('x') }; Expected = '*Arguments is only allowed*' }
			@{ Case = 'Interactive on a Function'; Entry = @{ Function = 'Rename-Machine'; Interactive = $true }; Expected = '*Interactive is only allowed*' }
			@{ Case = 'Interactive that is no boolean'; Entry = @{ Command = '{Dev}\MyRepo\install.ps1'; Interactive = 'false' }; Expected = '*Interactive must be*' }
			@{ Case = 'bad Elevation value'; Entry = @{ Command = '{Dev}\MyRepo\install.ps1'; Elevation = 'Silent' }; Expected = '*Elevation must be Administrator*' }
		) {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @($Entry) }

			$failed = @(Invoke-PersonalSteps)

			$failed.Count | Should -Be 1
			Should -Invoke Invoke-PersonalStepCommand -Times 0
			Should -Invoke Rename-Machine -Times 0
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like $Expected }
		}

		It "logs a command's output unless the entry is Interactive" {
			$global:Configuration.BootstrapConfig = @{
				PersonalSteps = @(@{ Command = $script:Installer }, @{ Command = $script:Installer; Interactive = $false }, @{ Command = $script:Installer; Interactive = $true })
			}

			@(Invoke-PersonalSteps).Count | Should -Be 0

			Should -Invoke Invoke-PersonalStepCommand -Times 2 -Exactly -ParameterFilter { -not $Interactive }
			Should -Invoke Invoke-PersonalStepCommand -Times 1 -Exactly -ParameterFilter { $Interactive }
		}

		It "announces an Administrator entry before it runs" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = $script:Installer; Elevation = 'Administrator' }) }

			@(Invoke-PersonalSteps).Count | Should -Be 0

			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*Administrator*" }
			Should -Invoke Invoke-PersonalStepCommand -Times 1 -Exactly
		}

		It "skips a Command entry gated to another machine type" {
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @(@{ Command = $script:Installer; Machine = 'PC' }) }

			@(Invoke-PersonalSteps).Count | Should -Be 0

			Should -Invoke Invoke-PersonalStepCommand -Times 0
		}
	}

	Context "Step output and failures" {
		It "keeps a step's output off the pipeline, so a step that prints and succeeds is no failure" {
			function global:Invoke-TalkativePersonalStep { 'line one'; 'line two' }
			try {
				$global:Configuration.BootstrapConfig = @{ PersonalSteps = @('Invoke-TalkativePersonalStep') }

				$failed = @(Invoke-PersonalSteps)

				$failed.Count | Should -Be 0
			}
			finally {
				Remove-Item Function:\Invoke-TalkativePersonalStep -ErrorAction SilentlyContinue
			}
		}

		It "fails a function that throws and still runs the next entry" {
			Mock Rename-Machine { throw 'boom' }
			$global:Configuration.BootstrapConfig = @{ PersonalSteps = @('Rename-Machine', 'Start-Win11Debloat') }

			$failed = @(Invoke-PersonalSteps)

			$failed | Should -Be @('Rename-Machine')
			Should -Invoke Start-Win11Debloat -Times 1 -Exactly
		}
	}

	It "passes an answer to the function it is named after and to no other" {
		$global:Configuration.BootstrapConfig = @{ PersonalSteps = @('Rename-Machine', @{ Function = 'Start-Win11Debloat' }) }

		Invoke-PersonalSteps -Answers @{ 'Start-Win11Debloat' = @{ Selection = 'Debloat' } }

		Should -Invoke Start-Win11Debloat -Times 1 -Exactly -ParameterFilter { $Selection -eq 'Debloat' }
		Should -Invoke Rename-Machine -Times 1 -Exactly
	}
}
