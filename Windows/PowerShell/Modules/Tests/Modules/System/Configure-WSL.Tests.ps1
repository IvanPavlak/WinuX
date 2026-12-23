#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Configure-WSL.ps1"
}

Describe "Configure-WSL" {
	BeforeEach {
		$global:Configuration = [PSCustomObject]@{
			DefaultWSLDistribution = "Ubuntu"
			DefaultWSLUsername     = ""
		}
		$script:installed = $true

		Mock Test-AdminPrivileges { }
		Mock Test-WSLEnabled { $true }
		Mock Test-WSLDistributionInstalled { $script:installed }
		Mock Enable-WindowsOptionalFeature { }
		Mock Initialize-WSLEnvironment { }
		Mock SymbolicLinkMaker { }
		Mock Configure-WSLSSH { }
		# Track (un)install state so the installed-check reflects what the function did.
		Mock wsl {
			if ($args -contains '--unregister') { $script:installed = $false }
			if ($args -contains '--install') { $script:installed = $true }
		}
		Mock Write-Host { }
	}

	It "skips install actions when WSL and distro are already present" {
		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke Enable-WindowsOptionalFeature -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains '--install' } -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains '--unregister' } -Times 0
	}

	It "pins the configured distro as the WSL default" {
		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains '--set-default' -and $args -contains 'Ubuntu' } -Times 1 -Exactly
	}

	It "runs the interactive first-launch setup when no username is configured" {
		$script:installed = $false

		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains '--install' } -Times 1 -Exactly
		# Bare `wsl` launch for the interactive account wizard
		Should -Invoke wsl -ParameterFilter { $args.Count -eq 0 } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'useradd' } -Times 0
	}

	It "creates the configured user non-interactively and sets it as default" {
		$script:installed = $false
		$global:Configuration.DefaultWSLUsername = "alice"

		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'useradd' -and $args -contains 'alice' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'passwd' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains '--terminate' } -Times 1 -Exactly
		# No interactive first-launch wizard
		Should -Invoke wsl -ParameterFilter { $args.Count -eq 0 } -Times 0
	}

	It "lowercases a mixed-case configured username" {
		$script:installed = $false
		$global:Configuration.DefaultWSLUsername = "Alice"

		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'useradd' -and $args -ccontains 'alice' } -Times 1 -Exactly
	}

	It "-Force unregisters the installed distro and redoes the whole setup" {
		$global:Configuration.DefaultWSLUsername = "alice"

		{ Configure-WSL -Force } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains '--unregister' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains '--install' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'useradd' } -Times 1 -Exactly
		Should -Invoke Initialize-WSLEnvironment -Times 1 -Exactly
		Should -Invoke SymbolicLinkMaker -Times 1 -Exactly -ParameterFilter { $Scope -eq 'WSL' }
		Should -Invoke Configure-WSLSSH -Times 1 -Exactly
	}

	It "does not chain the environment, symlink, and SSH steps without -Force" {
		$script:installed = $false

		{ Configure-WSL } | Should -Not -Throw

		Should -Invoke Initialize-WSLEnvironment -Times 0
		Should -Invoke SymbolicLinkMaker -Times 0
		Should -Invoke Configure-WSLSSH -Times 0
	}

	It "sets the given password without the terminal prompt, and falls back to it when that fails" {
		$global:Configuration.DefaultWSLUsername = "alice"
		$script:setExitCode = 0
		Mock wsl { $global:LASTEXITCODE = $script:setExitCode } -ParameterFilter { "$args" -match 'chpasswd' }
		$password = [System.Net.NetworkCredential]::new('', 'test-password').SecurePassword

		$script:installed = $false
		Configure-WSL -UserPassword $password
		Should -Invoke wsl -ParameterFilter { "$args" -match 'chpasswd' -and "$args" -notmatch 'test-password' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'passwd' } -Times 0

		$script:installed = $false
		$script:setExitCode = 1
		Configure-WSL -UserPassword $password
		Should -Invoke wsl -ParameterFilter { $args -contains 'passwd' } -Times 1 -Exactly
	}

	It "asks for the password with -AskOnly until both entries match, and installs nothing" {
		$script:installed = $false
		$global:Configuration.DefaultWSLUsername = "alice"
		$script:entries = [System.Collections.Generic.Queue[string]]::new([string[]]@("one", "two", "same", "same"))
		Mock Custom-ReadHost { [System.Net.NetworkCredential]::new('', $script:entries.Dequeue()).SecurePassword }

		$answer = Configure-WSL -AskOnly

		[System.Net.NetworkCredential]::new('', $answer.UserPassword).Password | Should -Be "same"
		Should -Invoke wsl -Times 0
	}

	It "asks nothing with -AskOnly when the distribution is installed or no username is set" {
		Mock Custom-ReadHost { throw "asked" }

		$global:Configuration.DefaultWSLUsername = "alice"
		Configure-WSL -AskOnly | Should -BeNullOrEmpty

		$script:installed = $false
		$global:Configuration.DefaultWSLUsername = ""
		Configure-WSL -AskOnly | Should -BeNullOrEmpty
	}
}
