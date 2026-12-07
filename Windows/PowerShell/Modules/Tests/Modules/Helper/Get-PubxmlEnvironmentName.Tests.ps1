#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-PubxmlEnvironmentName.ps1"
}

Describe "Get-PubxmlEnvironmentName" {
	BeforeEach {
		$script:ProjectPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:ProfilesPath = Join-Path $script:ProjectPath "Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $script:ProfilesPath -Force | Out-Null
		$script:ProjectFile = Join-Path $script:ProjectPath "MyProject.Api.csproj"
		Set-Content -Path $script:ProjectFile -Value "<Project />"
	}

	It "Should return the trimmed EnvironmentName of the profile's pubxml" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Test.pubxml") -Value @'
<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">
	<PropertyGroup>
		<EnvironmentName> my-client-test </EnvironmentName>
	</PropertyGroup>
</Project>
'@

		Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "My Client Test" | Should -BeExactly "my-client-test"
	}

	It "Should return null when the pubxml does not exist" {
		Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "missing" | Should -BeNullOrEmpty
	}

	It "Should return null when the pubxml has no EnvironmentName" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><PublishUrl>bin</PublishUrl></PropertyGroup></Project>"

		Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}

	It "Should return null when EnvironmentName is empty" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><EnvironmentName>  </EnvironmentName></PropertyGroup></Project>"

		Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}

	It "Should return null for malformed XML" {
		Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><EnvironmentName>x"

		{ Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "my-client-test" } | Should -Not -Throw
		Get-PubxmlEnvironmentName -ProjectFile $script:ProjectFile -Profile "my-client-test" | Should -BeNullOrEmpty
	}
}
