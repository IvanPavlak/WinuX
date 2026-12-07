#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Test-PublishOutput.ps1"
}

Describe "Test-PublishOutput" {
	BeforeEach {
		$script:Output = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Output -Force | Out-Null
		Set-Content -Path (Join-Path $script:Output "web.config") -Value "<configuration />"
		Set-Content -Path (Join-Path $script:Output "appsettings.json") -Value "{}"
	}

	It "Should pass with the marker present" {
		$check = Test-PublishOutput -Path $script:Output -Marker "web.config"

		$check.Passed | Should -BeTrue
		$check.MarkerFound | Should -BeTrue
		$check.Reason | Should -BeNullOrEmpty
	}

	It "Should fail when the marker is missing and name it in the reason" {
		$check = Test-PublishOutput -Path $script:Output -Marker "index.html"

		$check.Passed | Should -BeFalse
		$check.MarkerFound | Should -BeFalse
		$check.Reason | Should -BeLike "*index.html*"
	}

	It "Should only look for the marker at the top of the output" {
		New-Item -ItemType Directory -Path (Join-Path $script:Output "sub") -Force | Out-Null
		Set-Content -Path (Join-Path $script:Output "sub\index.html") -Value "<html />"

		(Test-PublishOutput -Path $script:Output -Marker "index.html").Passed | Should -BeFalse
	}

	It "Should pass without a marker when none is configured" {
		(Test-PublishOutput -Path $script:Output -Marker "").Passed | Should -BeTrue
	}

	It "Should not judge the other files of the output" {
		Set-Content -Path (Join-Path $script:Output "appsettings.my-client-test.local.json") -Value "{}"

		(Test-PublishOutput -Path $script:Output -Marker "web.config").Passed | Should -BeTrue
	}

	It "Should fail for a missing folder" {
		$check = Test-PublishOutput -Path (Join-Path $script:Output "missing") -Marker "web.config"

		$check.Passed | Should -BeFalse
		$check.MarkerFound | Should -BeFalse
	}
}
