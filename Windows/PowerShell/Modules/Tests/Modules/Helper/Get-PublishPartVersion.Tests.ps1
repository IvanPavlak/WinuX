#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-PublishPartVersion.ps1"
}

Describe "Get-PublishPartVersion" {
	BeforeEach {
		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Work -Force | Out-Null
		$script:Csproj = Join-Path $script:Work "MyProject.Api.csproj"
		$script:PackageJson = Join-Path $script:Work "package.json"
	}

	Context "A project file" {
		It "Should return the <Version> of a PropertyGroup" {
			Set-Content -LiteralPath $script:Csproj -Value '<Project Sdk="Microsoft.NET.Sdk.Web"><PropertyGroup><TargetFramework>net10.0</TargetFramework><Version> 1.4.0 </Version></PropertyGroup></Project>'

			Get-PublishPartVersion -Path $script:Csproj | Should -Be "1.4.0"
		}

		It "Should read a project file that declares the MSBuild namespace" {
			Set-Content -LiteralPath $script:Csproj -Value '<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003"><PropertyGroup><Version>2.0.1</Version></PropertyGroup></Project>'

			Get-PublishPartVersion -Path $script:Csproj | Should -Be "2.0.1"
		}

		It "Should skip an empty <Version> and take the next one" {
			Set-Content -LiteralPath $script:Csproj -Value '<Project><PropertyGroup><Version></Version></PropertyGroup><PropertyGroup><Version>3.1.0</Version></PropertyGroup></Project>'

			Get-PublishPartVersion -Path $script:Csproj | Should -Be "3.1.0"
		}

		It "Should not take the <Version> of a package reference" {
			Set-Content -LiteralPath $script:Csproj -Value '<Project><ItemGroup><PackageReference Include="My.Package"><Version>9.9.9</Version></PackageReference></ItemGroup></Project>'

			Get-PublishPartVersion -Path $script:Csproj | Should -BeNullOrEmpty
		}

		It "Should return nothing for a project without a version" {
			Set-Content -LiteralPath $script:Csproj -Value "<Project />"

			Get-PublishPartVersion -Path $script:Csproj | Should -BeNullOrEmpty
		}

		It "Should return nothing for a file that is not XML" {
			Set-Content -LiteralPath $script:Csproj -Value "not xml <"

			Get-PublishPartVersion -Path $script:Csproj | Should -BeNullOrEmpty
		}
	}

	Context "A package.json" {
		It "Should return its version" {
			Set-Content -LiteralPath $script:PackageJson -Value '{ "name": "my-project-ui", "version": "0.12.3", "scripts": { "build": "vite build" } }'

			Get-PublishPartVersion -Path $script:PackageJson | Should -Be "0.12.3"
		}

		It "Should return nothing without a version" {
			Set-Content -LiteralPath $script:PackageJson -Value '{ "name": "my-project-ui" }'

			Get-PublishPartVersion -Path $script:PackageJson | Should -BeNullOrEmpty
		}

		It "Should return nothing for broken JSON" {
			Set-Content -LiteralPath $script:PackageJson -Value '{ "version": '

			Get-PublishPartVersion -Path $script:PackageJson | Should -BeNullOrEmpty
		}
	}

	Context "No file" {
		It "Should return nothing for a missing file, an empty path or null" {
			Get-PublishPartVersion -Path (Join-Path $script:Work "missing.csproj") | Should -BeNullOrEmpty
			Get-PublishPartVersion -Path "" | Should -BeNullOrEmpty
			Get-PublishPartVersion -Path $null | Should -BeNullOrEmpty
		}
	}
}
