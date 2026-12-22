#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. (Join-Path $ModuleRoot "System\Functions\Resolve-OhMyPoshTheme.ps1")

	$script:OriginalLocalAppData = $env:LOCALAPPDATA
	$script:OriginalConfiguration = $global:Configuration
}

AfterAll {
	$env:LOCALAPPDATA = $script:OriginalLocalAppData
	$global:Configuration = $script:OriginalConfiguration
}

Describe "Resolve-OhMyPoshTheme" {
	BeforeEach {
		$case = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$env:LOCALAPPDATA = Join-Path $case "Local"
		$script:NewTheme = Join-Path $case ".config\oh-my-posh\My[Theme].omp.json"
		$script:OldTheme = Join-Path $env:LOCALAPPDATA "Programs\oh-my-posh\themes\My[Theme].omp.json"
		$global:Configuration = @{ Universal = @{ OhMyPoshThemeFile = $script:NewTheme } }

		function New-Theme([string]$Path) {
			$null = [System.IO.Directory]::CreateDirectory((Split-Path -Parent $Path))
			[System.IO.File]::WriteAllText($Path, "{}")
		}
	}

	It "returns the configured file when it exists, also beside an old copy" {
		New-Theme $script:NewTheme
		New-Theme $script:OldTheme

		Resolve-OhMyPoshTheme | Should -BeExactly $script:NewTheme
	}

	It "returns the old copy of the same name while the configured file is missing" {
		New-Theme $script:OldTheme

		Resolve-OhMyPoshTheme | Should -BeExactly $script:OldTheme
	}

	It "returns the configured file when neither exists" {
		New-Theme (Join-Path (Split-Path -Parent $script:OldTheme) "Other.omp.json")

		Resolve-OhMyPoshTheme | Should -BeExactly $script:NewTheme
	}

	It "returns [<Theme>] as configured, also when the old folder has a file of that name" -ForEach @(
		@{ Theme = "jandedobbeleer" }
		@{ Theme = "https://example.com/themes/My.omp.json" }
	) {
		$global:Configuration.Universal.OhMyPoshThemeFile = $Theme
		New-Theme (Join-Path (Split-Path -Parent $script:OldTheme) ($Theme -split '/')[-1])

		Resolve-OhMyPoshTheme | Should -BeExactly $Theme
	}

	It "returns nothing when no theme is configured" {
		$global:Configuration.Universal.OhMyPoshThemeFile = ""

		Resolve-OhMyPoshTheme | Should -BeNullOrEmpty
	}
}
