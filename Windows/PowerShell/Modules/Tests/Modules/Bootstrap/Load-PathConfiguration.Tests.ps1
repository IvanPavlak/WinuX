#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Bootstrap\Functions"

	. "$FunctionsPath\Load-PathConfiguration.ps1"
	. "$FunctionsPath\Merge-Hashtable.ps1"

	# Stub dependent functions
	function Expand-Hashtable { param($Source, $DevPath, $UserPath, $MachineTypeName, $RepoRoot) $Source }
	function Expand-ConfigPaths { param($Configuration, $MachineType, $RepoRoot) @{} }
	function Expand-WorkspaceTemplates { param($Configuration, [switch]$Quiet) }
	function Expand-CachedWorkspaceTemplates { param($Configuration, $CacheFile, $SourceFile, [switch]$Quiet) }
}

Describe "Load-PathConfiguration" {
	BeforeAll {
		$TestRepoRoot = Join-Path $TestDrive "WinuX"
		$ConfigDir = Join-Path $TestRepoRoot "Windows\PowerShell"
		New-Item -ItemType Directory -Path $ConfigDir -Force | Out-Null

		# Create a minimal Configuration.psd1
		$configContent = @'
@{
    ValidMachineTypes = @("PC", "Laptop", "Work", "Test")
    DefaultMachineType = "Test"
    HostnameToMachineType = @{
        "MY-PC" = "PC"
    }
    BasePaths = @{
        Test = @{
            Dev = "C:\Dev"
            User = "C:\Users\Test"
        }
    }
    Universal = @{
        Desktop = ""
    }
}
'@
		Set-Content -Path (Join-Path $ConfigDir "Configuration.psd1") -Value $configContent
	}

	BeforeEach {
		Mock Write-Host { }
		Mock Write-LogTitle { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Import-Module { }
		Mock Get-ChildItem { @() } -ParameterFilter { $Path -match "Modules$" }
		Remove-Variable -Name Configuration -Scope Global -ErrorAction SilentlyContinue
		Remove-Variable -Name MachineType -Scope Global -ErrorAction SilentlyContinue
		Remove-Variable -Name MachineSpecificPaths -Scope Global -ErrorAction SilentlyContinue
	}

	Context "When config file exists" {
		It "Should return true on successful load" {
			$result = Load-PathConfiguration -RepoRoot $TestRepoRoot

			$result | Should -BeTrue
		}

		It "Should set global Configuration variable" {
			Load-PathConfiguration -RepoRoot $TestRepoRoot

			$global:Configuration | Should -Not -BeNullOrEmpty
			$global:Configuration.ValidMachineTypes | Should -Contain "PC"
		}

		It "Should set MachineType from hostname mapping or default" {
			Load-PathConfiguration -RepoRoot $TestRepoRoot

			$global:MachineType | Should -Not -BeNullOrEmpty
		}
	}

	Context "When config file doesn't exist" {
		It "Should return false" {
			$result = Load-PathConfiguration -RepoRoot (Join-Path $TestDrive "NonExistent")

			$result | Should -BeFalse
		}
	}

	Context "When a local override exists" {
		It "Deep-merges Configuration.local.psd1 over the base config" {
			$localConfig = @'
@{
    DefaultMachineType    = "Machine"
    HostnameToMachineType = @{ "OVERRIDE-PC" = "Machine" }
}
'@
			Set-Content -Path (Join-Path $ConfigDir "Configuration.local.psd1") -Value $localConfig
			try {
				Load-PathConfiguration -RepoRoot $TestRepoRoot -Quiet | Out-Null
				$global:Configuration.DefaultMachineType                 | Should -Be "Machine"
				$global:Configuration.HostnameToMachineType["OVERRIDE-PC"] | Should -Be "Machine"
				# Deep merge keeps base keys, doesn't replace the whole hashtable.
				$global:Configuration.HostnameToMachineType["MY-PC"]     | Should -Be "PC"
			}
			finally {
				Remove-Item -Path (Join-Path $ConfigDir "Configuration.local.psd1") -ErrorAction SilentlyContinue
			}
		}
	}

	Context "Workspace templates" {
		BeforeAll {
			$TemplateRepoRoot = Join-Path $TestDrive "TemplateRepo"
			$TemplateConfigDir = Join-Path $TemplateRepoRoot "Windows\PowerShell"
			New-Item -ItemType Directory -Path $TemplateConfigDir -Force | Out-Null

			$baseContent = @'
@{
    ValidMachineTypes = @("PC", "Laptop", "Work", "Test")
    DefaultMachineType = "Test"
    HostnameToMachineType = @{ "MY-PC" = "PC" }
    BasePaths = @{ Test = @{ Dev = "C:\Dev"; User = "C:\Users\Test" } }
    Universal = @{ Desktop = "" }
    WorkspaceTemplates = @{
        Project = @{
            Variables = @{ Repository = "{Workspace}Repository"; Instances = 1 }
            Actions   = @( @{ Action = "Open-Project"; Parameters = @{ Project = "{Workspace}" } } )
        }
        Server = @{
            Actions = @( @{ Action = "Open-Terminal" } )
        }
    }
    WorkspaceActions = @(
        @{ MyProject = @{ Template = "Project" } }
    )
}
'@
			Set-Content -Path (Join-Path $TemplateConfigDir "Configuration.psd1") -Value $baseContent

			$script:TemplateLocalContent = @'
@{
    WorkspaceTemplates = @{
        Project = @{
            Actions = @( @{ Action = "Open-Rider" } )
        }
        Local = @{
            Actions = @( @{ Action = "Open-Obsidian" } )
        }
    }
}
'@
			$script:TemplateLocalFile = Join-Path $TemplateConfigDir "Configuration.local.psd1"
			Set-Content -Path $script:TemplateLocalFile -Value $script:TemplateLocalContent
		}

		BeforeEach {
			$script:expandCalls = @()
			Mock Expand-WorkspaceTemplates {
				$script:expandCalls += [PSCustomObject]@{
					SameConfiguration = [object]::ReferenceEquals($Configuration, $global:Configuration)
					TemplateNames     = @($Configuration.WorkspaceTemplates.Keys | Sort-Object)
					ProjectActions    = @($Configuration.WorkspaceTemplates.Project.Actions | ForEach-Object { $_.Action })
					Quiet             = [bool]$Quiet
				}
			}
		}

		It "replaces a base template whole with the local template of the same name" {
			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null

			$project = $global:Configuration.WorkspaceTemplates.Project
			@($project.Actions | ForEach-Object { $_.Action }) | Should -Be @('Open-Rider')
			# Not deep-merged: the base template's Variables do not survive under the local Actions.
			$project.ContainsKey('Variables') | Should -BeFalse
		}

		It "keeps the base templates the local file does not name and adds the local-only ones" {
			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null

			@($global:Configuration.WorkspaceTemplates.Keys | Sort-Object) | Should -Be @('Local', 'Project', 'Server')
		}

		It "expands the templates once, on the configuration the local overrides were already merged into" {
			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null

			$script:expandCalls.Count | Should -Be 1
			$script:expandCalls[0].SameConfiguration | Should -BeTrue
			$script:expandCalls[0].TemplateNames | Should -Be @('Local', 'Project', 'Server')
			$script:expandCalls[0].ProjectActions | Should -Be @('Open-Rider')
		}

		It "hands -Quiet on to the expansion" {
			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null
			Load-PathConfiguration -RepoRoot $TemplateRepoRoot | Out-Null

			$script:expandCalls.Count | Should -Be 2
			$script:expandCalls[0].Quiet | Should -BeTrue
			$script:expandCalls[1].Quiet | Should -BeFalse
		}

		It "still loads when the expansion throws, and warns unless quiet" {
			Mock Expand-WorkspaceTemplates { throw 'expansion failed' }

			Load-PathConfiguration -RepoRoot $TemplateRepoRoot | Should -BeTrue
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*expansion failed*' }
		}

		It "expands through the cache, keyed on both configuration files, when -WorkspaceTemplateCache is given" {
			$script:cachedCalls = @()
			Mock Expand-CachedWorkspaceTemplates {
				$script:cachedCalls += [PSCustomObject]@{
					SameConfiguration = [object]::ReferenceEquals($Configuration, $global:Configuration)
					CacheFile         = $CacheFile
					SourceFile        = @($SourceFile)
					Quiet             = [bool]$Quiet
				}
			}

			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -WorkspaceTemplateCache "C:\MyCache\WorkspaceTemplates.psd1" -Quiet | Out-Null

			$script:expandCalls.Count | Should -Be 0
			$script:cachedCalls.Count | Should -Be 1
			$script:cachedCalls[0].SameConfiguration | Should -BeTrue
			$script:cachedCalls[0].CacheFile | Should -Be "C:\MyCache\WorkspaceTemplates.psd1"
			$script:cachedCalls[0].SourceFile | Should -Be @(
				(Join-Path $TemplateRepoRoot "Windows\PowerShell\Configuration.psd1")
				(Join-Path $TemplateRepoRoot "Windows\PowerShell\Configuration.local.psd1")
			)
			$script:cachedCalls[0].Quiet | Should -BeTrue
		}

		It "expands directly, never through the cache, without -WorkspaceTemplateCache" {
			Mock Expand-CachedWorkspaceTemplates { throw "the cache was used without being asked for" }

			Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null

			$script:expandCalls.Count | Should -Be 1
		}

		It "expands the base templates as they are without a local file" {
			Remove-Item -Path $script:TemplateLocalFile
			try {
				Load-PathConfiguration -RepoRoot $TemplateRepoRoot -Quiet | Out-Null

				$script:expandCalls.Count | Should -Be 1
				$script:expandCalls[0].ProjectActions | Should -Be @('Open-Project')
				$global:Configuration.WorkspaceTemplates.Project.ContainsKey('Variables') | Should -BeTrue
			}
			finally {
				Set-Content -Path $script:TemplateLocalFile -Value $script:TemplateLocalContent
			}
		}
	}

	Context "When Quiet mode is used" {
		It "Should suppress output" {
			Load-PathConfiguration -RepoRoot $TestRepoRoot -Quiet

			# Should not invoke any visible logging for loading messages
			# (function logs only when -not $Quiet)
			Should -Invoke Write-LogTitle -Times 0
			Should -Invoke Write-LogSuccess -Times 0
		}
	}

	AfterAll {
		Remove-Variable -Name Configuration -Scope Global -ErrorAction SilentlyContinue
		Remove-Variable -Name MachineType -Scope Global -ErrorAction SilentlyContinue
		Remove-Variable -Name MachineSpecificPaths -Scope Global -ErrorAction SilentlyContinue
	}
}
