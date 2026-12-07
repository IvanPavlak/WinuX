#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Publish-Project.ps1"
	. "$FunctionsPath\NpmRunBuild.ps1"
}

Describe "NpmRunBuild" {
	BeforeEach {
		Mock Publish-Project { }
	}

	It "Should run Publish-Project for the UI part only" {
		NpmRunBuild

		Should -Invoke Publish-Project -Times 1 -Exactly -ParameterFilter { $Part -eq "Ui" }
	}

	It "Should pass the project, profiles, steps and PassThru through" {
		NpmRunBuild MyProject -Profile "my-client-test" -Skip InstallDependencies -Include OpenFolder -PassThru

		Should -Invoke Publish-Project -Times 1 -Exactly -ParameterFilter {
			$Part -eq "Ui" -and
			$Project -eq "MyProject" -and
			($Profile -join ",") -eq "my-client-test" -and
			$Skip -contains "InstallDependencies" -and
			$Include -contains "OpenFolder" -and
			$PassThru
		}
	}

	It "Should return what Publish-Project returns" {
		Mock Publish-Project { [pscustomobject]@{ Profile = "my-client-test"; Status = "Failed" } }

		(NpmRunBuild -Profile "my-client-test" -PassThru).Status | Should -Be "Failed"
	}

	It "Should not accept a Part of its own" {
		(Get-Command NpmRunBuild).Parameters.ContainsKey("Part") | Should -BeFalse
	}
}
