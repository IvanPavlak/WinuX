#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Expand-PublishName.ps1"
	. "$FunctionsPath\Resolve-PublishPackageLayout.ps1"
}

Describe "Resolve-PublishPackageLayout" {
	BeforeEach {
		$script:Settings = @{
			OutputRoot    = "{Desktop}"
			PackageFolder = "{Profile}-package"
			Archive       = $true
			ApiName       = "{Profile}-api"
			UiName        = "{Profile}-ui"
			ZipRoot       = "{Profile}-{Part}"
			NameTransform = "None"
		}
		$script:Tokens = @{ Desktop = "C:\MyDesktop" }
		$script:Common = @{ Profile = "my-client-test"; Project = "MyProject"; Date = "2026_01_31"; PathTokens = $script:Tokens }
	}

	Context "Default package layout" {
		It "Should put both zips into <Profile>-package under OutputRoot" {
			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common

			$layout.OutputRoot | Should -Be "C:\MyDesktop"
			$layout.PackageFolder | Should -Be "C:\MyDesktop\my-client-test-package"
			$layout.Api.Kind | Should -Be "Zip"
			$layout.Api.Path | Should -Be "C:\MyDesktop\my-client-test-package\my-client-test-api.zip"
			$layout.Api.Leaf | Should -Be "my-client-test-api.zip"
			$layout.Ui.Path | Should -Be "C:\MyDesktop\my-client-test-package\my-client-test-ui.zip"
		}

		It "Should expand {Part} in ZipRoot per part, in lower case" {
			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common

			$layout.Api.ZipRoot | Should -Be "my-client-test-api"
			$layout.Ui.ZipRoot | Should -Be "my-client-test-ui"
		}

		It "Should apply NameTransform to the names" {
			$script:Settings.NameTransform = "Kebab"
			$common = $script:Common.Clone()
			$common.Profile = "My Client Test"

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All @common

			$layout.PackageFolder | Should -Be "C:\MyDesktop\my-client-test-package"
			$layout.Api.Leaf | Should -Be "my-client-test-api.zip"
		}

		It "Should expand {Project} and {Date}" {
			$script:Settings.PackageFolder = "{Project}_{Profile}_{Date}"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part Api @script:Common).PackageFolder |
				Should -Be "C:\MyDesktop\MyProject_my-client-test_2026_01_31"
		}

		It "Should expand {Environment} in the names, untouched by NameTransform" {
			$script:Settings.PackageFolder = "{Environment}-package"
			$script:Settings.ApiName = "{Environment}-api"
			$script:Settings.UiName = "{Environment}-ui"
			$script:Settings.NameTransform = "Kebab"
			$script:Common.Profile = "My Client Test Site"

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All -Environment "my-client-site-test" @script:Common

			$layout.PackageFolder | Should -Be "C:\MyDesktop\my-client-site-test-package"
			$layout.Api.Leaf | Should -Be "my-client-site-test-api.zip"
			$layout.Ui.Leaf | Should -Be "my-client-site-test-ui.zip"
		}

		It "Should use the profile name for {Environment} when no environment is given" {
			$script:Settings.ApiName = "{Environment}-api"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common).Api.Leaf | Should -Be "my-client-test-api.zip"
		}

		It "Should throw on an unknown token" {
			$script:Settings.PackageFolder = "{Nope}-package"

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should throw when OutputRoot uses a path token this machine does not define" {
			$script:Settings.OutputRoot = "{Dev}\Packages"

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}
	}

	Context "The {Version} token" {
		BeforeEach {
			$script:Settings.ApiName = "{Profile}-api-{Version}"
			$script:Settings.UiName = "{Profile}-ui-{Version}"
		}

		It "Should name each part with its own version" {
			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All -ApiVersion "1.4.0" -UiVersion "0.9.2" @script:Common

			$layout.Api.Leaf | Should -Be "my-client-test-api-1.4.0.zip"
			$layout.Ui.Leaf | Should -Be "my-client-test-ui-0.9.2.zip"
		}

		It "Should use the API version in PackageFolder, and the UI version when there is no API version" {
			$script:Settings.PackageFolder = "{Profile}-{Version}"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All -ApiVersion "1.4.0" -UiVersion "0.9.2" @script:Common).PackageFolder |
				Should -Be "C:\MyDesktop\my-client-test-1.4.0"
			(Resolve-PublishPackageLayout -Settings $script:Settings -Part Ui -UiVersion "0.9.2" @script:Common).PackageFolder |
				Should -Be "C:\MyDesktop\my-client-test-0.9.2"
		}

		It "Should throw when PackageFolder uses {Version} and no version is known" {
			$script:Settings.PackageFolder = "{Profile}-{Version}"

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw "*{Version}*"
		}

		It "Should give an Unknown target to a part without a version, never the other part's" {
			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part Api -ApiVersion "1.4.0" @script:Common

			$layout.Api.Leaf | Should -Be "my-client-test-api-1.4.0.zip"
			$layout.Ui.Kind | Should -Be "Unknown"
			$layout.Ui.Path | Should -BeNullOrEmpty
			$layout.Ui.Leaf | Should -BeNullOrEmpty
		}

		It "Should not refuse an All run over colliding names when one part is Unknown" {
			$script:Settings.ApiName = "{Profile}-{Version}"
			$script:Settings.UiName = "{Profile}-{Version}"

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All -ApiVersion "1.4.0" @script:Common

			$layout.Ui.Kind | Should -Be "Unknown"
		}

		It "Should ignore {Version} in ZipRoot while the layout is Flat" {
			$script:Settings.ApiName = "{Profile}-api"
			$script:Settings.UiName = "{Profile}-ui"
			$script:Settings.ZipRoot = "{Profile}-{Part}-{Version}"
			$script:Settings.ZipLayout = "Flat"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common).Api.Kind | Should -Be "Zip"
		}

		It "Should need the version for ZipRoot when the layout is Wrapped" {
			$script:Settings.ApiName = "{Profile}-api"
			$script:Settings.UiName = "{Profile}-ui"
			$script:Settings.ZipRoot = "{Profile}-{Part}-{Version}"
			$script:Settings.ZipLayout = "Wrapped"

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All -ApiVersion "1.4.0" @script:Common

			$layout.Api.ZipRoot | Should -Be "my-client-test-api-1.4.0"
			$layout.Ui.Kind | Should -Be "Unknown"
		}

		It "Should leave names without {Version} alone when no version is known" {
			$script:Settings.ApiName = "{Profile}-api"
			$script:Settings.UiName = "{Profile}-ui"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common).Ui.Leaf | Should -Be "my-client-test-ui.zip"
		}
	}

	Context "Archive and empty names" {
		It "Should give Folder targets without an extension when Archive is off" {
			$script:Settings.Archive = $false

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common

			$layout.Api.Kind | Should -Be "Folder"
			$layout.Api.Path | Should -Be "C:\MyDesktop\my-client-test-package\my-client-test-api"
			$layout.Ui.Leaf | Should -Be "my-client-test-ui"
		}

		It "Should give a Root target for an empty name" {
			$script:Settings.Archive = $false
			$script:Settings.PackageFolder = "{Project}_{Profile}_{Date}"
			$script:Settings.ApiName = ""

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part Api @script:Common

			$layout.Api.Kind | Should -Be "Root"
			$layout.Api.Path | Should -Be $layout.PackageFolder
			$layout.Api.Leaf | Should -BeNullOrEmpty
		}

		It "Should refuse an All run with both names empty" {
			$script:Settings.ApiName = ""
			$script:Settings.UiName = ""

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should allow a single-part run with both names empty" {
			$script:Settings.ApiName = ""
			$script:Settings.UiName = ""

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part Api @script:Common } | Should -Not -Throw
		}

		It "Should refuse an All run whose two names collide" {
			$script:Settings.ApiName = "{Profile}"
			$script:Settings.UiName = "{Profile}"

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should refuse an All run whose names collide only after NameTransform" {
			$script:Settings.NameTransform = "Lower"
			$script:Settings.ApiName = "{Profile}-out"
			$script:Settings.UiName = "my-client-test-out"
			$common = $script:Common.Clone()
			$common.Profile = "MY-CLIENT-TEST"

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @common } | Should -Throw
		}

		It "Should allow an All run with one empty name and one folder name" {
			$script:Settings.Archive = $false
			$script:Settings.ApiName = ""

			$layout = Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common

			$layout.Api.Kind | Should -Be "Root"
			$layout.Ui.Kind | Should -Be "Folder"
		}
	}

	Context "PackageFolder guard" {
		It "Should refuse an empty PackageFolder" {
			$script:Settings.PackageFolder = ""

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should refuse PackageFolder <Folder>, which would be OutputRoot or outside it" -ForEach @(
			@{ Folder = "." }
			@{ Folder = ".\" }
			@{ Folder = ".." }
			@{ Folder = "..\Elsewhere" }
			@{ Folder = "sub\..\.." }
			@{ Folder = "C:\Elsewhere" }
			@{ Folder = "{Desktop}" }
		) {
			$script:Settings.PackageFolder = $Folder

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should refuse the part name <Name>, which is a path and could leave the package folder" -ForEach @(
			@{ Name = "..\other" }
			@{ Name = "sub\{Profile}-api" }
			@{ Name = "sub/{Profile}-api" }
			@{ Name = "C:\Elsewhere" }
			@{ Name = ".." }
		) {
			$script:Settings.ApiName = $Name
			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part Api @script:Common } | Should -Throw "*ApiName*one file or folder name*"

			$script:Settings.ApiName = "{Profile}-api"
			$script:Settings.UiName = $Name
			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part Api @script:Common } | Should -Throw "*UiName*one file or folder name*"
		}

		It "Should refuse an empty OutputRoot" {
			$script:Settings.OutputRoot = ""

			{ Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common } | Should -Throw
		}

		It "Should accept a nested PackageFolder inside OutputRoot" {
			$script:Settings.PackageFolder = "Packages\{Profile}"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common).PackageFolder |
				Should -Be "C:\MyDesktop\Packages\my-client-test"
		}

		It "Should accept a drive root as OutputRoot" {
			$script:Settings.OutputRoot = "C:\"

			(Resolve-PublishPackageLayout -Settings $script:Settings -Part All @script:Common).PackageFolder |
				Should -Be "C:\my-client-test-package"
		}
	}
}
