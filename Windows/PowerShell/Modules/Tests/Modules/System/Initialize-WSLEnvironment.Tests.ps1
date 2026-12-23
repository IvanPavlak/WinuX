#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$FunctionsPath\Initialize-WSLEnvironment.ps1"
}

Describe "Initialize-WSLEnvironment" {
	BeforeEach {
		$global:Configuration = [PSCustomObject]@{
			DefaultWSLDistribution = "Ubuntu"
			Universal              = [PSCustomObject]@{
				OhMyPoshThemeFile = "C:\themes\WinuX.omp.json"
			}
		}

		Mock wsl {
			if ($args -join ' ' -match "command -v fastfetch") {
				"true"
			}
			elseif ($args -join ' ' -match "grep -q 'fastfetch'") {
				"exists"
			}
		}
		Mock Write-Host { }
	}

	It "skips fastfetch install when already installed and still completes setup" {
		{ Initialize-WSLEnvironment } | Should -Not -Throw

		Should -Invoke wsl -Times 6
	}

	It "installs a missing unzip as root, so no sudo password is asked" {
		{ Initialize-WSLEnvironment } | Should -Not -Throw

		Should -Invoke wsl -Times 1 -Exactly -ParameterFilter { ($args -join ' ') -eq '-d Ubuntu -u root apt install unzip -y' }
	}

	It "targets the configured distribution on every wsl call" {
		{ Initialize-WSLEnvironment } | Should -Not -Throw

		Should -Invoke wsl -ParameterFilter { ($args -join ' ') -notmatch '-d Ubuntu' } -Times 0
	}

	It "skips when no WSL distribution is configured" {
		$global:Configuration = [PSCustomObject]@{
			DefaultWSLDistribution = ""
			Universal              = [PSCustomObject]@{ OhMyPoshThemeFile = "" }
		}

		{ Initialize-WSLEnvironment } | Should -Not -Throw

		Should -Invoke wsl -Times 0
	}
}

# The generated setup script, run by a real bash against a home folder of the test. Everything it
# would install or run is a stub function, so no package, download or prompt program is touched.
Describe "Initialize-WSLEnvironment, the .profile line" -Tag 'Integration' {
	BeforeAll {
		# The bash.exe of Git for Windows, never the one of WSL. Without one these tests fail: a skip
		# would go unnoticed.
		$folder = Split-Path -Parent (Get-Command -Name git -CommandType Application | Select-Object -First 1).Source
		while ($folder -and -not (Test-Path (Join-Path $folder 'bin\bash.exe'))) { $folder = Split-Path -Parent $folder }
		if (-not $folder) { throw "No bin\bash.exe found above git.exe" }
		$script:Shell = Join-Path $folder 'bin\bash.exe'

		$script:OriginalConfiguration = $global:Configuration
		$script:OriginalEnvironment = @{ LOCALAPPDATA = $env:LOCALAPPDATA; USERNAME = $env:USERNAME; USERPROFILE = $env:USERPROFILE }

		# With line feeds only, as WSL has it.
		function Set-WslProfile([string[]]$Line) { [System.IO.File]::WriteAllText($script:WslProfile, (($Line -join "`n") + "`n")) }

		function ConvertTo-WslPath([string]$Path) { "/mnt/$($Path.Substring(0, 1).ToLowerInvariant())$($Path.Substring(2).Replace('\', '/'))" }

		# Takes the place of wsl.exe: keeps the script it is handed and runs it when it is told to.
		function wsl {
			$call = $args -join ' '
			if ($call -like '*command -v fastfetch*') { return 'true' }
			if ($call -like "*grep -q 'fastfetch'*") { return 'exists' }
			if ($call -like '*tee /tmp/*') { $script:SetupScript = @($input) -join "`n"; return }
			if ($call -notlike '*bash /tmp/*') { return }

			$prelude = @(
				"export HOME='$($script:WslHome.Replace('\', '/').Replace("'", "'\''"))'"
				'sudo() { echo "sudo ran"; exit 9; }; curl() { echo "curl ran"; exit 9; }'
				'dpkg() { echo "ii  unzip"; }; oh-my-posh() { printf "%s" "$4" > "$HOME/config.txt"; }'
				# Git's bash mounts C: at /c, not at /mnt/c.
				'test() { [ "$1" "${2#/mnt}" ]; }'
			) -join "`n"
			$file = Join-Path $script:Case "setup.sh"
			[System.IO.File]::WriteAllText($file, ("$prelude`n$($script:SetupScript)").Replace("`r", ""))
			$script:SetupOutput = & $script:Shell --noprofile --norc $file 2>&1
			$script:SetupExitCode = $LASTEXITCODE
		}
	}

	AfterAll {
		$global:Configuration = $script:OriginalConfiguration
		foreach ($name in $script:OriginalEnvironment.Keys) { Set-Item -Path "env:$name" -Value $script:OriginalEnvironment[$name] }
	}

	BeforeEach {
		Mock Write-Host { }
		$script:SetupExitCode = $script:SetupOutput = $null
		$script:Case = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:WslHome = Join-Path $script:Case "home"
		$script:WslProfile = Join-Path $script:WslHome ".profile"
		$env:USERNAME = "alice"
		$env:USERPROFILE = Join-Path $script:Case "O'Brien `$x"
		$env:LOCALAPPDATA = Join-Path $env:USERPROFILE "AppData\Local"
		$script:NewTheme = Join-Path $env:USERPROFILE ".config\oh-my-posh\My.omp.json"
		$script:OldTheme = Join-Path $env:LOCALAPPDATA "Programs\oh-my-posh\themes\My.omp.json"
		New-Item -ItemType Directory -Path $script:WslHome, (Split-Path $script:NewTheme), (Split-Path $script:OldTheme) -Force | Out-Null
		$global:Configuration = @{ DefaultWSLDistribution = "Ubuntu"; Universal = @{ OhMyPoshThemeFile = $script:NewTheme } }

		$line = 'eval "$(oh-my-posh init bash --config ''{0}'')"'
		$script:NewLine = $line -f (ConvertTo-WslPath $script:NewTheme).Replace("'", "'\''")
		$script:OldQuotedLine = $line -f (ConvertTo-WslPath $script:OldTheme).Replace("'", "'\''")
		$script:OldLine = 'eval "$(oh-my-posh init bash --config /mnt/c/Users/alice/AppData/Local/Programs/oh-my-posh/themes/My.omp.json)"'
	}

	AfterEach {
		$script:SetupExitCode | Should -Be 0
		"$($script:SetupOutput)" | Should -Not -Match 'sudo ran|curl ran'
	}

	It "adds a line for the theme, once" {
		Set-Content -LiteralPath $script:NewTheme -Value "{}"
		Set-WslProfile "umask 022"

		Initialize-WSLEnvironment
		Initialize-WSLEnvironment

		@(Get-Content -LiteralPath $script:WslProfile | Where-Object { $_ }) | Should -Be @("umask 022", $script:NewLine)
		# The script loads .profile at its end: this is the path bash made of the line.
		Get-Content -LiteralPath (Join-Path $script:WslHome "config.txt") | Should -BeExactly (ConvertTo-WslPath $script:NewTheme)
	}

	It "adds a line for the old copy while the theme is only there" {
		Set-Content -LiteralPath $script:OldTheme -Value "{}"

		Initialize-WSLEnvironment

		@(Get-Content -LiteralPath $script:WslProfile | Where-Object { $_ }) | Should -Be @($script:OldQuotedLine)
	}

	It "replaces its own <Form> line for the old folder once the theme has moved" -ForEach @(
		@{ Form = "unquoted" }
		@{ Form = "quoted" }
	) {
		Set-Content -LiteralPath $script:NewTheme -Value "{}"
		$old = if ($Form -eq "quoted") { $script:OldQuotedLine } else { $script:OldLine }
		Set-WslProfile "before", $old, "after=1"

		Initialize-WSLEnvironment

		Get-Content -LiteralPath $script:WslProfile | Should -Be @("before", $script:NewLine, "after=1")
	}

	It "keeps its old line while the new theme is not there" {
		Set-WslProfile $script:OldLine

		Initialize-WSLEnvironment

		Get-Content -LiteralPath $script:WslProfile | Should -Be $script:OldLine
	}

	It "keeps a line the user wrote" {
		Set-Content -LiteralPath $script:NewTheme -Value "{}"
		$own = 'eval "$(oh-my-posh init bash --config ~/mine.omp.json)"'
		Set-WslProfile $own

		Initialize-WSLEnvironment

		Get-Content -LiteralPath $script:WslProfile | Should -Be $own
	}

	It "hands over [<Theme>] as <Expected>" -ForEach @(
		@{ Theme = "https://example.com/My.omp.json"; Expected = "https://example.com/My.omp.json" }
		@{ Theme = "D:\Themes\My.omp.json"; Expected = "/mnt/d/Themes/My.omp.json" }
	) {
		$global:Configuration.Universal.OhMyPoshThemeFile = $Theme

		Initialize-WSLEnvironment

		@(Get-Content -LiteralPath $script:WslProfile | Where-Object { $_ }) | Should -Be "eval `"`$(oh-my-posh init bash --config '$Expected')`""
	}
}
