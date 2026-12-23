#Requires -Modules Pester

BeforeAll {
	# Put back exactly the logging state this file found (see Write-Log.Tests.ps1).
	$script:SavedLoggingState = $global:LoggingState
	$script:Modules = (Get-RepositoryPath).Modules
	$script:LoggingManifest = Join-Path $script:Modules "Logging\Logging.psd1"
	Import-Module $script:LoggingManifest -Force
	$script:Pwsh = Join-Path $PSHOME 'pwsh.exe'
}

AfterAll {
	$global:LoggingState = $script:SavedLoggingState
	Remove-Module Logging -Force -ErrorAction SilentlyContinue
}

Describe "Invoke-LoggedCommand" {
	BeforeEach {
		$script:Shown = [System.Collections.Generic.List[object]]::new()
		Mock -ModuleName Logging Out-Host { $script:Shown.Add($InputObject) }
		Mock -ModuleName Logging Write-LogDebug { }
	}

	It "shows the lines and returns nothing" {
		$result = Invoke-LoggedCommand { 'one'; 'two' }

		$result | Should -BeNullOrEmpty
		$script:Shown | Should -Be @('one', 'two')
	}

	It "sees the caller's variables" {
		$name = 'MyProject'

		Invoke-LoggedCommand { "building $name" }

		$script:Shown | Should -Be @('building MyProject')
	}

	# {ESC} stands for the escape character: Pester's report holds the names and this data, and
	# cannot be written with a control character in either.
	It "drops a line that only redraws progress: <Name>" -ForEach @(
		@{ Name = 'a spinner dash'; Line = ' - ' }
		@{ Name = 'a spinner backslash'; Line = '\' }
		@{ Name = 'a block bar with a percentage'; Line = "`u{2588}`u{2588}`u{2588}`u{2592}`u{2592}  45%" }
		@{ Name = 'a block bar with a size'; Line = "`u{2588}`u{2588}`u{2592}  1.5 MB / 10 MB" }
		@{ Name = 'the bar of conda'; Line = 'python-3.12 | 25.1 MB | ####5     |  45%' }
		@{ Name = 'a bracket bar'; Line = '[=====     ] 45%' }
		@{ Name = 'a bracket bar with the percentage inside'; Line = '[=====      45.0%          ]' }
		@{ Name = 'a text ending in a percentage'; Line = 'Progress: Downloading git 2.45.0... 45%' }
		@{ Name = 'spaces that wipe a line'; Line = '          ' }
		@{ Name = 'an erase code'; Line = '{ESC}[2K' }
	) {
		$text = $Line.Replace('{ESC}', "`e")

		Invoke-LoggedCommand { 'before'; $text; 'after' }

		$script:Shown | Should -Be @('before', 'after')
	}

	It "keeps an ordinary line: <Name>" -ForEach @(
		@{ Name = 'a percentage as a result'; Line = 'Coverage: 85%' }
		@{ Name = 'a percentage at the start'; Line = '100% of 12 tests passed' }
		@{ Name = 'a list item'; Line = '- a list item' }
		@{ Name = 'a table row'; Line = '| Name | Version |' }
		@{ Name = 'a banner of blocks'; Line = "`u{2588}`u{2588} banner `u{2588}`u{2588}" }
		@{ Name = 'an indented line'; Line = '    indented' }
		@{ Name = 'a colored line'; Line = '{ESC}[32mgreen{ESC}[0m' }
	) {
		$text = $Line.Replace('{ESC}', "`e")

		Invoke-LoggedCommand { $text }

		$script:Shown | Should -Be @($text)
	}

	It "turns repeated blank lines into one and removes the codes that move the cursor" {
		Invoke-LoggedCommand { 'a'; ''; ''; ''; "`e[2K`e[1Gb" }

		$script:Shown | Should -Be @('a', '', 'b')
	}

	It "leaves objects and PowerShell errors as they are" {
		Invoke-LoggedCommand { [pscustomobject]@{ Name = 'x' }; Write-Error 'boom' -ErrorAction Continue 2>&1 }

		$script:Shown.Count | Should -Be 2
		$script:Shown[0].Name | Should -Be 'x'
		$script:Shown[1] | Should -BeOfType [System.Management.Automation.ErrorRecord]
	}

	It "sets the output to UTF-8 for the call only, also when the block throws" {
		$savedWsl = $env:WSL_UTF8
		$savedPython = $env:PYTHONIOENCODING
		$encoding = [Console]::OutputEncoding.WebName
		try {
			Remove-Item Env:WSL_UTF8 -ErrorAction SilentlyContinue
			$env:PYTHONIOENCODING = 'latin-1'
			$script:During = $null

			{ Invoke-LoggedCommand { $script:During = "$env:WSL_UTF8 $env:PYTHONIOENCODING"; throw 'boom' } } | Should -Throw 'boom'

			$script:During | Should -Be '1 utf-8'
			Test-Path Env:WSL_UTF8 | Should -BeFalse -Because "it was not set before"
			$env:PYTHONIOENCODING | Should -Be 'latin-1'
			[Console]::OutputEncoding.WebName | Should -Be $encoding
		}
		finally {
			$env:WSL_UTF8 = $savedWsl
			$env:PYTHONIOENCODING = $savedPython
		}
	}

	It "keeps a program's exit code and shows its errors as plain lines" -Tag 'Integration' {
		Invoke-LoggedCommand { cmd /c 'echo out& echo problem 1>&2& exit /b 7' 2>&1 }

		$LASTEXITCODE | Should -Be 7
		# The two streams are read side by side, so their order is not fixed.
		$script:Shown.Count | Should -Be 2
		$script:Shown | Should -Contain 'out'
		$script:Shown | Should -Contain 'problem'
		$script:Shown | Should -BeOfType [string]
	}

	It "reads a program's UTF-8 text, whatever the console was set to" -Tag 'Integration' {
		$previous = [Console]::OutputEncoding
		try { [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(437) }
		catch {
			Set-ItResult -Skipped -Because 'this run has no console'
			return
		}
		try {
			$file = Join-Path $TestDrive 'utf8.txt'
			[System.IO.File]::WriteAllText($file, "`u{0161}`u{0111}`u{010D}`r`n")

			Invoke-LoggedCommand { cmd /c type $file 2>&1 }

			$script:Shown | Should -Be @("`u{0161}`u{0111}`u{010D}")
			[Console]::OutputEncoding.CodePage | Should -Be 437
		}
		finally {
			[Console]::OutputEncoding = $previous
		}
	}
}

Describe "Calls of Invoke-LoggedCommand" {
	# A program's errors reach the log only when they are merged at the program, inside the block.
	It "merges the errors of every program it runs" {
		$checked = 0
		$missing = foreach ($file in Get-ChildItem $script:Modules -Recurse -Filter *.ps1 | Where-Object FullName -NotMatch '\\Tests\\') {
			$tree = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
			$calls = $tree.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] -and $args[0].GetCommandName() -eq 'Invoke-LoggedCommand' }, $true)
			foreach ($call in $calls) {
				$block = $call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] }
				foreach ($command in $block.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true)) {
					# PowerShell, not programs: their lines reach the log as they are.
					if ($command.GetCommandName() -in 'scoop', 'Invoke-Expression', 'ForEach-Object', 'Write-LogError') { continue }
					# In parentheses it only supplies an argument, such as a path.
					$parent = $command.Parent
					while ($parent -ne $call -and $parent -isnot [System.Management.Automation.Language.ParenExpressionAst]) { $parent = $parent.Parent }
					if ($parent -ne $call) { continue }
					$checked++
					$merged = $command.Redirections | Where-Object { $_ -is [System.Management.Automation.Language.MergingRedirectionAst] -and $_.FromStream -eq 'Error' }
					if (-not $merged) { "$($file.Name):$($command.Extent.StartLineNumber) $($command.Extent.Text)" }
				}
			}
		}

		$missing | Should -BeNullOrEmpty
		$checked | Should -BeGreaterThan 20
	}
}

# A real transcript in a child shell: what the Bootstrap log gets.
Describe "The transcript of a run" -Tag 'Integration' {
	BeforeAll {
		$log = Join-Path $TestDrive 'transcript.log'
		$child = Join-Path $TestDrive 'child.ps1'
		Set-Content -LiteralPath $child -Value @"
`$ErrorActionPreference = 'Continue'
Import-Module '$($script:LoggingManifest)' -Force
. '$(Join-Path $script:Modules 'Helper\Functions\Resolve-Selection.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\Resolve-MenuAnswer.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\Get-MenuRow.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\Split-ConsoleText.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\Format-MenuView.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\ProcessGroupRecursive.ps1')'
. '$(Join-Path $script:Modules 'Helper\Functions\Loading-Spinner.ps1')'
. '$(Join-Path $script:Modules 'Bootstrap\Functions\Invoke-PersonalStepCommand.ps1')'
. '$((Get-ChildItem $script:Modules -Recurse -Filter Get-ConfigSetting.ps1 | Select-Object -First 1).FullName)'
function Custom-ReadHost { '1' }
function Test-MenuKeyInput { `$false }
`$global:Configuration = @{ LoadingSpinners = @{ Dots = @{ Symbols = @('<frame>'); Delay = 50 } }; DefaultSpinner = 'Dots'; Logging = @{ FileLogging = @{ Enabled = `$false } } }
Start-Transcript -Path '$log' | Out-Null
Invoke-LoggedCommand { cmd /c 'echo program-line& echo program-error 1>&2' 2>&1 }
`$null = Invoke-PersonalStepCommand -Path '$(Join-Path $TestDrive 'step.cmd')'
`$null = Resolve-Selection -Prompt 'Choose' -OptionList @('Yes', 'No')
Write-LogSegments @(@{ Text = 'one ' }, @{ Text = 'two'; Style = 'Success' })
`$spinner = Loading-Spinner -Start -Label 'Working'
Loading-Spinner -Stop -Spinner `$spinner
`$null = Loading-Spinner -Function { Start-Sleep -Milliseconds 300 } -Label 'Job'
Stop-Transcript | Out-Null
"@
		Set-Content -LiteralPath (Join-Path $TestDrive 'step.cmd') -Value "@echo off`r`necho step-line`r`necho step-error 1>&2"
		& $script:Pwsh -NoProfile -File $child *> (Join-Path $TestDrive 'console.txt')
		$script:Log = @(Get-Content -LiteralPath $log | ForEach-Object TrimEnd)
	}

	It "holds a program's output and errors, once each: <Text>" -ForEach @(
		@{ Text = 'program-line' }, @{ Text = 'program-error' }, @{ Text = 'step-line' }, @{ Text = 'step-error' }
	) {
		@($script:Log | Where-Object { $_ -match "^$Text" }).Count | Should -Be 1
	}

	It "holds a menu line and a line of several colors in one piece" {
		$script:Log | Should -Contain ' [1] Yes'
		$script:Log | Should -Contain ' [2] No'
		$script:Log | Should -Contain 'one two'
	}

	It "holds the end of a spinner, but none of its frames" {
		$script:Log -join "`n" | Should -Match '✓ Working'
		$script:Log -join "`n" | Should -Match '✓ Job'
		$script:Log -join "`n" | Should -Not -Match '<frame>'
	}
}
