#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Register-TerminalIconsLazyImport.ps1"
	. "$ModuleRoot\System\Functions\Invoke-TerminalIconsFirstListing.ps1"

	# Made-up alias names, so the session's real ls / dir / gci are never touched.
	$script:AliasNames = @("winuxtestls", "winuxtestdir")
}

Describe "Register-TerminalIconsLazyImport" {
	BeforeEach {
		$script:previousState = $global:WinuXTerminalIconsLazy
		$global:WinuXTerminalIconsLazy = $null
		Set-Alias -Name winuxtestls -Value Get-ChildItem -Scope Global -Force
		Set-Alias -Name winuxtestdir -Value Get-ChildItem -Scope Global -Option AllScope -Force

		Mock Get-Module { $null } -ParameterFilter { $Name -eq "Terminal-Icons" }
		Mock Write-LogDebug { }
	}

	AfterEach {
		foreach ($name in $script:AliasNames) {
			Remove-Item -LiteralPath "Alias:\$name" -Force -ErrorAction SilentlyContinue
		}
		$global:WinuXTerminalIconsLazy = $script:previousState
	}

	It "points every given alias at the stand-in" {
		Register-TerminalIconsLazyImport -AliasName $script:AliasNames

		(Get-Alias -Name winuxtestls).Definition | Should -Be "Invoke-TerminalIconsFirstListing"
		(Get-Alias -Name winuxtestdir).Definition | Should -Be "Invoke-TerminalIconsFirstListing"
	}

	It "keeps each alias's options" {
		Register-TerminalIconsLazyImport -AliasName $script:AliasNames

		(Get-Alias -Name winuxtestdir).Options | Should -Match "AllScope"
	}

	It "saves each alias's definition, options and the files to dot-source for the stand-in" {
		Register-TerminalIconsLazyImport -AliasName $script:AliasNames -ImportFile "C:\MyRepo\Import-TerminalIcons.ps1"

		$global:WinuXTerminalIconsLazy.ImportFile | Should -Be @("C:\MyRepo\Import-TerminalIcons.ps1")
		$saved = $global:WinuXTerminalIconsLazy.Aliases | Where-Object Name -eq "winuxtestdir"
		$saved.Definition | Should -Be "Get-ChildItem"
		$saved.Options | Should -Match "AllScope"
	}

	It "skips an alias that does not exist" {
		Register-TerminalIconsLazyImport -AliasName @("winuxtestls", "winuxtestmissing")

		@($global:WinuXTerminalIconsLazy.Aliases).Count | Should -Be 1
		Get-Alias -Name winuxtestmissing -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
	}

	It "saves an alias already pointing at the stand-in as Get-ChildItem (profile reloaded before the first listing)" {
		Set-Alias -Name winuxtestls -Value Invoke-TerminalIconsFirstListing -Scope Global -Force

		Register-TerminalIconsLazyImport -AliasName @("winuxtestls")

		$global:WinuXTerminalIconsLazy.Aliases[0].Definition | Should -Be "Get-ChildItem"
	}

	It "registers nothing when Terminal-Icons is already imported" {
		Mock Get-Module { [pscustomobject]@{ Name = "Terminal-Icons" } } -ParameterFilter { $Name -eq "Terminal-Icons" }

		Register-TerminalIconsLazyImport -AliasName $script:AliasNames

		(Get-Alias -Name winuxtestls).Definition | Should -Be "Get-ChildItem"
		$global:WinuXTerminalIconsLazy | Should -BeNullOrEmpty
	}
}
