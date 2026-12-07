#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Expand-PublishName.ps1"
}

Describe "Expand-PublishName" {
	Context "Token expansion" {
		It "Should replace every known token" {
			$values = @{ Profile = "my-client-test"; Project = "MyProject"; Part = "api"; Date = "2026_01_31"; Desktop = "C:\Desktop" }

			Expand-PublishName -Template "{Desktop}\{Project}_{Profile}_{Part}_{Date}" -Values $values |
				Should -Be "C:\Desktop\MyProject_my-client-test_api_2026_01_31"
		}

		It "Should match token names case-insensitively" {
			Expand-PublishName -Template "{profile}-{PROFILE}" -Values @{ Profile = "my-client-test" } |
				Should -Be "my-client-test-my-client-test"
		}

		It "Should return the template unchanged when it holds no token" {
			Expand-PublishName -Template "package" -Values @{} | Should -Be "package"
		}

		It "Should return an empty string for an empty template" {
			Expand-PublishName -Template "" -Values @{ Profile = "my-client-test" } | Should -Be ""
		}

		It "Should accept an empty string value" {
			Expand-PublishName -Template "a{Project}b" -Values @{ Project = "" } | Should -Be "ab"
		}
	}

	Context "Unknown tokens" {
		It "Should throw on a token that is not in the values" {
			{ Expand-PublishName -Template "{Desktop}\{Nope}" -Values @{ Desktop = "C:\Desktop" } } | Should -Throw "*{Nope}*"
		}

		It "Should throw on a known token whose value is null" {
			{ Expand-PublishName -Template "{Dev}\x" -Values @{ Dev = $null } } | Should -Throw "*{Dev}*"
		}

		It "Should throw even when the unknown token follows known ones" {
			{ Expand-PublishName -Template "{Profile}-{Nope}" -Values @{ Profile = "my-client-test" } } | Should -Throw
		}
	}

	Context "NameTransform" {
		It "Should keep the profile name as-is with None" {
			Expand-PublishName -Template "{Profile}" -Values @{ Profile = "My Client Test" } | Should -Be "My Client Test"
		}

		It "Should kebab-case a spaced profile name" {
			Expand-PublishName -Template "{Profile}-api" -Values @{ Profile = "My Client Test" } -NameTransform Kebab |
				Should -Be "my-client-test-api"
		}

		It "Should kebab-case a PascalCase profile name" {
			Expand-PublishName -Template "{Profile}" -Values @{ Profile = "MyClientTest" } -NameTransform Kebab |
				Should -Be "my-client-test"
		}

		It "Should split an acronym boundary when kebab-casing" {
			Expand-PublishName -Template "{Profile}" -Values @{ Profile = "APIServer" } -NameTransform Kebab |
				Should -Be "api-server"
		}

		It "Should collapse underscores, dots and repeated separators when kebab-casing" {
			Expand-PublishName -Template "{Profile}" -Values @{ Profile = "my__client. test" } -NameTransform Kebab |
				Should -Be "my-client-test"
		}

		It "Should lower-case the profile name with Lower" {
			Expand-PublishName -Template "{Profile}" -Values @{ Profile = "My Client Test" } -NameTransform Lower |
				Should -Be "my client test"
		}

		It "Should apply the transform to the profile only, never to other tokens" {
			$values = @{ Profile = "MyClientTest"; Project = "MyProject" }

			Expand-PublishName -Template "{Project}-{Profile}" -Values $values -NameTransform Kebab |
				Should -Be "MyProject-my-client-test"
		}

		It "Should not change the caller's values hashtable" {
			$values = @{ Profile = "MyClientTest" }

			$null = Expand-PublishName -Template "{Profile}" -Values $values -NameTransform Lower

			$values.Profile | Should -BeExactly "MyClientTest"
		}

		It "Should reject an unknown transform" {
			{ Expand-PublishName -Template "{Profile}" -Values @{ Profile = "a" } -NameTransform "Upper" } | Should -Throw
		}
	}
}
