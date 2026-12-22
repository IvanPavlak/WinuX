#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\New-WSLSymbolicLink.ps1"
}

Describe "New-WSLSymbolicLink" {
	BeforeEach {
		# Control flow is driven by $LASTEXITCODE after every wsl call; pin it to
		# success so the mock is deterministic regardless of prior commands.
		Mock wsl { $global:LASTEXITCODE = 0 }
		Mock Write-Host { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }

		$script:BackupRoot = Join-Path $TestDrive "Backups"
	}

	It "targets the given distribution on every wsl call" {
		{ New-WSLSymbolicLink -Path "/home/test/.ssh/config" -Target "/mnt/c/ssh/config" -Distribution "Ubuntu" } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { ($args -join ' ') -notmatch '-d Ubuntu' } -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 1 -Exactly
	}

	It "removes a pre-existing symlink before linking, without backing it up" {
		# The all-success mock reports the existing item as a symlink (`test -L` succeeds), which
		# carries no content of its own - archiving it would pile up copies of WinuX's own link.
		{ New-WSLSymbolicLink -Path "/home/test/link" -Target "/mnt/c/target" -Distribution "Ubuntu" `
				-BackupRoot $script:BackupRoot } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'rm' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'cp' } -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 1 -Exactly
		Test-Path -LiteralPath $script:BackupRoot | Should -BeFalse
	}

	It "copies a real file out to the backup root before removing it" {
		Mock wsl {
			$global:LASTEXITCODE = 0
			# `test -L <path>` on its own (no -o) is the is-this-a-symlink probe: fail it so the
			# existing item counts as a REAL file. The combined `test -L ... -o -f ...` existence
			# probe still succeeds, so the item is found.
			if (($args -contains 'test') -and ($args -contains '-L') -and ($args -notcontains '-o')) {
				$global:LASTEXITCODE = 1
			}
			# Like a real program: the exit code arrives after the output.
			if ($args -contains 'wslpath') { $global:LASTEXITCODE = 1; "/mnt/c/backup"; $global:LASTEXITCODE = 0 }
		}

		{ New-WSLSymbolicLink -Path "/home/test/.bashrc" -Target "/mnt/c/bashrc" -Distribution "Ubuntu" `
				-DisplayName "WSLShell.Bashrc" -BackupRoot $script:BackupRoot } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'cp' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'rm' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 1 -Exactly
		Should -Invoke wsl -ParameterFilter { ($args -join ' ') -like '-d Ubuntu -e wslpath -a *\SymbolicLinks\*' } -Times 1 -Exactly

		# The Windows-side destination folder is created (in the sink's SymbolicLinks category)
		# before the in-distro copy runs: one timestamped folder under the entry's key.
		$keyDir = Join-Path $script:BackupRoot "SymbolicLinks\WSLShell.Bashrc"
		@(Get-ChildItem -Path $keyDir -Directory).Count | Should -Be 1
	}

	It "keeps the original and skips the link when the backup copy fails" {
		Mock wsl {
			$global:LASTEXITCODE = 0
			if (($args -contains 'test') -and ($args -contains '-L') -and ($args -notcontains '-o')) {
				$global:LASTEXITCODE = 1
			}
			if ($args -contains 'wslpath') { return "/mnt/c/backup" }
			if ($args -contains 'cp') { $global:LASTEXITCODE = 1 }
		}

		{ New-WSLSymbolicLink -Path "/home/test/.bashrc" -Target "/mnt/c/bashrc" -Distribution "Ubuntu" `
				-BackupRoot $script:BackupRoot } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'rm' } -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 0
		Should -Invoke Write-LogError -Times 1 -ParameterFilter { $Message -match "could not back up" }
	}

	It "skips the link when the backup folder cannot be translated for the distribution" {
		Mock wsl {
			$global:LASTEXITCODE = 0
			if (($args -contains 'test') -and ($args -contains '-L') -and ($args -notcontains '-o')) {
				$global:LASTEXITCODE = 1
			}
			if ($args -contains 'wslpath') { $global:LASTEXITCODE = 1; return "" }
		}

		{ New-WSLSymbolicLink -Path "/home/test/.bashrc" -Target "/mnt/c/bashrc" -Distribution "Ubuntu" `
				-BackupRoot $script:BackupRoot } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'rm' } -Times 0
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 0
		Should -Invoke Write-LogError -Times 1 -ParameterFilter { $Message -match "could not translate" }
	}

	It "skips with a warning when the target does not exist" {
		Mock wsl { $global:LASTEXITCODE = if ($args -contains 'test') { 1 } else { 0 } }

		{ New-WSLSymbolicLink -Path "/home/test/link" -Target "/mnt/c/missing" -Distribution "Ubuntu" } | Should -Not -Throw

		Should -Invoke Write-LogWarning -Times 1 -ParameterFilter { $Message -match "target does not exist" }
		Should -Invoke wsl -ParameterFilter { $args -contains 'ln' } -Times 0
	}

	It "creates the parent directory when missing" {
		Mock wsl {
			# `test -d <parent>` fails => parent missing. Matched with its program: wsl takes a -d too.
			$global:LASTEXITCODE = if (($args -join ' ') -like '* test -d *') { 1 } else { 0 }
		}

		{ New-WSLSymbolicLink -Path "/home/test/dir/link" -Target "/mnt/c/target" -Distribution "Ubuntu" } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { $args -contains 'mkdir' } -Times 1 -Exactly
	}

	It "runs every program without a shell, with the paths as they are" {
		# A shell in the distribution would drop backslashes, expand $ and run what follows & or ;.
		$path = '/home/test/a;b/$x'
		$target = "/mnt/c/Users/O'Brien/R&D/file"
		$script:WslCalls = [System.Collections.Generic.List[object[]]]::new()
		Mock wsl {
			$script:WslCalls.Add([object[]]$args)
			$call = $args -join ' '
			# A missing parent and a real file at the path: the run that makes every kind of call.
			$global:LASTEXITCODE = if (($call -like '* test -d *') -or ($call -like '* test -L *' -and $call -notlike '* -o *')) { 1 } else { 0 }
			if ($args -contains 'wslpath') { "/mnt/c/R&D/backup" }
		}

		New-WSLSymbolicLink -Path $path -Target $target -Distribution "Ubuntu" -DisplayName "Entry" -BackupRoot $script:BackupRoot

		foreach ($call in $script:WslCalls) {
			$call[0..2] -join ' ' | Should -BeExactly '-d Ubuntu -e' -Because "[$($call -join ' ')] must not go through a shell"
		}
		$programs = @($script:WslCalls | ForEach-Object { $_[3..($_.Count - 1)] -join '|' })
		$programs | Should -HaveCount 9
		$programs | Should -Contain "test|-e|$target"
		$programs | Should -Contain 'mkdir|-p|/home/test/a;b'
		$programs | Should -Contain "cp|-a|$path|/mnt/c/R&D/backup/"
		$programs | Should -Contain "rm|-f|$path"
		$programs | Should -Contain "ln|-s|$target|$path"
	}
}
