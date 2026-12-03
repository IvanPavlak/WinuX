#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Bootstrap\Functions\Expand-CachedWorkspaceTemplates.ps1"
	. "$ModuleRoot\Bootstrap\Functions\ConvertTo-PowerShellDataLiteral.ps1"
	. "$ModuleRoot\Helper\Functions\Expand-WorkspaceTemplates.ps1"
	. "$ModuleRoot\Helper\Functions\Resolve-WorkspaceTemplate.ps1"
	# Dot-sourced so they exist to Mock whatever the session's imported modules hold.
	. "$ModuleRoot\Logging\Functions\Write-LogError.ps1"
	. "$ModuleRoot\Logging\Functions\Write-LogDebug.ps1"

	# A configuration with one templated workspace, one plain one and one broken templated one.
	function New-TestConfiguration {
		@{
			WorkspaceTemplates = @{
				Project = @{
					Variables = @{ Folder = $null }
					Actions   = @(
						@{ Id = "Code"; Action = "Open-VSCode"; Parameters = @{ Path = "{Folder}" } }
						@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{ Layout = "{Workspace}" } }
					)
				}
			}
			WorkspaceActions   = @(
				@{ Zeta = @{ Template = "Project"; Variables = @{ Folder = "C:\MyRepo" } } }
				@{ Plain = @(@{ Action = "Open-Browser"; Parameters = @{ Url = "https://example.com" } }) }
				@{ Alpha = @{ Template = "Missing" } }
			)
		}
	}
}

Describe "Expand-CachedWorkspaceTemplates" {
	BeforeEach {
		$script:Cache = Join-Path $TestDrive ("{0}\WorkspaceTemplates.psd1" -f [guid]::NewGuid().ToString("N"))
		$script:Source = Join-Path $TestDrive ("{0}.psd1" -f [guid]::NewGuid().ToString("N"))
		Set-Content -LiteralPath $script:Source -Value "@{}"

		Mock Write-LogError { }
		Mock Write-LogDebug { }
	}

	It "expands on a miss and writes the cache" {
		$configuration = New-TestConfiguration

		$summary = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeFalse
		Test-Path -LiteralPath $script:Cache | Should -BeTrue
		$configuration.WorkspaceActions[0].Zeta[0].Parameters.Path | Should -Be "C:\MyRepo"
	}

	It "reads the same values back on a hit, without expanding" {
		$direct = New-TestConfiguration
		$null = Expand-WorkspaceTemplates -Configuration $direct -Quiet
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet
		# Not mocked to prove it is skipped: a mock replaces the function's file, which is part of
		# the cache key. CacheHit is what says the cache was used.
		$configuration = New-TestConfiguration

		$summary = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeTrue
		$summary.Expanded | Should -Be @("Zeta")
		$configuration.WorkspaceActions[0].Zeta[0].Action | Should -Be $direct.WorkspaceActions[0].Zeta[0].Action
		$configuration.WorkspaceActions[0].Zeta[0].Parameters.Path | Should -Be "C:\MyRepo"
		$configuration.WorkspaceActions[0].Zeta[1].Parameters.Layout | Should -Be "Zeta"
		$configuration.WorkspaceActions[1].Plain[0].Parameters.Url | Should -Be "https://example.com"
		@($configuration.WorkspaceTemplateErrors) | Should -Be @($direct.WorkspaceTemplateErrors)
	}

	It "keeps the order of the templated entries and the type Expand-WorkspaceTemplates gives them" {
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet
		$configuration = New-TestConfiguration

		$null = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$configuration.WorkspaceTemplateEntries | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
		@($configuration.WorkspaceTemplateEntries.Keys) | Should -Be @("Zeta", "Alpha")
		$configuration.WorkspaceTemplateEntries.Zeta.Template | Should -Be "Project"
		, $configuration.WorkspaceTemplateErrors | Should -BeOfType [string[]]
	}

	It "reports the expansion errors on a hit unless -Quiet" {
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source

		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*Alpha*" }
	}

	It "expands again when a source file changes" {
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet
		(Get-Item -LiteralPath $script:Source).LastWriteTime = (Get-Date).AddMinutes(-5)

		$summary = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeFalse
	}

	It "expands again when a source file appears that was missing" {
		$missing = Join-Path $TestDrive "not-there-yet.psd1"
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $missing -Quiet
		Set-Content -LiteralPath $missing -Value "@{}"

		$summary = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $missing -Quiet

		$summary.CacheHit | Should -BeFalse
		Remove-Item -LiteralPath $missing -Force
	}

	It "expands and rewrites a torn cache file" {
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet
		Set-Content -LiteralPath $script:Cache -Value "@{ Key = 'half"
		$configuration = New-TestConfiguration

		$summary = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeFalse
		$configuration.WorkspaceActions[0].Zeta[0].Parameters.Path | Should -Be "C:\MyRepo"
		{ Import-PowerShellDataFile -LiteralPath $script:Cache -SkipLimitCheck } | Should -Not -Throw
	}

	It "leaves no temporary file behind" {
		$null = Expand-CachedWorkspaceTemplates -Configuration (New-TestConfiguration) -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		@(Get-ChildItem -LiteralPath (Split-Path $script:Cache) -Filter "*.tmp").Count | Should -Be 0
	}

	It "still expands, and writes no cache, when a value cannot be written to a data file" {
		$configuration = New-TestConfiguration
		$configuration.WorkspaceActions += @{ Odd = @(@{ Action = "Open-Browser"; Parameters = @{ When = [datetime]::new(2026, 1, 1) } }) }

		$summary = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeFalse
		Test-Path -LiteralPath $script:Cache | Should -BeFalse
		$configuration.WorkspaceActions[0].Zeta[0].Parameters.Path | Should -Be "C:\MyRepo"
	}

	It "goes straight to Expand-WorkspaceTemplates for a configuration without WorkspaceActions" {
		$configuration = @{ WorkspaceTemplates = @{} }

		$summary = Expand-CachedWorkspaceTemplates -Configuration $configuration -CacheFile $script:Cache -SourceFile $script:Source -Quiet

		$summary.CacheHit | Should -BeFalse
		Test-Path -LiteralPath $script:Cache | Should -BeFalse
	}
}
