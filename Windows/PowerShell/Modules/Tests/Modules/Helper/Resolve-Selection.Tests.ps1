#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\ProcessGroupRecursive.ps1"
	. "$FunctionsPath\Resolve-Selection.ps1"

	# Stub Custom-ReadHost for interactive prompts
	function Custom-ReadHost { param($Prompt, [string]$ForegroundColor, [switch]$AddNewLine) "" }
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
}
