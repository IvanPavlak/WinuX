#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Bootstrap\Functions\ConvertTo-PowerShellDataLiteral.ps1"

	# Writes the value inside a data file and reads it back the way a cache reader does.
	function Get-RoundTrip {
		param([AllowNull()][object]$Value)
		$path = Join-Path $TestDrive ("{0}.psd1" -f [guid]::NewGuid().ToString("N"))
		Set-Content -LiteralPath $path -Value ("@{{Value={0}}}" -f (ConvertTo-PowerShellDataLiteral -InputObject $Value)) -Encoding utf8
		# The comma keeps a one-item list a list on its way out of the helper.
		, (Import-PowerShellDataFile -LiteralPath $path -SkipLimitCheck).Value
	}
}

Describe "ConvertTo-PowerShellDataLiteral" {
	Context "values that read back equal" {
		It "keeps <Case>" -ForEach @(
			@{ Case = 'a plain string'; Value = 'Open-Workspace' }
			@{ Case = 'an empty string'; Value = '' }
			@{ Case = 'a string with a single quote'; Value = "it's" }
			@{ Case = 'a string with typographic quotes'; Value = "say $([char]0x2018)hi$([char]0x2019)" }
			@{ Case = 'a string with a dollar sign and braces'; Value = '{Workspace} costs $5' }
			@{ Case = 'an integer'; Value = 42 }
			@{ Case = 'a negative integer'; Value = -7 }
			@{ Case = 'true'; Value = $true }
			@{ Case = 'false'; Value = $false }
		) {
			$back = Get-RoundTrip -Value $Value

			$back | Should -BeExactly $Value
			$back.GetType() | Should -Be $Value.GetType()
		}

		It "keeps a double, a whole one included, as a double" {
			(Get-RoundTrip -Value 1.5) | Should -Be 1.5
			(Get-RoundTrip -Value 2.0).GetType() | Should -Be ([double])
		}

		It "keeps a large integer as Int64" {
			(Get-RoundTrip -Value ([long]5000000000)) | Should -Be 5000000000
		}

		It "keeps null" {
			Get-RoundTrip -Value $null | Should -BeNullOrEmpty
		}

		It "keeps nested hashtables and lists" {
			$value = @{
				Name    = "MyWorkspace"
				Actions = @(
					@{ Action = "Open-Terminal"; Parameters = @{ Count = 2; Paths = @("C:\MyRepo", "C:\Other") } }
					@{ Action = "Set-WorkspaceWindowLayout"; Parameters = @{} }
				)
				Empty   = @()
				Missing = $null
			}

			$back = Get-RoundTrip -Value $value

			$back.Name | Should -Be "MyWorkspace"
			$back.Actions.Count | Should -Be 2
			$back.Actions[0].Parameters.Paths | Should -Be @("C:\MyRepo", "C:\Other")
			$back.Actions[0].Parameters.Count | Should -Be 2
			$back.Actions[1].Parameters.Count | Should -Be 0
			@($back.Empty).Count | Should -Be 0
			$back.ContainsKey("Missing") | Should -BeTrue
			$back.Missing | Should -BeNullOrEmpty
		}

		It "keeps a one-item list of hashtables a list" {
			$back = Get-RoundTrip -Value @(@{ Action = "Only" })

			$back -is [array] | Should -BeTrue
			$back[0].Action | Should -Be "Only"
		}
	}

	Context "values a data file cannot hold exactly" {
		It "throws for <Case>" -ForEach @(
			@{ Case = 'an ordered dictionary'; Value = [ordered]@{ A = 1 } }
			@{ Case = 'a list whose only item is a list'; Value = @(, @(1, 2)) }
			@{ Case = 'a scriptblock'; Value = { Get-Date } }
			@{ Case = 'a date'; Value = [datetime]::new(2026, 1, 1) }
			@{ Case = 'a custom object'; Value = [pscustomobject]@{ A = 1 } }
			@{ Case = 'a non-string hashtable key'; Value = @{ 1 = 'one' } }
		) {
			{ ConvertTo-PowerShellDataLiteral -InputObject $Value } | Should -Throw
		}

		It "throws for an unsupported value nested deep inside" {
			{ ConvertTo-PowerShellDataLiteral -InputObject @{ A = @(@{ B = [ordered]@{} }, 1) } } | Should -Throw
		}
	}
}
