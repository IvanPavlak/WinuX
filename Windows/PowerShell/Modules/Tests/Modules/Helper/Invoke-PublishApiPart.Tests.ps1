#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Expand-PublishName.ps1"
	. "$FunctionsPath\Get-PubxmlEnvironmentName.ps1"
	. "$FunctionsPath\Get-PubxmlPublishMethod.ps1"
	. "$FunctionsPath\Get-PubxmlBuildConfiguration.ps1"
	. "$FunctionsPath\Remove-PrunedAppSettings.ps1"
	. "$FunctionsPath\Test-PublishOutput.ps1"
	. "$FunctionsPath\Invoke-DotnetPublishCommand.ps1"
	. "$FunctionsPath\Invoke-PublishApiPart.ps1"
}

Describe "Invoke-PublishApiPart" {
	BeforeEach {
		Mock Write-LogStep { }
		Mock Write-LogList { }

		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$projectPath = Join-Path $script:Work "MyProject.Api"
		$script:ProfilesPath = Join-Path $projectPath "Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $script:ProfilesPath -Force | Out-Null
		$projectFile = Join-Path $projectPath "MyProject.Api.csproj"
		Set-Content -Path $projectFile -Value "<Project />"
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project />"

		$script:ApiProject = [pscustomobject]@{ Name = "MyProject.Api"; ProjectFile = $projectFile; Path = $projectPath; Profiles = @("my-client-test") }
		$script:Staging = Join-Path $script:Work "staging\1\api"
		$script:Settings = @{
			ApiKeep   = @("appsettings.json", "appsettings.{Environment}.json")
			ApiPrune  = @("appsettings*.json")
			ApiMarker = "web.config"
		}
		$script:Steps = [ordered]@{ InstallDependencies = $true; PruneAppSettings = $true; VerifyMarkers = $true; OpenFolder = $false }

		# What the mocked dotnet publish writes into -OutputPath.
		$script:Published = @("web.config", "MyProject.Api.dll", "appsettings.json", "appsettings.my-client-test.json", "appsettings.Development.json", "appsettings.my-client-test.local.json")
		Mock Invoke-DotnetPublishCommand {
			foreach ($name in $script:Published) {
				Set-Content -LiteralPath (Join-Path $OutputPath $name) -Value "x"
			}
			return 0
		}

		$script:Common = @{ ApiProject = $script:ApiProject; Settings = $script:Settings; Steps = $script:Steps; StagingPath = $script:Staging; Project = "MyProject"; Date = "2026_01_31" }
	}

	It "Should publish into the staging folder and return it" {
		$result = Invoke-PublishApiPart -Profile "my-client-test" @script:Common

		$result.Success | Should -BeTrue
		$result.Path | Should -Be $script:Staging
		Should -Invoke Invoke-DotnetPublishCommand -Times 1 -Exactly -ParameterFilter {
			$ProjectFile -eq $script:ApiProject.ProjectFile -and $Profile -eq "my-client-test" -and $OutputPath -eq $script:Staging -and $Configuration -eq "Release"
		}
	}

	It "Should build the configuration the profile names" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><LastUsedBuildConfiguration>Staging</LastUsedBuildConfiguration></PropertyGroup></Project>"

		$result = Invoke-PublishApiPart -Profile "my-client-test" @script:Common

		$result.Success | Should -BeTrue
		Should -Invoke Invoke-DotnetPublishCommand -Times 1 -Exactly -ParameterFilter { $Configuration -eq "Staging" }
	}

	It "Should keep appsettings.json and appsettings.<Profile>.json only when the pubxml names no environment" {
		$null = Invoke-PublishApiPart -Profile "my-client-test" @script:Common

		@(Get-ChildItem -Path $script:Staging -Filter "appsettings*" | ForEach-Object { $_.Name } | Sort-Object) |
			Should -Be @("appsettings.json", "appsettings.my-client-test.json")
		Join-Path $script:Staging "MyProject.Api.dll" | Should -Exist
	}

	It "Should list each pruned file on its own line" {
		$null = Invoke-PublishApiPart -Profile "my-client-test" @script:Common

		Should -Invoke Write-LogList -Times 1 -Exactly -ParameterFilter {
			@($Items | Sort-Object) -join "|" -eq "appsettings.Development.json|appsettings.my-client-test.local.json"
		}
	}

	It "Should keep the appsettings file of the pubxml EnvironmentName" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Test.pubxml") -Value "<Project><PropertyGroup><EnvironmentName>my-client-test</EnvironmentName></PropertyGroup></Project>"
		$script:Published = @("web.config", "appsettings.json", "appsettings.my-client-test.json", "appsettings.other.json", "appsettings.My Client Test.json")

		$result = Invoke-PublishApiPart -Profile "My Client Test" @script:Common

		$result.Success | Should -BeTrue
		@(Get-ChildItem -Path $script:Staging -Filter "appsettings*" | ForEach-Object { $_.Name } | Sort-Object) |
			Should -Be @("appsettings.json", "appsettings.my-client-test.json")
		Should -Invoke Invoke-DotnetPublishCommand -Times 1 -Exactly -ParameterFilter { $Profile -eq "My Client Test" }
	}

	It "Should fail without pruning when dotnet publish fails" {
		Mock Invoke-DotnetPublishCommand {
			Set-Content -LiteralPath (Join-Path $OutputPath "appsettings.Development.json") -Value "x"
			return 1
		}

		$result = Invoke-PublishApiPart -Profile "my-client-test" @script:Common

		$result.Success | Should -BeFalse
		$result.Path | Should -BeNullOrEmpty
		Join-Path $script:Staging "appsettings.Development.json" | Should -Exist
	}

	It "Should fail when the marker is missing" {
		$script:Published = @("appsettings.json")

		(Invoke-PublishApiPart -Profile "my-client-test" @script:Common).Success | Should -BeFalse
	}

	It "Should keep every published file when pruning is skipped" {
		$script:Steps.PruneAppSettings = $false

		(Invoke-PublishApiPart -Profile "my-client-test" @script:Common).Success | Should -BeTrue
		Join-Path $script:Staging "appsettings.Development.json" | Should -Exist
		Join-Path $script:Staging "appsettings.my-client-test.local.json" | Should -Exist
	}

	It "Should use the -Environment it is given instead of reading the pubxml" {
		$script:Published = @("web.config", "appsettings.json", "appsettings.my-client-test.json", "appsettings.other-environment.json")

		(Invoke-PublishApiPart -Profile "my-client-test" -Environment "other-environment" @script:Common).Success | Should -BeTrue
		Join-Path $script:Staging "appsettings.other-environment.json" | Should -Exist
		Join-Path $script:Staging "appsettings.my-client-test.json" | Should -Not -Exist
	}

	It "Should skip the marker check when VerifyMarkers is off" {
		$script:Steps.PruneAppSettings = $false
		$script:Steps.VerifyMarkers = $false
		$script:Published = @("appsettings.my-client-test.local.json")

		(Invoke-PublishApiPart -Profile "my-client-test" @script:Common).Success | Should -BeTrue
	}

	It "Should fail before publishing on an unknown token" {
		$script:Settings.ApiKeep = @("appsettings.{Nope}.json")

		(Invoke-PublishApiPart -Profile "my-client-test" @script:Common).Success | Should -BeFalse
		Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
	}
}
