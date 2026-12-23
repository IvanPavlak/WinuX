#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\ProcessGroupRecursive.ps1"
	. "$FunctionsPath\Resolve-MenuAnswer.ps1"
	. "$FunctionsPath\Get-MenuRow.ps1"
	. "$FunctionsPath\Split-ConsoleText.ps1"
	. "$FunctionsPath\Format-MenuView.ps1"
	. "$FunctionsPath\Resolve-Selection.ps1"

	# Stub Custom-ReadHost for interactive prompts
	function Custom-ReadHost { param($Prompt, [string]$ForegroundColor, [switch]$AddNewLine) "" }

	# Answers are typed unless a test says otherwise: a real console must never be waited for
	function Test-MenuKeyInput { $false }
	function Read-MenuSelection { param($Option, $Prompt, $ForegroundColor, $DefaultRow, $Open, $PageSize, [switch]$Multiple, [switch]$Detached) }
}

Describe "Resolve-Selection" {
	Context "When InputObject is provided with flat OptionList" {
		It "Should resolve valid numeric input to option names" {
			$result = Resolve-Selection -InputObject @("1") -OptionList @("Alpha", "Beta", "Gamma")
			$result | Should -Be "Alpha"
		}

		It "Should resolve valid name input (case-insensitive)" {
			$result = Resolve-Selection -InputObject @("beta") -OptionList @("Alpha", "Beta", "Gamma")
			$result | Should -Be "Beta"
		}

		It "Should resolve multiple inputs" {
			$result = Resolve-Selection -InputObject @("1", "3") -OptionList @("Alpha", "Beta", "Gamma")
			$result | Should -Contain "Alpha"
			$result | Should -Contain "Gamma"
		}

		It "Should return unique results" {
			$result = Resolve-Selection -InputObject @("1", "Alpha") -OptionList @("Alpha", "Beta")
			$result.Count | Should -Be 1
			$result | Should -Be "Alpha"
		}

		It "Should return null for empty input when no valid items" {
			$result = Resolve-Selection -InputObject @("", " ")
			$result | Should -BeNullOrEmpty
		}
	}

	Context "When InputObject contains invalid selections" {
		It "Should warn about invalid selections and return valid ones" {
			Mock Write-Host { }

			$result = Resolve-Selection -InputObject @("1", "99") -OptionList @("Alpha", "Beta")

			$result | Should -Contain "Alpha"
		}
	}

	Context "When using hierarchical GroupsConfig" {
		BeforeAll {
			$testGroupsConfig = @(
				@{
					"Tools" = @(
						@{ Name = "Swagger"; Url = "http://localhost/swagger" },
						@{ Name = "Health"; Url = "http://localhost/health" }
					)
				}
			)
		}

		It "Should resolve numeric index path in hierarchical mode" {
			$result = Resolve-Selection -InputObject @("1.1") -GroupsConfig $testGroupsConfig

			$result | Should -Not -BeNullOrEmpty
			$result.PathNames | Should -Contain "Swagger"
		}

		It "Should resolve by group name in hierarchical mode" {
			$result = Resolve-Selection -InputObject @("Swagger") -GroupsConfig $testGroupsConfig

			$result | Should -Not -BeNullOrEmpty
		}

		It "Should expand parent selection to children for NameUrl groups" {
			# Selecting "Tools" (index 1) should expand to its children
			$result = Resolve-Selection -InputObject @("Tools") -GroupsConfig $testGroupsConfig

			# Tools group has NameUrl children, so selecting parent expands to children
			$result | Should -Not -BeNullOrEmpty
		}

		It "Should return the valid selections when others are invalid in hierarchical mode" {
			Mock Write-Host { }

			$result = @(Resolve-Selection -InputObject @("Swagger", "NoSuchGroup") -GroupsConfig $testGroupsConfig)

			$result.Count | Should -Be 1
			$result[0].PathNames | Should -Contain "Swagger"
			Should -Invoke Write-Host -Times 1 -Exactly
		}

		It "Should report nothing when every selection is valid in hierarchical mode" {
			Mock Write-Host { }

			Resolve-Selection -InputObject @("Swagger", "Health") -GroupsConfig $testGroupsConfig | Out-Null

			Should -Invoke Write-Host -Times 0
		}

		It "Should return `$null for an invalid hierarchical selection instead of breaking the caller's loop" {
			Mock Write-Host { }

			# The old implementation used a bare `break` here, which propagates OUT of the
			# function into the nearest loop in the CALLER (e.g. Open-Workspace's action
			# loop) and silently aborted every remaining action. Every iteration completing
			# below proves resolution failure no longer leaks flow control.
			$iterationsCompleted = 0
			foreach ($attempt in 1..3) {
				$result = Resolve-Selection -InputObject @("NoSuchGroup") -GroupsConfig $testGroupsConfig
				$result | Should -BeNullOrEmpty
				$iterationsCompleted++
			}

			$iterationsCompleted | Should -Be 3
		}
	}

	Context "When the options are listed" {
		BeforeEach {
			$script:Drawn = [System.Collections.Generic.List[string]]::new()
			Mock Write-Host { $script:Drawn.Add(("$Object" -replace '\e\[[0-9;]*m')) }
			Mock Custom-ReadHost { "1" }
		}

		# The transcript puts every Write-Host on a line of its own.
		It "writes each option of a flat menu in one piece" {
			Resolve-Selection -OptionList @("Yes", "No") | Out-Null

			$script:Drawn | Should -Contain " [1] Yes"
			$script:Drawn | Should -Contain " [2] No"
		}

		It "writes each option of a hierarchical menu in one piece" {
			Resolve-Selection -GroupsConfig @(@{ "Tools" = @(@{ Name = "Swagger"; Url = "http://localhost/swagger" }) }) | Out-Null

			@($script:Drawn | Where-Object { $_ -match '^\s+\[1\] Tools' }).Count | Should -Be 1
			@($script:Drawn | Where-Object { $_ -match '^\s+\[1\.1\] Swagger' }).Count | Should -Be 1
		}
	}

	Context "When AllowEmptyPromptResponse is set" {
		It "Should return null for empty interactive input" {
			Mock Custom-ReadHost { "" }

			$result = Resolve-Selection -AllowEmptyPromptResponse -OptionList @("A", "B")

			$result | Should -BeNullOrEmpty
		}
	}

	Context "When ConfirmationMessage is provided" {
		BeforeEach {
			Mock Write-Host { }
		}

		It "Should default to No when Enter is pressed" {
			Mock Custom-ReadHost { "" }

			$result = Resolve-Selection -ConfirmationMessage "Are you sure?"

			$result | Should -Be "No"
		}

		It "Should return Yes only on explicit confirmation" {
			Mock Custom-ReadHost { "Yes" }

			$result = Resolve-Selection -ConfirmationMessage "Are you sure?"

			$result | Should -Be "Yes"
		}

		It "Should render the confirmation message as a red prompt" {
			Mock Custom-ReadHost { "No" }

			Resolve-Selection -ConfirmationMessage "Are you sure you want to delete all volumes?" | Out-Null

			Should -Invoke Custom-ReadHost -Times 1 -ParameterFilter {
				$ForegroundColor -eq "Red" -and $Prompt -match 'Are you sure you want to delete all volumes\?'
			}
		}

		It "Should let an explicit DefaultOptionIndex win over the No default" {
			Mock Custom-ReadHost { "" }

			$result = Resolve-Selection -ConfirmationMessage "Are you sure?" -DefaultOptionIndex 1

			$result | Should -Be "Yes"
		}

		It "Should not force a default when the OptionList has no No option" {
			Mock Custom-ReadHost { "Proceed" }

			$result = Resolve-Selection -ConfirmationMessage "Are you sure?" -OptionList @("Proceed", "Abort")

			$result | Should -Be "Proceed"
		}
	}

	Context "When an answer is typed" {
		BeforeEach {
			Mock Write-Host { }
			$script:Answers = [System.Collections.Generic.Queue[string]]::new()
			Mock Custom-ReadHost { $script:Answers.Dequeue() }
		}

		It "Should ask again when a single menu is given several options" {
			"1 2", "2" | ForEach-Object { $script:Answers.Enqueue($_) }

			Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma") | Should -Be "Beta"

			$script:Answers.Count | Should -Be 0
		}

		It "Should return several options from a menu that takes them" {
			$script:Answers.Enqueue("3,1")

			Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma") -AllowMultipleSelections | Should -Be @("Gamma", "Alpha")
		}

		It "Should take a name that holds a space and a comma" {
			$script:Answers.Enqueue("No, just show command")

			Resolve-Selection -OptionList @("Yes", "No, just show command") | Should -Be "No, just show command"
		}

		It "Should print a long list whole, since it cannot scroll" {
			$script:Drawn = [System.Collections.Generic.List[string]]::new()
			Mock Write-Host { $script:Drawn.Add(("$Object" -replace '\e\[[0-9;]*m')) }
			$script:Answers.Enqueue("20")

			Resolve-Selection -OptionList @(1..20 | ForEach-Object { "Option $_" }) | Should -Be "Option 20"

			@($script:Drawn | Where-Object { $_ -match '^ \[\d+\]' }).Count | Should -Be 20
		}

		It "Should ask again after an answer of separators only" {
			",", "1" | ForEach-Object { $script:Answers.Enqueue($_) }

			Resolve-Selection -OptionList @("Alpha", "Beta") | Should -Be "Alpha"
		}

		It "Should take separators only for an empty answer" {
			",", " , " | ForEach-Object { $script:Answers.Enqueue($_) }

			Resolve-Selection -OptionList @("Alpha", "Beta") -DefaultOptionIndex 2 | Should -Be "Beta"
			Resolve-Selection -OptionList @("Alpha", "Beta") -AllowEmptyPromptResponse | Should -BeNullOrEmpty
		}
	}

	Context "When group picks overlap" {
		BeforeAll {
			$urls = 1..11 | ForEach-Object { @{ Name = "Item$_"; Url = "http://localhost/$_" } }
			$script:OverlapGroups = @(
				@{ "Flat" = @($urls) }
				@{ "Nested" = @(@{ "Left" = @("http://localhost/l") }, @{ "Right" = @("http://localhost/r") }) }
			) + @(3..10 | ForEach-Object { @{ "Group$_" = @("http://localhost/g$_") } })
		}

		BeforeEach { Mock Write-Host { } }

		It "Should return <Expected> for '<Answer>'" -ForEach @(
			@{ Answer = "1 1.1"; Expected = @("1") }
			@{ Answer = "1.1 1"; Expected = @("1") }
			@{ Answer = "2 2.2"; Expected = @("2.1", "2.2") }
			@{ Answer = "2.2 2"; Expected = @("2.2", "2.1") }
			@{ Answer = "1.1 1.10"; Expected = @("1.1", "1.10") }
			@{ Answer = "1 10"; Expected = @("1", "10") }
		) {
			$script:Typed = $Answer
			Mock Custom-ReadHost { $script:Typed }

			@(Resolve-Selection -GroupsConfig $OverlapGroups -AllowMultipleSelections).Path | Should -Be $Expected
		}
	}

	Context "When the menu is driven by keys" {
		BeforeEach {
			Mock Write-Host { }
			Mock Custom-ReadHost { throw "typed prompt used" }
			Mock Test-MenuKeyInput { $true }
		}

		It "Should return the options of the picked rows" {
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(0, 2); Text = "" } }

			Resolve-Selection -OptionList @("Alpha", "Beta", "Gamma") -AllowMultipleSelections | Should -Be @("Alpha", "Gamma")
		}

		It "Should return the picked group entry when another group holds the same name" {
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(1); Text = "" } }
			$groups = @(
				@{ "First" = @(@{ Name = "Same"; Url = "http://localhost/1" }) }
				@{ "Second" = @(@{ Name = "Same"; Url = "http://localhost/2" }) }
			)

			(Resolve-Selection -GroupsConfig $groups).PathNames | Should -Be @("First", "Same")
		}

		It "Should start on No for a confirmation" {
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(1); Text = "" } }

			Resolve-Selection -ConfirmationMessage "Are you sure?" | Should -Be "No"

			Should -Invoke Read-MenuSelection -Times 1 -Exactly -ParameterFilter { $DefaultRow -eq 1 -and $ForegroundColor -eq "Red" }
		}

		It "Should start without a highlight when there is no default" {
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(); Text = "" } }

			Resolve-Selection -OptionList @("Alpha", "Beta") -AllowEmptyPromptResponse | Should -BeNullOrEmpty

			Should -Invoke Read-MenuSelection -Times 1 -Exactly -ParameterFilter { $DefaultRow -eq -1 -and -not $Multiple }
		}

		It "Should ask again, away from the list, after an invalid answer" {
			$script:Replies = [System.Collections.Generic.Queue[string]]::new([string[]]@("9", "2"))
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(); Text = $script:Replies.Dequeue() } }

			Resolve-Selection -OptionList @("Alpha", "Beta") | Should -Be "Beta"

			Should -Invoke Read-MenuSelection -Times 1 -Exactly -ParameterFilter { -not $Detached }
			Should -Invoke Read-MenuSelection -Times 1 -Exactly -ParameterFilter { $Detached }
		}

		It "Should print <Printed> of 20 options with MenuPageSize <Setting>, but hand over all of them" -ForEach @(
			@{ Setting = $null; Printed = 15; PageSize = 15 }
			@{ Setting = 5; Printed = 5; PageSize = 5 }
			@{ Setting = 20; Printed = 20; PageSize = 20 }
			@{ Setting = 0; Printed = 20; PageSize = [int]::MaxValue }
			@{ Setting = -3; Printed = 15; PageSize = 15 }
			@{ Setting = "many"; Printed = 15; PageSize = 15 }
		) {
			$script:Setting = $Setting
			$script:ExpectedSize = $PageSize
			$script:Drawn = [System.Collections.Generic.List[string]]::new()
			Mock Get-ConfigSetting { if ($null -eq $script:Setting) { $Default } else { $script:Setting } }
			Mock Write-Host { $script:Drawn.Add(("$Object" -replace '\e\[[0-9;]*m')) }
			Mock Read-MenuSelection { [PSCustomObject]@{ Rows = @(19); Text = "" } }

			Resolve-Selection -OptionList @(1..20 | ForEach-Object { "Option $_" }) | Should -Be "Option 20"

			@($script:Drawn | Where-Object { $_ -match '^ \[\d+\]' }).Count | Should -Be $Printed
			@($script:Drawn | Where-Object { $_ -match "^ \.\.\. $(20 - $Printed) more$" }).Count | Should -Be ([int]($Printed -lt 20))
			Should -Invoke Read-MenuSelection -Times 1 -Exactly -ParameterFilter { $Option.Count -eq 20 -and $PageSize -eq $script:ExpectedSize }
		}

		It "Should print <Printed> and open <Open> with MenuOpenLevels <Setting>" -ForEach @(
			@{ Setting = $null; Printed = " + [1] Web (3)", "   [2] Mail"; Open = @() }
			@{ Setting = 2; Printed = " - [1] Web", "     [1.1] Home", "   + [1.2] Docs (1)", "   [2] Mail"; Open = @(0) }
			@{ Setting = 0; Printed = " - [1] Web", "     [1.1] Home", "   - [1.2] Docs", "       [1.2.1] Guide", "   [2] Mail"; Open = @(0, 2) }
			@{ Setting = -1; Printed = " + [1] Web (3)", "   [2] Mail"; Open = @() }
			@{ Setting = "all"; Printed = " + [1] Web (3)", "   [2] Mail"; Open = @() }
		) {
			$script:Setting = $Setting
			$script:Drawn = [System.Collections.Generic.List[string]]::new()
			Mock Get-ConfigSetting { $Default }
			Mock Get-ConfigSetting { $script:Setting } -ParameterFilter { $Path -eq 'MenuOpenLevels' -and $null -ne $script:Setting }
			Mock Write-Host { $script:Drawn.Add(("$Object" -replace '\e\[[0-9;]*m')) }
			Mock Read-MenuSelection { $script:Handed = @($Open); [PSCustomObject]@{ Rows = @(3); Text = "" } }
			$groups = @(
				@{ "Web" = @(@{ Name = "Home"; Url = "http://localhost/1" }, @{ "Docs" = @(@{ Name = "Guide"; Url = "http://localhost/2" }) }) }
				@{ "Mail" = @("http://localhost/3") }
			)

			(Resolve-Selection -GroupsConfig $groups).Path | Should -Be "1.2.1"

			@($script:Drawn | Where-Object { $_ -match '\[\d' }) | Should -Be $Printed
			$script:Handed | Should -Be $Open
		}

		It "Should prompt for text when the options are hidden" {
			Mock Read-MenuSelection { }
			Mock Custom-ReadHost { "" }

			Resolve-Selection -HideSelection -AllowEmptyPromptResponse | Should -BeNullOrEmpty

			Should -Invoke Read-MenuSelection -Times 0
			Should -Invoke Custom-ReadHost -Times 1 -Exactly
		}
	}
}
