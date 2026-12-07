#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Publish-Project.ps1"
	. "$FunctionsPath\DotnetPublish.ps1"
}

Describe "DotnetPublish" {
	BeforeEach {
		Mock Publish-Project { }
	}

	It "Should run Publish-Project for the API part only" {
		DotnetPublish

		Should -Invoke Publish-Project -Times 1 -Exactly -ParameterFilter { $Part -eq "Api" }
	}

	It "Should pass the project, profiles, steps and PassThru through" {
		DotnetPublish MyProject -Profile "my-client-test", "my-client-prod" -Skip OpenFolder -Include VerifyMarkers -PassThru

		Should -Invoke Publish-Project -Times 1 -Exactly -ParameterFilter {
			$Part -eq "Api" -and
			$Project -eq "MyProject" -and
			($Profile -join ",") -eq "my-client-test,my-client-prod" -and
			$Skip -contains "OpenFolder" -and
			$Include -contains "VerifyMarkers" -and
			$PassThru
		}
	}

	It "Should return what Publish-Project returns" {
		Mock Publish-Project { [pscustomobject]@{ Profile = "my-client-test"; Status = "OK" } }

		(DotnetPublish -Profile "my-client-test" -PassThru).Status | Should -Be "OK"
	}

	It "Should not accept a Part of its own" {
		(Get-Command DotnetPublish).Parameters.ContainsKey("Part") | Should -BeFalse
	}
}
