#Requires -Modules Pester

BeforeAll {
	$BootstrapFunctionsPath = Join-Path (Get-RepositoryPath).Modules "Bootstrap\Functions"
	# Dot-sourced so it exists even in sessions whose imported Bootstrap module predates the export.
	. "$BootstrapFunctionsPath\Invoke-PersonalStepCommand.ps1"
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
