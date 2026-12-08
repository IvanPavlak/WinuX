#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. (Join-Path $ModuleRoot "System\Functions\Measure-ShellStartup.ps1")
	. (Join-Path $ModuleRoot "System\Functions\Invoke-ShellStartupSample.ps1")

	if (-not (Get-Module -Name Logging)) {
		function Write-LogTitle { param($Message) }
		function Write-LogStep { param($Message, [switch]$NoLeadingNewline) }
		function Write-LogWarning { param($Message) }
	}
}

Describe "Measure-ShellStartup" {
	BeforeEach {
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogWarning { }

		# Every launch is recorded; the wall time is a deterministic function of what is skipped,
		# so the medians and deltas can be asserted exactly. A bare start costs 200; Core 400; each
		# guarded stage adds 100 unless it is skipped. The in-shell trace reports 90 per stage that
		# ran (the 10 missing per stage is the harness's own overhead, as in reality).
		$script:launches = [System.Collections.Generic.List[object]]::new()
		Mock Invoke-ShellStartupSample {
			$script:launches.Add([pscustomobject]@{ Skip = $Skip; Bare = [bool]$Bare; IncludeDeferred = [bool]$IncludeDeferred; ProfilePath = $ProfilePath })
			if ($Bare) { return [pscustomobject]@{ Milliseconds = 200; Stages = @{} } }

			$skipped = @("$Skip" -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
			$all = @("Schema", "Greeting", "OhMyPosh")
			$ran = if ($skipped -contains "All") { @() } else { @($all | Where-Object { $skipped -notcontains $_ }) }

			$stages = @{ Core = 390 }
			foreach ($name in $ran) { $stages[$name] = 90 }
			# A child told to drain the deferred queue also traces what runs after the profile:
			# the queue entries (the startup tasks' one only when that stage ran) and the prompts.
			if ($IncludeDeferred) {
				$stages["Deferred-LogMaintenance"] = 10
				if ($ran -contains "OhMyPosh") { $stages["Deferred-StartupTasks"] = 60 }
				$stages["FirstPrompt"] = 270
			}
			return [pscustomobject]@{ Milliseconds = 400 + 100 * $ran.Count; Stages = $stages }
		}

		$script:previousSession = $env:WT_SESSION
		$env:WT_SESSION = "test-session"
	}

	AfterEach {
		$env:WT_SESSION = $script:previousSession
	}

	Context "Cumulative mode" {
		It "walks bare, Core, then one added stage at a time, each configuration Runs times" {
			$rows = Measure-ShellStartup -Runs 2 -Stages Schema, Greeting, OhMyPosh -PassThru

			@($rows | ForEach-Object Configuration) | Should -Be @("bare (-NoProfile)", "Core", "+ Schema", "+ Greeting", "+ OhMyPosh")
			$script:launches.Count | Should -Be 10

			# The bare row launches with -NoProfile; Core skips everything; each later row skips
			# exactly the stages that come after the one it adds.
			$script:launches[0].Bare | Should -BeTrue
			$script:launches[2].Skip | Should -Be "All"
			$script:launches[4].Skip | Should -Be "Greeting,OhMyPosh"
			$script:launches[6].Skip | Should -Be "OhMyPosh"
			$script:launches[8].Skip | Should -Be ""
		}

		It "reports the delta to the previous row and the stage's own in-shell time" {
			$rows = @(Measure-ShellStartup -Runs 3 -Stages Schema, Greeting, OhMyPosh -PassThru)

			$rows[0].Median | Should -Be 200
			$rows[0].Delta | Should -BeNullOrEmpty
			$rows[1].Median | Should -Be 400
			$rows[1].Delta | Should -Be 200
			$rows[1].InShell | Should -Be 390
			$rows[2].Median | Should -Be 500
			$rows[2].Delta | Should -Be 100
			$rows[2].InShell | Should -Be 90
			$rows[3].Delta | Should -Be 100
		}

		It "records how many runs each row is based on" {
			$rows = @(Measure-ShellStartup -Runs 4 -Stages Schema -PassThru)

			@($rows | ForEach-Object Runs) | Should -Be @(4, 4, 4)
		}

		It "walks every stage the profile guards by default, the startup tasks last" {
			# The default -Stages must name the stages as the profile does: a stage it misspells
			# (or still calls by an old name, like RepositoryUpdate) is skipped by nothing and
			# measured as zero.
			$profilePath = Join-Path (Get-RepositoryPath).PowerShell "Microsoft.PowerShell_profile.ps1"
			$guarded = @([regex]::Matches((Get-Content -LiteralPath $profilePath -Raw), 'Test-StartupStage\s+-Name\s+"([^"$]+)"') |
					ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'Core' })

			$rows = @(Measure-ShellStartup -Runs 1 -PassThru)
			$walked = @($rows | ForEach-Object { $_.Configuration -replace '^\+ ', '' })

			$guarded.Count | Should -BeGreaterThan 0
			foreach ($stage in $guarded) {
				$walked | Should -Contain $stage -Because "the profile guards a stage named [$stage]"
			}
			$walked[-1] | Should -Be 'StartupTasks'
			$walked | Should -Not -Contain 'RepositoryUpdate'
		}
	}

	Context "Isolated mode" {
		It "walks the full start, then the full start minus each stage" {
			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, Greeting, OhMyPosh -PassThru)

			@($rows | ForEach-Object Configuration) | Should -Be @("full", "- Schema", "- Greeting", "- OhMyPosh")
			$script:launches[0].Skip | Should -Be ""
			$script:launches[1].Skip | Should -Be "Schema"
			$script:launches[3].Skip | Should -Be "OhMyPosh"
		}

		It "reports each stage's saving against the full start and its in-shell time from the full run" {
			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, Greeting, OhMyPosh -PassThru)

			$rows[0].Median | Should -Be 700
			$rows[0].Delta | Should -BeNullOrEmpty
			$rows[1].Median | Should -Be 600
			$rows[1].Delta | Should -Be -100
			$rows[1].InShell | Should -Be 90
		}
	}

	Context "IncludeDeferred and ProfilePath" {
		It "passes both to every child that loads a profile, and neither to the bare start" {
			$null = Measure-ShellStartup -Runs 1 -Stages Schema -IncludeDeferred -ProfilePath "C:\MyRepo\profile.ps1"

			$script:launches[0].Bare | Should -BeTrue
			$script:launches[0].IncludeDeferred | Should -BeFalse
			$script:launches[0].ProfilePath | Should -BeNullOrEmpty
			foreach ($launch in @($script:launches | Select-Object -Skip 1)) {
				$launch.IncludeDeferred | Should -BeTrue
				$launch.ProfilePath | Should -Be "C:\MyRepo\profile.ps1"
			}
		}

		It "passes neither when they are not given" {
			$null = Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema

			@($script:launches | Where-Object { $_.IncludeDeferred -or $_.ProfilePath }).Count | Should -Be 0
		}

		It "ends the Isolated table with the deferred entries by name and then the prompts, from the full start" {
			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 3 -Stages Schema, Greeting, OhMyPosh -IncludeDeferred -PassThru)

			@($rows | ForEach-Object Configuration) | Should -Be @("full", "- Schema", "- Greeting", "- OhMyPosh", "Deferred-LogMaintenance", "Deferred-StartupTasks", "FirstPrompt")
			$rows[4].InShell | Should -Be 10
			$rows[5].InShell | Should -Be 60
			$rows[6].InShell | Should -Be 270
			$rows[5].Runs | Should -Be 3
		}

		It "gives those rows no wall time and no delta" {
			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, OhMyPosh -IncludeDeferred -PassThru | Where-Object { $_.Configuration -match '^(Deferred-|FirstPrompt)' })

			$rows.Count | Should -Be 3
			foreach ($row in $rows) {
				$row.Min | Should -BeNullOrEmpty
				$row.Median | Should -BeNullOrEmpty
				$row.Max | Should -BeNullOrEmpty
				$row.Delta | Should -BeNullOrEmpty
			}
		}

		It "reads them from the last row in Cumulative mode, where every stage ran" {
			# Deferred-StartupTasks is traced only by a child whose last stage ran: the Core row
			# and the rows before the last stage do not have it.
			$rows = @(Measure-ShellStartup -Runs 2 -Stages Schema, Greeting, OhMyPosh -IncludeDeferred -PassThru)

			@($rows | ForEach-Object Configuration) | Should -Be @("bare (-NoProfile)", "Core", "+ Schema", "+ Greeting", "+ OhMyPosh", "Deferred-LogMaintenance", "Deferred-StartupTasks", "FirstPrompt")
			$rows[6].InShell | Should -Be 60
			$rows[6].Runs | Should -Be 2
		}

		It "leaves out an entry the full start did not trace" {
			Mock Invoke-ShellStartupSample {
				return [pscustomobject]@{ Milliseconds = 500; Stages = @{ Core = 390; "Deferred-LogMaintenance" = 10; FirstPrompt = 270 } }
			}

			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, Greeting -IncludeDeferred -PassThru)

			@($rows | ForEach-Object Configuration) | Should -Be @("full", "- Schema", "- Greeting", "Deferred-LogMaintenance", "FirstPrompt")
		}

		It "adds no such rows without -IncludeDeferred" {
			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, Greeting, OhMyPosh -PassThru)

			@($rows | Where-Object { $_.Configuration -match '^(Deferred-|FirstPrompt)' }).Count | Should -Be 0
		}

		It "prints the rows and says what they are" {
			$null = Measure-ShellStartup -Mode Isolated -Runs 1 -Stages Schema, OhMyPosh -IncludeDeferred

			Should -Invoke Write-LogStep -Times 3 -ParameterFilter { $Message -match "^\s+(Deferred-LogMaintenance|Deferred-StartupTasks|FirstPrompt)\s" }
			Should -Invoke Write-LogStep -Times 1 -ParameterFilter { $Message -match "what ran after the profile returned" }
		}
	}

	Context "Medians" {
		It "takes the middle value of an odd sample count and the mean of the two middle values of an even one" {
			# The four wall times repeat for every configuration, so each row sees the same samples.
			$script:sequence = @(300, 100, 900, 200)
			$script:launchIndex = 0
			Mock Invoke-ShellStartupSample {
				$value = $script:sequence[$script:launchIndex % $script:sequence.Count]
				$script:launchIndex++
				return [pscustomobject]@{ Milliseconds = $value; Stages = @{} }
			}

			$rows = @(Measure-ShellStartup -Mode Isolated -Runs 4 -Stages Schema -PassThru | Select-Object -First 1)
			$rows[0].Median | Should -Be 250
			$rows[0].Min | Should -Be 100
			$rows[0].Max | Should -Be 900
		}
	}

	Context "Output" {
		It "returns nothing without -PassThru and prints the table instead" {
			$result = Measure-ShellStartup -Runs 1 -Stages Schema

			$result | Should -BeNullOrEmpty
			Should -Invoke Write-LogStep -Times 3 -ParameterFilter { $Message -match "^\s+(bare|Core|\+ Schema)" }
		}

		It "warns when not running inside Windows Terminal" {
			$env:WT_SESSION = $null

			$null = Measure-ShellStartup -Runs 1 -Stages Schema

			Should -Invoke Write-LogWarning -Times 1
		}

		It "does not warn inside Windows Terminal" {
			$null = Measure-ShellStartup -Runs 1 -Stages Schema

			Should -Invoke Write-LogWarning -Times 0
		}
	}
}
