#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Get-OrderedEntry.ps1"
	. "$FunctionsPath\Get-PublishProjectSettings.ps1"
}

Describe "Get-PublishProjectSettings" {
	Context "Built-in defaults" {
		It "Should return the built-in defaults when the configuration has no PublishProject section" {
			$settings = Get-PublishProjectSettings -Project "MyProject" -Configuration @{}

			$settings.OutputRoot | Should -Be "{Desktop}"
			$settings.PackageFolder | Should -Be "{Profile}-package"
			$settings.Archive | Should -BeTrue
			$settings.ApiName | Should -Be "{Profile}-api"
			$settings.UiName | Should -Be "{Profile}-ui"
			$settings.ZipLayout | Should -Be "Flat"
			$settings.NameTransform | Should -Be "None"
			$settings.UiBuild | Should -Be "npm run build -- --mode {Profile}"
			$settings.ApiKeep | Should -Be @("appsettings.json", "appsettings.{Environment}.json")
			@($settings.UiRequire).Count | Should -Be 0
			$settings.ContainsKey("Forbidden") | Should -BeFalse
			$settings.BasePath | Should -BeNullOrEmpty
		}

		It "Should return the built-in defaults when the configuration is null" {
			$settings = Get-PublishProjectSettings -Project "MyProject" -Configuration $null

			$settings.UiOutput | Should -Be "dist"
			$settings.Configured | Should -BeFalse
		}

		It "Should mark the defaults as not explicitly setting UiBuild" {
			$settings = Get-PublishProjectSettings -Configuration @{}

			$settings.UiBuildExplicit | Should -BeFalse
			$settings.DefaultUiBuild | Should -Be "npm run build -- --mode {Profile}"
		}
	}

	Context "Layering" {
		It "Should let PublishProject.Defaults override the built-in defaults" {
			$configuration = @{ PublishProject = @{ Defaults = @{ UiOutput = "build"; ZipLayout = "Wrapped" } } }

			$settings = Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration

			$settings.UiOutput | Should -Be "build"
			$settings.ZipLayout | Should -Be "Wrapped"
			$settings.ApiName | Should -Be "{Profile}-api"
		}

		It "Should let the project entry override PublishProject.Defaults key by key" {
			$configuration = @{
				PublishProject = @{
					Defaults = @{ UiOutput = "build"; ApiMarker = "app.config" }
					Projects = @(
						@{ MyOtherApp = @{ UiOutput = "other" } }
						@{ MyProject = @{ UiOutput = "www" } }
					)
				}
			}

			$settings = Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration

			$settings.UiOutput | Should -Be "www"
			$settings.ApiMarker | Should -Be "app.config"
			$settings.Configured | Should -BeTrue
		}

		It "Should accept the legacy plain hashtable Projects shape" {
			$configuration = @{ PublishProject = @{ Projects = @{ MyProject = @{ UiOutput = "www" } } } }

			(Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration).UiOutput | Should -Be "www"
		}

		It "Should ignore the project entries when no project is named" {
			$configuration = @{ PublishProject = @{ Projects = @(@{ MyProject = @{ UiOutput = "www" } }) } }

			$settings = Get-PublishProjectSettings -Project "" -Configuration $configuration

			$settings.UiOutput | Should -Be "dist"
			$settings.Configured | Should -BeFalse
		}

		It "Should mark an empty project entry as configured" {
			$configuration = @{ PublishProject = @{ Projects = @(@{ MyProject = @{} }) } }

			$settings = Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration

			$settings.Configured | Should -BeTrue
			$settings.UiBuildExplicit | Should -BeFalse
		}

		It "Should flag a project-level UiBuild as explicit and keep the defaults' UiBuild as DefaultUiBuild" {
			$configuration = @{
				PublishProject = @{
					Defaults = @{ UiBuild = "npm run build -- --mode {Profile} --base ./" }
					Projects = @(@{ MyOtherApp = @{ UiBuild = "npm run build:{Profile}" } })
				}
			}

			$settings = Get-PublishProjectSettings -Project "MyOtherApp" -Configuration $configuration

			$settings.UiBuild | Should -Be "npm run build:{Profile}"
			$settings.UiBuildExplicit | Should -BeTrue
			$settings.DefaultUiBuild | Should -Be "npm run build -- --mode {Profile} --base ./"
		}

		It "Should not flag a UiBuild set only in Defaults as explicit" {
			$configuration = @{ PublishProject = @{ Defaults = @{ UiBuild = "npm run build:{Profile}" }; Projects = @(@{ MyProject = @{} }) } }

			(Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration).UiBuildExplicit | Should -BeFalse
		}

		It "Should carry the project's BasePath" {
			$configuration = @{ PublishProject = @{ Projects = @(@{ MyProject = @{ BasePath = "Projects.MyOrg.MyProject" } }) } }

			(Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration).BasePath | Should -Be "Projects.MyOrg.MyProject"
		}
	}

	Context "Normalization and validation" {
		It "Should turn a single-string list key into an array" {
			$configuration = @{ PublishProject = @{ Defaults = @{ UiExclude = "e2e"; UiRequire = "env\.env.{Profile}.local" } } }

			$settings = Get-PublishProjectSettings -Configuration $configuration

			@($settings.UiExclude).Count | Should -Be 1
			$settings.UiExclude[0] | Should -Be "e2e"
			@($settings.UiRequire).Count | Should -Be 1
			$settings.UiRequire[0] | Should -Be "env\.env.{Profile}.local"
		}

		It "Should drop blank entries from list keys" {
			$configuration = @{ PublishProject = @{ Defaults = @{ ApiKeep = @("appsettings.json", "", " ") } } }

			$settings = Get-PublishProjectSettings -Configuration $configuration

			$settings.ApiKeep | Should -Be @("appsettings.json")
		}

		It "Should throw on an unknown ZipLayout" {
			$configuration = @{ PublishProject = @{ Defaults = @{ ZipLayout = "Nested" } } }

			{ Get-PublishProjectSettings -Configuration $configuration } | Should -Throw
		}

		It "Should throw on an unknown NameTransform" {
			$configuration = @{ PublishProject = @{ Projects = @(@{ MyProject = @{ NameTransform = "Upper" } }) } }

			{ Get-PublishProjectSettings -Project "MyProject" -Configuration $configuration } | Should -Throw
		}

		It "Should throw on a non-boolean Archive" {
			$configuration = @{ PublishProject = @{ Defaults = @{ Archive = "yes" } } }

			{ Get-PublishProjectSettings -Configuration $configuration } | Should -Throw
		}

		It "Should accept Archive = `$false" {
			$configuration = @{ PublishProject = @{ Defaults = @{ Archive = $false } } }

			(Get-PublishProjectSettings -Configuration $configuration).Archive | Should -BeFalse
		}
	}
}
