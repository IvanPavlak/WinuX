#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Git\Functions"
	$HelperFunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$HelperFunctionsPath\Initialize-Directory.ps1"
	. "$HelperFunctionsPath\Get-RepositoryName.ps1"
	. "$HelperFunctionsPath\Resolve-ProjectPath.ps1"
	. "$FunctionsPath\Initialize-Repository.ps1"
	. "$FunctionsPath\Update-Repository.ps1"
	. "$FunctionsPath\Get-RepositoryHooksState.ps1"
	. "$FunctionsPath\Sync-RepositoryHooks.ps1"
}

Describe "Initialize-Repository" {
	BeforeAll {
		$TestRepoPath = Join-Path $TestDrive "repos\TestRepo"
	}

	BeforeEach {
		Mock git { }
		Mock Write-Host { }
		Mock takeown { } -ErrorAction SilentlyContinue
		# Never the real one: it reads the machine's own hooks record.
		Mock Sync-RepositoryHooks { }
		$global:Configuration = @{ RepositoryGroups = @() }
	}

	Context "When repository doesn't exist yet" {
		It "Should clone the repository to the specified path" {
			Initialize-Repository -RepositoryUrl "https://github.com/user/TestRepo.git" -LocalPath $TestRepoPath

			Should -Invoke git -ParameterFilter { $args[0] -eq "clone" -and $args[1] -eq "https://github.com/user/TestRepo.git" -and $args[2] -eq $TestRepoPath }
		}

		It "Should create the parent directory if needed" {
			$parentPath = Split-Path -Path $TestRepoPath -Parent

			Initialize-Repository -RepositoryUrl "https://github.com/user/TestRepo.git" -LocalPath $TestRepoPath

			Test-Path $parentPath | Should -BeTrue
		}

		It "Should use authenticated URL when token is provided" {
			Initialize-Repository -RepositoryUrl "https://github.com/user/TestRepo.git" -LocalPath $TestRepoPath -Token "ghp_abc123"

			Should -Invoke git -ParameterFilter { $args[0] -eq "clone" -and $args[1] -eq "https://ghp_abc123@github.com/user/TestRepo.git" }
		}

		It "Should sanitize existing credentials from URL before inserting token" {
			Initialize-Repository -RepositoryUrl "https://oldtoken@github.com/user/TestRepo.git" -LocalPath $TestRepoPath -Token "newtoken"

			Should -Invoke git -ParameterFilter { $args[0] -eq "clone" -and $args[1] -eq "https://newtoken@github.com/user/TestRepo.git" }
		}

		It "Should reset the origin remote to the credential-free URL after an authenticated clone" {
			# The scrub only runs when the clone actually produced a repository, so this mock
			# materializes the .git folder the way a real clone would.
			Mock git { if ($args[0] -eq "clone") { New-Item -ItemType Directory -Path (Join-Path "$($args[-1])" ".git") -Force | Out-Null } }
			$scrubPath = Join-Path $TestDrive "repos\ScrubRepo"

			Initialize-Repository -RepositoryUrl "https://github.com/user/ScrubRepo.git" -LocalPath $scrubPath -Token "ghp_abc123"

			Should -Invoke git -Times 1 -Exactly -ParameterFilter { $args[0] -eq "-C" -and $args[2] -eq "remote" -and $args[3] -eq "set-url" -and $args[4] -eq "origin" -and $args[5] -eq "https://github.com/user/ScrubRepo.git" }
		}

		It "Should report what became of the token when git <Outcome> the remote" -ForEach @(
			@{ Outcome = "cannot reset"; ExitCode = 1; Errors = 1; Removed = 0 }
			@{ Outcome = "resets"; ExitCode = 0; Errors = 0; Removed = 1 }
		) {
			Mock Write-LogStep { }
			Mock Write-LogError { }
			$script:SetUrlExitCode = $ExitCode
			Mock git {
				$global:LASTEXITCODE = 0
				if ($args[0] -eq "clone") { New-Item -ItemType Directory -Path (Join-Path "$($args[-1])" ".git") -Force | Out-Null }
				if ($args -contains "set-url") { $global:LASTEXITCODE = $script:SetUrlExitCode }
			}

			Initialize-Repository -RepositoryUrl "https://github.com/user/ScrubRepo.git" -LocalPath (Join-Path $TestDrive "repos\Scrub$ExitCode") -Token "ghp_abc123"

			Should -Invoke Write-LogError -Times $Errors -Exactly -ParameterFilter { $Message -like "*token is still in the saved remote*set-url origin https://github.com/user/ScrubRepo.git" }
			Should -Invoke Write-LogStep -Times $Removed -Exactly -ParameterFilter { $Message -like "*Token removed*" }
		}

		It "Should not show the token when git names the URL in an error" {
			Import-Module (Join-Path (Get-RepositoryPath).Modules "Logging\Logging.psd1")
			$script:Shown = [System.Collections.Generic.List[string]]::new()
			Mock -ModuleName Logging Out-Host { $script:Shown.Add("$InputObject") }
			Mock git { "fatal: could not read Password for 'https://ghp_abc123@github.com'" }

			Initialize-Repository -RepositoryUrl "https://github.com/user/TestRepo.git" -LocalPath (Join-Path $TestDrive "repos\Refused") -Token " ghp_abc123 "

			$script:Shown | Should -Be @("fatal: could not read Password for 'https://***@github.com'")
		}

		It "Should not touch the remote when no token was used" {
			Mock git { if ($args[0] -eq "clone") { New-Item -ItemType Directory -Path (Join-Path "$($args[-1])" ".git") -Force | Out-Null } }
			$plainPath = Join-Path $TestDrive "repos\PlainRepo"

			Initialize-Repository -RepositoryUrl "https://github.com/user/PlainRepo.git" -LocalPath $plainPath

			Should -Invoke git -Times 0 -ParameterFilter { $args -contains "set-url" }
		}

		It "Should clone shallow a URL an entry marks Shallow, however the URL is spelled" {
			$global:Configuration = @{ RepositoryGroups = @(@{ Notes = @(@{ Name = "Vault"; UrlPath = "u"; LocalPath = "l"; Shallow = $true }) }) }
			Mock Resolve-ProjectPath { [PSCustomObject]@{ RepositoryUrl = "https://MyUser@github.com/user/Vault.git"; LocalPath = "l" } }

			Initialize-Repository -RepositoryUrl "https://github.com/USER/vault/" -LocalPath (Join-Path $TestDrive "repos\MarkedRepo")

			Should -Invoke git -ParameterFilter { $args[0] -eq "clone" -and $args[1] -eq "--depth" -and $args[2] -eq "1" }
		}

		It "Should clone in full a repository named Obsidian that no entry marks, and an unmarked entry's URL" {
			$global:Configuration = @{ RepositoryGroups = @(@{ Notes = @(
						@{ Name = "Obsidian"; UrlPath = "u"; LocalPath = "l" }
						@{ Name = "Vault"; UrlPath = "v"; LocalPath = "m"; Shallow = $true }
					)
				}) }
			Mock Resolve-ProjectPath { [PSCustomObject]@{ RepositoryUrl = "https://github.com/user/Vault.git"; LocalPath = "m" } }

			Initialize-Repository -RepositoryUrl "https://github.com/user/Obsidian.git" -LocalPath (Join-Path $TestDrive "repos\Obsidian")

			Should -Invoke git -ParameterFilter { $args[0] -eq "clone" -and $args[1] -eq "https://github.com/user/Obsidian.git" }
			Should -Invoke git -Times 0 -ParameterFilter { $args -contains "--depth" }
			Should -Invoke Resolve-ProjectPath -Times 1 -Exactly
		}
	}

	Context "When repository already exists" {
		It "Should update through Update-Repository instead of cloning or pulling" {
			New-Item -ItemType Directory -Path $TestRepoPath -Force | Out-Null
			Mock Update-Repository { }

			Initialize-Repository -RepositoryUrl "https://github.com/user/TestRepo.git" -LocalPath $TestRepoPath

			Should -Invoke Update-Repository -Times 1 -Exactly -ParameterFilter { $Name -eq "TestRepo" -and $LocalPath -eq $TestRepoPath }
			Should -Invoke git -Times 0 -ParameterFilter { $args[0] -in @("clone", "pull") }
		}
	}

	Context "Tracked hooks" {
		BeforeEach {
			$global:Configuration = @{ RepositoryGroups = @(@{ Tools = @(
						@{ Name = "Hooked"; UrlPath = "u"; LocalPath = "l"; Hooks = ".githooks" }
						@{ Name = "Plain"; UrlPath = "v"; LocalPath = "m" }
					)
				}) }
			Mock Resolve-ProjectPath { [PSCustomObject]@{ RepositoryUrl = "https://MyUser@github.com/user/Hooked.git"; LocalPath = "l" } }
			Mock Update-Repository { }
		}

		It "turns the hooks on after cloning a URL an entry marks with Hooks, however the URL is spelled" {
			Mock git { if ($args[0] -eq "clone") { New-Item -ItemType Directory -Path (Join-Path "$($args[-1])" ".git") -Force | Out-Null } }
			$hookedPath = Join-Path $TestDrive "repos\HookedClone"

			Initialize-Repository -RepositoryUrl "https://github.com/USER/hooked/" -LocalPath $hookedPath

			Should -Invoke Sync-RepositoryHooks -Times 1 -Exactly -ParameterFilter { $LocalPath -eq $hookedPath -and $HooksPath -eq ".githooks" }
			Should -Invoke git -Times 0 -ParameterFilter { $args -contains "--depth" }
		}

		It "does not turn them on when the clone left no repository behind" {
			Initialize-Repository -RepositoryUrl "https://github.com/user/Hooked.git" -LocalPath (Join-Path $TestDrive "repos\FailedClone")

			Should -Invoke Sync-RepositoryHooks -Times 0 -Exactly
		}

		It "turns them on after updating an existing clone of a marked URL" {
			$existingPath = Join-Path $TestDrive "repos\HookedExisting"
			New-Item -ItemType Directory -Path $existingPath -Force | Out-Null

			Initialize-Repository -RepositoryUrl "https://github.com/user/Hooked.git" -LocalPath $existingPath

			Should -Invoke Update-Repository -Times 1 -Exactly
			Should -Invoke Sync-RepositoryHooks -Times 1 -Exactly -ParameterFilter { $LocalPath -eq $existingPath -and $HooksPath -eq ".githooks" }
		}

		It "never touches the hooks of a URL no entry marks, cloned or existing" {
			Mock git { if ($args[0] -eq "clone") { New-Item -ItemType Directory -Path (Join-Path "$($args[-1])" ".git") -Force | Out-Null } }
			$existingPath = Join-Path $TestDrive "repos\PlainExisting"
			New-Item -ItemType Directory -Path $existingPath -Force | Out-Null

			Initialize-Repository -RepositoryUrl "https://github.com/user/Plain.git" -LocalPath (Join-Path $TestDrive "repos\PlainClone")
			Initialize-Repository -RepositoryUrl "https://github.com/user/Plain.git" -LocalPath $existingPath

			Should -Invoke Sync-RepositoryHooks -Times 0 -Exactly
		}
	}
}
