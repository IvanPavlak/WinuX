#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. "$ModuleRoot\Application\Functions\Update-CondaBase.ps1"

	# The stand-in for conda: a function named after the full conda.exe path. It answers
	# `--version` and `search` from $global:CondaStub, records every other command, and moves the
	# version to what the state says an install or an update leads to.
	$script:CondaExe = Join-Path $TestDrive "miniconda3\Scripts\conda.exe"
	Set-Item -Path "Function:global:$script:CondaExe" -Value {
		$line = "conda $($args -join ' ')"
		$stub = $global:CondaStub
		switch -Wildcard ($line) {
			"conda --version" { $global:LASTEXITCODE = 0; return $stub.VersionOutput }
			"conda search *" {
				$stub.Searches.Add($line)
				$global:LASTEXITCODE = $stub.SearchExitCode
				return $stub.SearchOutput
			}
			"conda install *" {
				$stub.Changes.Add($line)
				if ($stub.AfterInstall) { $stub.VersionOutput = "conda $($stub.AfterInstall)" }
				$global:LASTEXITCODE = $stub.InstallExitCode
				return "install output"
			}
			"conda update *" {
				$stub.Changes.Add($line)
				if ($stub.AfterUpdate) { $stub.VersionOutput = "conda $($stub.AfterUpdate)" }
				$global:LASTEXITCODE = 0
				return "update output"
			}
			default { throw "Unexpected conda call: $line" }
		}
	}

	$script:UpdateCommand = "conda update -n base -c defaults conda -y"
}

AfterAll {
	Remove-Item -Path "Function:global:$script:CondaExe" -ErrorAction SilentlyContinue
	Remove-Variable -Name CondaStub -Scope Global -ErrorAction SilentlyContinue
}

Describe "Update-CondaBase" {
	BeforeEach {
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogDebug { }

		$global:CondaStub = @{
			VersionOutput   = "conda 25.1.1"
			SearchOutput    = '{"conda": [{"version": "25.1.1"}, {"version": "26.11.0"}, {"version": "26.9.4"}]}'
			SearchExitCode  = 0
			InstallExitCode = 0
			AfterInstall    = $null
			AfterUpdate     = $null
			Searches        = [System.Collections.Generic.List[string]]::new()
			Changes         = [System.Collections.Generic.List[string]]::new()
		}
	}

	It "installs the newest version by number and returns only true" {
		$global:CondaStub.AfterInstall = "26.11.0"

		$result = Update-CondaBase -CondaExe $script:CondaExe

		$result | Should -BeExactly $true
		$global:CondaStub.Searches | Should -Be @("conda search -c defaults conda --json")
		$global:CondaStub.Changes | Should -Be @("conda install -n base -c defaults conda=26.11.0 -y")
		Should -Invoke Write-LogWarning -Times 0 -Exactly
	}

	It "compares versions as numbers, so 26.11 is newer than an installed 26.9" {
		$global:CondaStub.VersionOutput = "conda 26.9.4"
		$global:CondaStub.AfterInstall = "26.11.0"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeTrue

		$global:CondaStub.Changes | Should -Be @("conda install -n base -c defaults conda=26.11.0 -y")
	}

	It "changes nothing when [<Installed>] is the newest or newer" -ForEach @(
		@{ Installed = "26.11.0" }
		@{ Installed = "27.1.0" }
	) {
		$global:CondaStub.VersionOutput = "conda $Installed"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeTrue

		$global:CondaStub.Changes.Count | Should -Be 0
	}

	It "leaves out a version that is not plain numbers" {
		$global:CondaStub.SearchOutput = '{"conda": [{"version": "27.1.0rc1"}, {"version": "26.11.0"}]}'
		$global:CondaStub.AfterInstall = "26.11.0"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeTrue

		$global:CondaStub.Changes | Should -Be @("conda install -n base -c defaults conda=26.11.0 -y")
	}

	It "installs nothing and returns false when the search gives <Case>" -ForEach @(
		@{ Case = "an error"; ExitCode = 1; Output = '{"error": "CondaError", "message": "the channel refused"}' }
		@{ Case = "text"; ExitCode = 1; Output = "not json" }
		@{ Case = "nothing"; ExitCode = 1; Output = $null }
		@{ Case = "no records"; ExitCode = 0; Output = '{"conda": []}' }
		@{ Case = "no plain version"; ExitCode = 0; Output = '{"conda": [{"version": "27.1.0rc1"}]}' }
	) {
		$global:CondaStub.SearchOutput = $Output
		$global:CondaStub.SearchExitCode = $ExitCode

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeExactly $false

		$global:CondaStub.Changes.Count | Should -Be 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "passes on the reason conda gives for a failed search" {
		$global:CondaStub.SearchOutput = '{"error": "CondaError", "message": "the channel refused"}'

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeFalse

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "the channel refused" }
	}

	It "installs nothing and returns false when the installed version is unreadable" {
		$global:CondaStub.VersionOutput = "something else"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeExactly $false

		$global:CondaStub.Searches.Count | Should -Be 0
		$global:CondaStub.Changes.Count | Should -Be 0
	}

	It "falls back to conda update when the install fails, and returns false when the newest is not reached" {
		$global:CondaStub.InstallExitCode = 1
		$global:CondaStub.AfterUpdate = "26.9.4"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeExactly $false

		$global:CondaStub.Changes | Should -Be @("conda install -n base -c defaults conda=26.11.0 -y", $script:UpdateCommand)
	}

	It "returns true when the fallback reaches the newest version" {
		$global:CondaStub.InstallExitCode = 1
		$global:CondaStub.AfterUpdate = "26.11.0"

		Update-CondaBase -CondaExe $script:CondaExe | Should -BeExactly $true
	}

	It "returns false when the install succeeds but the version stays" {
		Update-CondaBase -CondaExe $script:CondaExe | Should -BeExactly $false

		$global:CondaStub.Changes | Should -Be @("conda install -n base -c defaults conda=26.11.0 -y")
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match "25\.1\.1" -and $Message -match "26\.11\.0" }
	}

	It "prints the install with -DryRun, changes nothing and returns true" {
		Update-CondaBase -CondaExe $script:CondaExe -DryRun | Should -BeExactly $true

		$global:CondaStub.Changes.Count | Should -Be 0
		Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -match "conda install -n base -c defaults conda=26\.11\.0 -y" }
	}
}
