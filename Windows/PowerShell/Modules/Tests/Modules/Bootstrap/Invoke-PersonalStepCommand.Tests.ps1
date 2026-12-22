#Requires -Modules Pester

BeforeAll {
	$BootstrapFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions"
	# Dot-sourced so it exists even in sessions whose imported Bootstrap module predates the export.
	. "$BootstrapFunctionsPath\Invoke-PersonalStepCommand.ps1"
	. (Join-Path (Get-RepositoryPath).Modules "Logging\Functions\Invoke-LoggedCommand.ps1")
}

# Real child processes: a temporary script and a temporary batch file report their working
# directory and arguments, print to the console and exit with a known code.
Describe "Invoke-PersonalStepCommand" -Tag 'Integration' {
	BeforeEach {
		Mock Write-LogError { }
		$script:Folder = Join-Path $TestDrive 'My Repo'
		New-Item -ItemType Directory -Path $script:Folder -Force | Out-Null
		$script:Report = Join-Path $TestDrive 'report.txt'
	}

	It "runs a .ps1 in a child pwsh with its arguments and working directory and returns exactly its exit code" {
		$script = Join-Path $script:Folder 'install.ps1'
		Set-Content -LiteralPath $script -Value @"
Write-Output 'printed to the console'
Set-Content -LiteralPath '$($script:Report)' -Value ((Get-Location).Path, `$args.Count, `$args[0], `$args[1])
exit 3
"@
		$before = (Get-Location).Path

		$result = @(Invoke-PersonalStepCommand -Path $script -Arguments @('deploy', 'two words') -WorkingDirectory $script:Folder)

		$result.Count | Should -Be 1
		$result[0] | Should -BeOfType [int]
		$result[0] | Should -Be 3
		$report = Get-Content -LiteralPath $script:Report
		$report[0] | Should -Be $script:Folder
		$report[1] | Should -Be '2'
		$report[2] | Should -Be 'deploy'
		$report[3] | Should -Be 'two words'
		(Get-Location).Path | Should -Be $before
	}

	It "runs a .cmd directly and returns its exit code" {
		$batch = Join-Path $script:Folder 'install.cmd'
		Set-Content -LiteralPath $batch -Value "@echo off`r`necho %1> ""$($script:Report)""`r`nexit /b 5"

		$result = @(Invoke-PersonalStepCommand -Path $batch -Arguments @('deploy') -WorkingDirectory $script:Folder)

		$result | Should -Be @(5)
		(Get-Content -LiteralPath $script:Report).Trim() | Should -Be 'deploy'
	}

	It "waits for the program only, not for a process the program left running" {
		$script = Join-Path $script:Folder 'starter.ps1'
		Set-Content -LiteralPath $script -Value @"
Start-Process -FilePath '$(Join-Path $PSHOME 'pwsh.exe')' -ArgumentList '-NoProfile', '-Command', 'Start-Sleep -Seconds 20' -WindowStyle Hidden
exit 0
"@
		$watch = [System.Diagnostics.Stopwatch]::StartNew()

		$result = Invoke-PersonalStepCommand -Path $script

		$watch.Stop()
		$result | Should -Be 0
		$watch.Elapsed.TotalSeconds | Should -BeLessThan 15
	}

	It "stops reading once the program has exited, although an app it left running holds its output open" {
		# start /b hands the program's own output on; -w 1234 only makes the app recognizable below.
		$batch = Join-Path $script:Folder 'leaves.cmd'
		Set-Content -LiteralPath $batch -Value "@echo off`r`nstart /b """" ping -n 16 -w 1234 127.0.0.1`r`nexit /b 3"
		$watch = [System.Diagnostics.Stopwatch]::StartNew()
		try {
			Invoke-PersonalStepCommand -Path $batch | Should -Be 3

			$watch.Elapsed.TotalSeconds | Should -BeLessThan 10
		}
		finally {
			Get-CimInstance Win32_Process -Filter "Name = 'ping.exe'" | Where-Object CommandLine -Match '-n 16 -w 1234 ' |
				ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
		}
	}

	It "shows text that is not English as the program wrote it" {
		$script:Shown = [System.Collections.Generic.List[string]]::new()
		Mock Out-Host { $script:Shown.Add("$InputObject") }
		$text = Join-Path $script:Folder 'utf8.txt'
		[System.IO.File]::WriteAllText($text, "`u{0161}`u{0111}`u{010D}`r`n")
		$batch = Join-Path $script:Folder 'type.cmd'
		Set-Content -LiteralPath $batch -Value "@type ""$text"""

		Invoke-PersonalStepCommand -Path $batch | Should -Be 0

		$script:Shown | Should -Be @("`u{0161}`u{0111}`u{010D}")
	}

	It "shows every line the program prints, errors included" {
		$script:Shown = [System.Collections.Generic.List[string]]::new()
		Mock Out-Host { $script:Shown.Add("$InputObject") }
		$batch = Join-Path $script:Folder 'talk.cmd'
		Set-Content -LiteralPath $batch -Value "@echo off`r`nfor /L %%i in (1,1,500) do echo line %%i`r`necho problem 1>&2`r`nexit /b 4"

		Invoke-PersonalStepCommand -Path $batch | Should -Be 4

		$script:Shown.Count | Should -Be 501
		$script:Shown | Should -Contain 'line 500'
		$script:Shown | Should -Contain 'problem'
	}

	It "gives the program the console itself with -Interactive, and shows nothing of it" {
		Mock Out-Host { }
		$batch = Join-Path $script:Folder 'ask.cmd'
		Set-Content -LiteralPath $batch -Value "@echo off`r`necho asking> ""$($script:Report)""`r`nexit /b 6"

		$result = @(Invoke-PersonalStepCommand -Path $batch -Interactive)

		$result | Should -Be @(6)
		(Get-Content -LiteralPath $script:Report).Trim() | Should -Be 'asking'
		Should -Invoke Out-Host -Times 0
	}

	It "returns 1 and reports a program that cannot be started, whatever ran before it" {
		# A missing folder, not a broken .exe: Windows answers that one with a dialog.
		$step = Join-Path $script:Folder 'never.cmd'
		Set-Content -LiteralPath $step -Value '@exit /b 0'
		$global:LASTEXITCODE = 0

		Invoke-PersonalStepCommand -Path $step -WorkingDirectory (Join-Path $script:Folder 'missing') | Should -Be 1

		Should -Invoke Write-LogError -Times 1 -Exactly
	}

	It "returns 0 for a script that succeeds" {
		$script = Join-Path $script:Folder 'ok.ps1'
		Set-Content -LiteralPath $script -Value 'exit 0'

		Invoke-PersonalStepCommand -Path $script | Should -Be 0
	}

	It "refuses an unsupported file type without starting anything" {
		Mock Start-Process { }
		$text = Join-Path $script:Folder 'notes.txt'
		Set-Content -LiteralPath $text -Value 'x'

		Invoke-PersonalStepCommand -Path $text | Should -Be 1

		Should -Invoke Start-Process -Times 0
		Should -Invoke Write-LogError -Times 1 -Exactly
	}
}
