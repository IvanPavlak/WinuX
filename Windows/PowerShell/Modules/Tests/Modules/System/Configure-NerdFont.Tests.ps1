#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "System\Functions"

	. "$ModuleRoot\Helper\Functions\Get-OrderedNames.ps1"
	. "$ModuleRoot\Helper\Functions\Get-OrderedEntry.ps1"

	. "$FunctionsPath\Configure-NerdFont.ps1"
}

Describe "Configure-NerdFont" {
	BeforeEach {
		$global:Configuration = [PSCustomObject]@{
			NerdFonts       = @( @{ JetBrainsMono = @{ SearchPattern = "JetBrainsMono*"; FolderName = "JetBrainsMonoNerdFont" } } )
			DefaultNerdFont = "JetBrainsMono"
		}

		Mock Test-AdminPrivileges { }
		Mock Resolve-Selection { "JetBrainsMono" }
		Mock Write-Host { }
		Mock Write-LogError { }
	}

	It "returns when requested font is not configured" {
		{ Configure-NerdFont -FontName "MissingFont" } | Should -Not -Throw

		Should -Invoke Resolve-Selection -Times 0
		Should -Invoke Write-LogError -Times 1
	}

	It "hands the groups of the section to the menu" {
		$global:Configuration | Add-Member -NotePropertyName MenuGroups -NotePropertyValue @{ NerdFonts = @(, @{ Work = @(, @{ JetBrainsMono = "JetBrainsMono" }) }) }
		$global:Configuration | Add-Member -NotePropertyName Universal -NotePropertyValue @{ Fonts = "C:\Fonts" }
		# The font is there already, so nothing is installed
		Mock Get-ChildItem { [PSCustomObject]@{ Name = "JetBrainsMono-Regular.ttf" } }
		Mock Get-ItemProperty { [PSCustomObject]@{ "JetBrainsMono Regular (TrueType)" = "JetBrainsMono-Regular.ttf" } }
		Mock Write-LogWarning { }
		Mock Copy-Item { }

		$null = Configure-NerdFont

		Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { @($OptionGroups).Count -eq 1 -and $OptionGroups[0].ContainsKey("Work") }
		Should -Invoke Copy-Item -Times 0 -Exactly
	}
}
