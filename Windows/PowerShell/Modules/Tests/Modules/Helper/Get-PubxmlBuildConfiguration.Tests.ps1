#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-PubxmlBuildConfiguration.ps1"
}

Describe "Get-PubxmlBuildConfiguration" {
	BeforeEach {
		$script:ProjectPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:ProfilesPath = Join-Path $script:ProjectPath "Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $script:ProfilesPath -Force | Out-Null
		$script:ProjectFile = Join-Path $script:ProjectPath "MyProject.Api.csproj"
		Set-Content -Path $script:ProjectFile -Value "<Project />"
	}

	It "Should return the trimmed LastUsedBuildConfiguration of the profile's pubxml" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Test.pubxml") -Value @'
<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
	<PropertyGroup>
		<LastUsedBuildConfiguration> Release </LastUsedBuildConfiguration>
	</PropertyGroup>
</Project>
'@

		Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "My Client Test" | Should -BeExactly "Release"
	}

	It "Should return a configuration of the project's own" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><LastUsedBuildConfiguration>Staging</LastUsedBuildConfiguration></PropertyGroup></Project>"

		Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeExactly "Staging"
	}

	It "Should return null when the profile names no configuration" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><EnvironmentName>my-client-test</EnvironmentName></PropertyGroup></Project>"

		Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}

	It "Should return null for a missing profile" {
		Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "missing" | Should -BeNullOrEmpty
	}

	It "Should return null for malformed XML" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><LastUsedBuildConfiguration>x"

		{ Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "my-client-test" } | Should -Not -Throw
		Get-PubxmlBuildConfiguration -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}
}
