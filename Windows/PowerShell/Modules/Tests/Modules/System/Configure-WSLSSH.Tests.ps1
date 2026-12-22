#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Configure-WSLSSH.ps1"

	$script:OriginalUserProfile = $env:USERPROFILE
	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$env:USERPROFILE = $script:OriginalUserProfile
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Configure-WSLSSH" {
	BeforeEach {
		$global:Configuration = [PSCustomObject]@{
			DefaultWSLDistribution = "Ubuntu"
		}
		# Never the real profile: a folder of our own, with a name a shell would take apart.
		$env:USERPROFILE = Join-Path $TestDrive "O'Brien R&D"
		$script:WindowsSsh = Join-Path $env:USERPROFILE ".ssh"
		New-Item -ItemType Directory -Path $script:WindowsSsh -Force | Out-Null

		$script:CopyExitCode = 0
		Mock wsl {
			$global:LASTEXITCODE = 0
			$call = $args -join ' '
			if ($call -like '*id -un') { "alice" }
			elseif ($call -like '*echo $HOME') { "/home/alice" }
			else { $global:LASTEXITCODE = $script:CopyExitCode }
		}
		Mock Write-Host { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogSuccess { }
	}

	It "hands the paths and the WSL user to the script as arguments, as they are" {
		Configure-WSLSSH

		Should -Invoke wsl -Times 1 -Exactly -ParameterFilter {
			($args[0..6] -join ' ') -eq '-d Ubuntu -u root -e sh -c' -and
			$args[7] -notlike "*O'Brien*" -and $args[7] -notlike "*`r*" -and
			$args[9] -ceq $script:WindowsSsh -and $args[10] -ceq '/home/alice' -and $args[11] -ceq 'alice'
		}
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 0
	}

	It "names the backup when the previous .ssh was kept" {
		$script:CopyExitCode = 10

		Configure-WSLSSH

		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match '\[/home/alice/\.ssh\.backup-\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d\]' }
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
	}

	It "reports a failed copy and claims no success" {
		$script:CopyExitCode = 1

		Configure-WSLSSH

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*left as it was*" }
		Should -Invoke Write-LogSuccess -Times 0
	}

	It "changes nothing when the WSL user cannot be determined" {
		Mock wsl { "" }

		Configure-WSLSSH

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke wsl -Times 0 -ParameterFilter { $args -contains 'root' }
	}

	It "skips without touching WSL when Windows has no .ssh directory" {
		Remove-Item -LiteralPath $script:WindowsSsh -Recurse -Force

		Configure-WSLSSH

		Should -Invoke wsl -Times 0
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "skips when no WSL distribution is configured" {
		$global:Configuration = [PSCustomObject]@{
			DefaultWSLDistribution = ""
		}

		{ Configure-WSLSSH } | Should -Not -Throw

		Should -Invoke wsl -Times 0
	}
}

# The script itself, run by a real shell on folders of the test: what is copied, kept and deleted.
# Permissions are not checked, since a Windows folder does not hold them.
Describe "Configure-WSLSSH, the script" -Tag 'Integration' {
	BeforeAll {
		# The sh.exe of Git for Windows, never the one of WSL. git.exe sits in cmd, bin or
		# <system>\bin of the same folder. Without one these tests fail: a skip would go unnoticed.
		$folder = Split-Path -Parent (Get-Command -Name git -CommandType Application | Select-Object -First 1).Source
		while ($folder -and -not (Test-Path (Join-Path $folder 'bin\sh.exe'))) { $folder = Split-Path -Parent $folder }
		if (-not $folder) { throw "No bin\sh.exe found above git.exe" }
		$script:Shell = Join-Path $folder 'bin\sh.exe'
	}

	BeforeEach {
		$global:Configuration = [PSCustomObject]@{ DefaultWSLDistribution = "Ubuntu" }
		$script:Case = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$env:USERPROFILE = Join-Path $script:Case "O'Brien R&D"
		$script:WindowsSsh = Join-Path $env:USERPROFILE ".ssh"
		$script:WslHome = Join-Path $script:Case "home a;b"
		$script:WslSsh = Join-Path $script:WslHome ".ssh"
		New-Item -ItemType Directory -Path $script:WindowsSsh, $script:WslHome -Force | Out-Null
		Set-Content -Path (Join-Path $script:WindowsSsh "config") -Value "from Windows"
		Set-Content -Path (Join-Path $script:WindowsSsh "id_test.pub") -Value "public"

		# What the script finds in place of WSL's own tools; a test can add to it.
		$script:Prelude = 'wslpath() { cygpath -u "$2"; }'
		Mock wsl {
			$call = $args -join ' '
			if ($call -like '*id -un') { & $script:Shell -c 'id -un' }
			elseif ($call -like '*echo $HOME') { $script:WslHome.Replace('\', '/') }
			else {
				# After "-d <distribution> -u root -e sh": -c, the script and its arguments.
				$shellArguments = @($args | Select-Object -Skip 6)
				$shellArguments[1] = "$($script:Prelude)`n$($shellArguments[1])"
				& $script:Shell @shellArguments
			}
		}
		Mock Write-Host { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogSuccess { }
	}

	It "copies the folder into a home that has none" {
		Configure-WSLSSH

		Get-Content (Join-Path $script:WslSsh "config") | Should -Be "from Windows"
		Should -Invoke Write-LogSuccess -Times 1 -Exactly
		@(Get-ChildItem $script:WslHome -Force).Name | Should -Be @(".ssh")
	}

	It "replaces a folder that holds nothing of its own, without a backup" {
		New-Item -ItemType Directory -Path $script:WslSsh | Out-Null
		Copy-Item (Join-Path $script:WindowsSsh "config") $script:WslSsh

		Configure-WSLSSH

		Join-Path $script:WslSsh "id_test.pub" | Should -Exist
		@(Get-ChildItem $script:WslHome -Force).Name | Should -Be @(".ssh")
	}

	It "keeps the previous folder when it holds <What>" -ForEach @(
		@{ What = "a file Windows lacks"; File = "only here" }
		@{ What = "another version of a file"; File = "config" }
	) {
		New-Item -ItemType Directory -Path $script:WslSsh | Out-Null
		Set-Content -Path (Join-Path $script:WslSsh $File) -Value "from WSL"

		Configure-WSLSSH

		$backup = @(Get-ChildItem $script:WslHome -Force -Filter ".ssh.backup-*")
		$backup.Count | Should -Be 1
		Get-Content (Join-Path $backup[0].FullName $File) | Should -Be "from WSL"
		Get-Content (Join-Path $script:WslSsh "config") | Should -Be "from Windows"
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*$($backup[0].Name)*" }
	}

	It "leaves the existing folder alone when <What>" -ForEach @(
		@{ What = "the Windows path cannot be translated"; Prelude = 'wslpath() { echo /missing; return 1; }' }
		@{ What = "the copy fails"; Prelude = 'wslpath() { echo /missing; }' }
		@{ What = "the copy cannot take its place"; Prelude = 'wslpath() { cygpath -u "$2"; }; mv() { case $1 in */.ssh.new) return 1 ;; esac; command mv "$@"; }' }
	) {
		New-Item -ItemType Directory -Path $script:WslSsh | Out-Null
		Set-Content -Path (Join-Path $script:WslSsh "config") -Value "from WSL"
		$script:Prelude = $Prelude

		Configure-WSLSSH

		Get-Content (Join-Path $script:WslSsh "config") | Should -Be "from WSL"
		@(Get-ChildItem $script:WslHome -Force).Name | Should -Be @(".ssh")
		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogSuccess -Times 0
	}
}
