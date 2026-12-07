#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Expand-PublishName.ps1"
	. "$FunctionsPath\Test-PublishOutput.ps1"
	. "$FunctionsPath\Invoke-NpmBuildCommand.ps1"
	. "$FunctionsPath\Invoke-PublishUiPart.ps1"
}

Describe "Invoke-PublishUiPart" {
	BeforeEach {
		Mock Write-LogStep { }

		$script:Ui = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		New-Item -ItemType Directory -Path $script:Ui -Force | Out-Null
		$script:Dist = Join-Path $script:Ui "dist"

		$script:Settings = @{ UiOutput = "dist"; UiMarker = "index.html" }
		$script:Steps = [ordered]@{ InstallDependencies = $true; PruneAppSettings = $true; VerifyMarkers = $true; OpenFolder = $false }

		# What the mocked npm build writes into <WorkingDirectory>\dist.
		$script:Built = @("index.html", "assets\app.js")
		Mock Invoke-NpmBuildCommand {
			foreach ($name in $script:Built) {
				$file = Join-Path (Join-Path $WorkingDirectory "dist") $name
				New-Item -ItemType Directory -Path (Split-Path $file -Parent) -Force | Out-Null
				Set-Content -LiteralPath $file -Value "x"
			}
			return 0
		}

		$script:Common = @{ UiPath = $script:Ui; Command = "npm run build -- --mode {Profile}"; Settings = $script:Settings; Steps = $script:Steps; Project = "MyProject"; Date = "2026_01_31" }
	}

	It "Should run the expanded build command in the UI folder and return the output folder" {
		$result = Invoke-PublishUiPart -Profile "my-client-test" @script:Common

		$result.Success | Should -BeTrue
		$result.Path | Should -Be $script:Dist
		Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter {
			$Command -eq "npm run build -- --mode my-client-test" -and $WorkingDirectory -eq $script:Ui
		}
	}

	It "Should quote a profile name with spaces in the command" {
		$null = Invoke-PublishUiPart -Profile "My Client Test" @script:Common

		Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq 'npm run build -- --mode "My Client Test"' }
	}

	It "Should fail when the build exits non-zero" {
		Mock Invoke-NpmBuildCommand { return 2 }

		$result = Invoke-PublishUiPart -Profile "my-client-test" @script:Common

		$result.Success | Should -BeFalse
		$result.Path | Should -BeNullOrEmpty
	}

	It "Should fail when the build writes no output folder" {
		$script:Built = @()

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Success | Should -BeFalse
	}

	It "Should refuse stale output that the build did not write" {
		New-Item -ItemType Directory -Path $script:Dist -Force | Out-Null
		$old = Join-Path $script:Dist "index.html"
		Set-Content -Path $old -Value "old"
		(Get-Item $old).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddDays(-1)
		$script:Built = @()

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Success | Should -BeFalse
	}

	It "Should accept output with at least one fresh file next to old ones" {
		New-Item -ItemType Directory -Path $script:Dist -Force | Out-Null
		$old = Join-Path $script:Dist "favicon.ico"
		Set-Content -Path $old -Value "old"
		(Get-Item $old).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddDays(-1)

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Success | Should -BeTrue
	}

	It "Should fail when the marker is missing" {
		$script:Built = @("main.js")

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Success | Should -BeFalse
	}

	It "Should expand {Environment} with the profile name by default" {
		$common = $script:Common.Clone()
		$common.Command = "npm run build -- --mode {Environment}"

		(Invoke-PublishUiPart -Profile "my-client-test" @common).Success | Should -BeTrue
		Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build -- --mode my-client-test" }
	}

	It "Should expand {Environment} with -Environment, apart from {Profile}" {
		$common = $script:Common.Clone()
		$common.Command = "npm run build -- --mode {Environment}"

		(Invoke-PublishUiPart -Profile "My Client Test" -Environment "my-client-test" @common).Success | Should -BeTrue
		Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build -- --mode my-client-test" }
	}

	It "Should quote an environment that holds a space" {
		$common = $script:Common.Clone()
		$common.Command = "npm run build -- --mode {Environment}"

		(Invoke-PublishUiPart -Profile "my-client-test" -Environment "my client test" @common).Success | Should -BeTrue
		Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq 'npm run build -- --mode "my client test"' }
	}

	It "Should skip the marker check when VerifyMarkers is off" {
		$script:Steps.VerifyMarkers = $false
		$script:Built = @("main.js")

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Success | Should -BeTrue
	}

	It "Should read a rooted UiOutput as-is" {
		$script:Settings.UiOutput = $script:Dist

		(Invoke-PublishUiPart -Profile "my-client-test" @script:Common).Path | Should -Be $script:Dist
	}

	It "Should fail before building on an unknown token in the command" {
		$common = $script:Common.Clone()
		$common.Command = "npm run build -- --mode {Nope}"

		(Invoke-PublishUiPart -Profile "my-client-test" @common).Success | Should -BeFalse
		Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
	}
}
