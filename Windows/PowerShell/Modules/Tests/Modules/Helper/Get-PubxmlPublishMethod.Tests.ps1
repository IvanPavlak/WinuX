#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-PubxmlPublishMethod.ps1"
}

Describe "Get-PubxmlPublishMethod" {
	BeforeEach {
		$script:ProjectPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:ProfilesPath = Join-Path $script:ProjectPath "Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $script:ProfilesPath -Force | Out-Null
		$script:ProjectFile = Join-Path $script:ProjectPath "MyProject.Api.csproj"
		Set-Content -Path $script:ProjectFile -Value "<Project />"
	}

	It "Should return the trimmed WebPublishMethod of the profile's pubxml" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Test.pubxml") -Value @'
<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
	<PropertyGroup>
		<WebPublishMethod> FileSystem </WebPublishMethod>
	</PropertyGroup>
</Project>
'@

		Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "My Client Test" | Should -BeExactly "FileSystem"
	}

	It "Should return the method of a profile that deploys" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-prod.pubxml") -Value "<Project><PropertyGroup><WebPublishMethod>MSDeploy</WebPublishMethod></PropertyGroup></Project>"

		Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "my-client-prod" | Should -BeExactly "MSDeploy"
	}

	It "Should return null when the profile sets no WebPublishMethod" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><EnvironmentName>my-client-test</EnvironmentName></PropertyGroup></Project>"

		Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}

	It "Should return null for a missing profile" {
		Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "missing" | Should -BeNullOrEmpty
	}

	It "Should return null for malformed XML" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><WebPublishMethod>x"

		{ Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "my-client-test" } | Should -Not -Throw
		Get-PubxmlPublishMethod -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}
}
