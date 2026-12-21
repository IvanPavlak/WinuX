#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineSpecificPaths = $global:MachineSpecificPaths
	$script:OriginalMachineType = $global:MachineType
	$script:OriginalExitCode = $global:LASTEXITCODE
	$script:OriginalTmp = $env:TMP
	$script:OriginalTemp = $env:TEMP

	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	# Publish-Project and its whole helper chain, dot-sourced so every call resolves against this
	# file's mocks. Only the process wrappers, menus and Start-Process are mocked; everything
	# else (discovery, pruning, checks, archiving) runs for real against TestDrive.
	$functionNames = @(
		"Get-ConfigSetting", "Get-OrderedEntry", "Resolve-Steps",
		"Resolve-PublishProjectSteps", "Get-PublishProjectSettings", "Resolve-PublishProjectPaths",
		"Find-GitRoot", "Find-PublishApiProjects", "Select-PublishApiProject",
		"Get-NpmScriptPattern", "Get-NpmBuildScripts", "Find-NpmBuildCandidates", "Select-PublishUiFolder",
		"Get-PublishUiProfiles", "Select-PublishProfiles", "Get-PublishPathTokens", "Expand-PublishName",
		"Resolve-NpmInstallCommand", "Test-NpmDependenciesCurrent", "Install-PublishUiDependencies",
		"Invoke-NpmInstallCommand", "Invoke-NpmBuildCommand", "Invoke-DotnetPublishCommand",
		"Resolve-PublishPackageLayout", "Get-PubxmlEnvironmentName", "Get-PubxmlPublishMethod", "Get-PubxmlBuildConfiguration", "Remove-PrunedAppSettings", "Test-PublishOutput",
		"Test-PublishUiRequire", "Get-PublishPartVersion",
		"Invoke-PublishApiPart", "Resolve-PublishUiBuild", "Select-PublishUiBuildCommand", "Invoke-PublishUiPart",
		"Clear-PublishPackageFolder", "New-PublishArchive", "Write-PublishPartOutput", "Save-PublishPackage",
		"Format-PublishSummary", "Publish-Project"
	)
	foreach ($functionName in $functionNames) {
		. (Join-Path $FunctionsPath "$functionName.ps1")
	}

	Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

	function Get-TestZipEntries {
		param([string]$Path)
		$archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
		try {
			@($archive.Entries | Where-Object { $_.Name } | ForEach-Object { $_.FullName.Replace('\', '/') } | Sort-Object)
		}
		finally {
			$archive.Dispose()
		}
	}

	function Set-TestPublishProject {
		param([hashtable]$Entry = @{}, [hashtable]$Defaults = @{}, [hashtable]$Steps = @{ OpenFolder = $false })
		$global:Configuration = @{
			Universal      = @{ Desktop = $script:Desktop }
			PublishProject = @{ Defaults = $Defaults; Steps = $Steps; Projects = @(@{ MyProject = $Entry }) }
		}
	}

	# The tool check lives in the Application module and has its own tests; a stand-in here
	# lets Mock attach without loading it.
	if (-not (Get-Command Confirm-ExternalTool -ErrorAction SilentlyContinue)) {
		function Confirm-ExternalTool { param([string[]]$Name, [switch]$PassThru) }
	}
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineSpecificPaths = $script:OriginalMachineSpecificPaths
	$global:MachineType = $script:OriginalMachineType
	$global:LASTEXITCODE = $script:OriginalExitCode
}

Describe "Publish-Project" {
	BeforeEach {
		Mock Confirm-ExternalTool { }
		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:Desktop = Join-Path $script:Work "Desktop"
		$script:Temp = Join-Path $script:Work "Temp"
		$script:Repo = Join-Path $script:Work "Repo"
		$script:ApiRoot = Join-Path $script:Repo "Api"
		$script:Ui = Join-Path $script:Repo "Ui"
		$script:ProfilesPath = Join-Path $script:ApiRoot "MyProject.Api\Properties\PublishProfiles"
		New-Item -ItemType Directory -Path $script:Desktop, $script:Temp, $script:ProfilesPath, (Join-Path $script:Ui "env") -Force | Out-Null

		# dotnet publish stages under %TEMP%; point it at TestDrive.
		$env:TMP = $script:Temp
		$env:TEMP = $script:Temp

		Set-Content -Path (Join-Path $script:ApiRoot "MyProject.Api\MyProject.Api.csproj") -Value "<Project />"
		foreach ($profileName in "my-client-test", "my-client-prod") {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "$profileName.pubxml") -Value "<Project />"
			Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.$profileName") -Value "VITE_API=x"
		}
		Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build": "vite build", "dev": "vite" } }'
		Set-Content -Path (Join-Path $script:Ui "package-lock.json") -Value "{}"

		$global:MachineType = "Test"
		$global:MachineSpecificPaths = @{ Projects = @{ MyProject = @{ Api = $script:ApiRoot; Ui = $script:Ui } } }
		Set-TestPublishProject

		$script:FailingApi = @()
		$script:FailingUi = @()
		$script:OpenAnswer = "No"

		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogList { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
		Mock Write-LogDebug { }
		Mock Write-LogSegments { }
		Mock Find-Item { $null }
		Mock Start-Process { }
		Mock Resolve-Selection {
			if ($MenuTitle -eq "[Open Output Folder]") { return $script:OpenAnswer }
			if ($InputObject) { return $InputObject }
			return $OptionList
		}
		Mock Invoke-NpmInstallCommand { 0 }
		Mock Invoke-DotnetPublishCommand {
			if ($script:FailingApi -contains $Profile) { return 1 }
			foreach ($name in "web.config", "MyProject.Api.dll", "appsettings.json", "appsettings.$Profile.json", "appsettings.Development.json", "appsettings.$Profile.local.json") {
				Set-Content -LiteralPath (Join-Path $OutputPath $name) -Value "new"
			}
			return 0
		}
		Mock Invoke-NpmBuildCommand {
			foreach ($failing in $script:FailingUi) {
				if ($Command -like "*$failing*") { return 1 }
			}
			$dist = Join-Path $WorkingDirectory "dist"
			New-Item -ItemType Directory -Path $dist -Force | Out-Null
			Set-Content -LiteralPath (Join-Path $dist "index.html") -Value $Command
			return 0
		}

		$script:Package = Join-Path $script:Desktop "my-client-test-package"
		$script:ApiZip = Join-Path $script:Package "my-client-test-api.zip"
		$script:UiZip = Join-Path $script:Package "my-client-test-ui.zip"
	}

	AfterEach {
		$env:TMP = $script:OriginalTmp
		$env:TEMP = $script:OriginalTemp
	}

	Context "A full run" {
		It "Should write both zips into the profile's package folder on the Desktop" {
			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 0
			@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-api.zip", "my-client-test-ui.zip")
			Get-TestZipEntries -Path $script:UiZip | Should -Be @("index.html")
		}

		It "Should prune the appsettings files so only appsettings.json and appsettings.<Profile>.json reach the API zip" {
			Publish-Project MyProject -Profile "my-client-test"

			Get-TestZipEntries -Path $script:ApiZip | Should -Be @("appsettings.json", "appsettings.my-client-test.json", "MyProject.Api.dll", "web.config")
		}

		It "Should build the UI with --mode <Profile> in the UI folder" {
			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter {
				$Command -eq "npm run build -- --mode my-client-test" -and $WorkingDirectory -eq $script:Ui
			}
			Should -Invoke Invoke-DotnetPublishCommand -Times 1 -Exactly -ParameterFilter { $Profile -eq "my-client-test" }
		}

		It "Should remove the staging folder" {
			Publish-Project MyProject -Profile "my-client-test"

			@(Get-ChildItem -Path (Join-Path $script:Temp "WinuX-Publish") -Force -ErrorAction SilentlyContinue).Count | Should -Be 0
		}

		It "Should return the per-profile records with -PassThru only" {
			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$records.Count | Should -Be 1
			$records[0].Profile | Should -Be "my-client-test"
			$records[0].Api | Should -Be "OK"
			$records[0].Ui | Should -Be "OK"
			$records[0].Status | Should -Be "OK"
			$records[0].Package | Should -Be $script:Package

			@(Publish-Project MyProject -Profile "my-client-test").Count | Should -Be 0
		}

		It "Should write Wrapped zips with one top-level folder each" {
			Set-TestPublishProject -Entry @{ ZipLayout = "Wrapped" }

			Publish-Project MyProject -Profile "my-client-test"

			Get-TestZipEntries -Path $script:UiZip | Should -Be @("my-client-test-ui/index.html")
			Get-TestZipEntries -Path $script:ApiZip | Should -Contain "my-client-test-api/web.config"
		}

		It "Should apply NameTransform to the names but publish and build with the real profile name" {
			Set-TestPublishProject -Entry @{ NameTransform = "Kebab" }
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Demo.pubxml") -Value "<Project />"
			Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.My Client Demo") -Value "VITE_API=x"

			Publish-Project MyProject -Profile "My Client Demo"

			$package = Join-Path $script:Desktop "my-client-demo-package"
			Join-Path $package "my-client-demo-api.zip" | Should -Exist
			Join-Path $package "my-client-demo-ui.zip" | Should -Exist
			Should -Invoke Invoke-DotnetPublishCommand -Times 1 -Exactly -ParameterFilter { $Profile -eq "My Client Demo" }
			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq 'npm run build -- --mode "My Client Demo"' }
		}

		It "Should offer every pubxml profile in the menu when no profile is given" {
			Publish-Project MyProject

			Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter {
				$AllowMultipleSelections -and ($OptionList -join ",") -eq "my-client-prod,my-client-test"
			}
			Join-Path $script:Desktop "my-client-prod-package\my-client-prod-api.zip" | Should -Exist
			Join-Path $script:Desktop "my-client-test-package\my-client-test-ui.zip" | Should -Exist
		}
	}

	Context "Dependency install" {
		It "Should install the UI dependencies once per run, with npm ci when there is a lockfile" {
			Publish-Project MyProject -Profile "my-client-test", "my-client-prod"

			Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm ci" -and $WorkingDirectory -eq $script:Ui }
			Should -Invoke Invoke-NpmBuildCommand -Times 2 -Exactly
		}

		It "Should fall back to npm install without a lockfile" {
			Remove-Item -Path (Join-Path $script:Ui "package-lock.json")

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm install" }
		}

		It "Should not install with -Skip InstallDependencies" {
			Publish-Project MyProject -Profile "my-client-test" -Skip InstallDependencies

			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
			Join-Path $script:Package "my-client-test-ui.zip" | Should -Exist
		}

		It "Should not install on an Api run" {
			Publish-Project MyProject -Profile "my-client-test" -Part Api

			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
		}

		It "Should publish nothing when the install fails" {
			Mock Invoke-NpmInstallCommand { 1 }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			$script:Package | Should -Not -Exist
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like "*nothing was published*-Skip InstallDependencies*" }
		}

		It "Should retry a failed npm ci as npm install --no-save and publish when that succeeds" {
			New-Item -ItemType Directory -Path (Join-Path $script:Ui "node_modules") -Force | Out-Null
			Mock Invoke-NpmInstallCommand { if ($Command -eq "npm ci") { -4048 } else { 0 } }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 0
			Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm install --no-save" -and $WorkingDirectory -eq $script:Ui }
			$script:UiZip | Should -Exist
		}

		It "Should skip the install when node_modules is newer than package.json and the lockfile" {
			$installed = Join-Path $script:Ui "node_modules\.package-lock.json"
			New-Item -ItemType File -Path $installed -Force | Out-Null
			(Get-Item -LiteralPath $installed).LastWriteTimeUtc = [datetime]::UtcNow.AddMinutes(5)

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
			$script:UiZip | Should -Exist
		}
	}

	Context "Several profiles" {
		It "Should go on after a failed profile, write the others and set LASTEXITCODE to 1" {
			$script:FailingApi = @("my-client-prod")

			$records = @(Publish-Project MyProject -Profile "my-client-prod", "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			Join-Path $script:Desktop "my-client-prod-package" | Should -Not -Exist
			$script:ApiZip | Should -Exist
			$script:UiZip | Should -Exist
			($records | Where-Object Profile -eq "my-client-prod").Status | Should -Be "Failed"
			($records | Where-Object Profile -eq "my-client-prod").Api | Should -Be "Failed"
			($records | Where-Object Profile -eq "my-client-test").Status | Should -Be "OK"
		}

		It "Should mark a profile whose UI build fails as failed" {
			$script:FailingUi = @("my-client-test")

			$records = @(Publish-Project MyProject -Profile "my-client-test", "my-client-prod" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			($records | Where-Object Profile -eq "my-client-test").Ui | Should -Be "Failed"
			$script:Package | Should -Not -Exist
			Join-Path $script:Desktop "my-client-prod-package\my-client-prod-ui.zip" | Should -Exist
		}

		It "Should package the API only for a profile without a UI env file and still succeed" {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-demo.pubxml") -Value "<Project />"

			$records = @(Publish-Project MyProject -Profile "my-client-demo" -PassThru)

			$global:LASTEXITCODE | Should -Be 0
			$records[0].Status | Should -Be "Partial"
			$records[0].Ui | Should -Be "Skipped"
			$package = Join-Path $script:Desktop "my-client-demo-package"
			@(Get-ChildItem -Path $package -Force).Name | Should -Be @("my-client-demo-api.zip")
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
		}
	}

	Context "Re-running into an existing package folder" {
		BeforeEach {
			New-Item -ItemType Directory -Path $script:Package -Force | Out-Null
			Set-Content -Path $script:ApiZip -Value "old api"
			Set-Content -Path $script:UiZip -Value "old ui"
			Set-Content -Path (Join-Path $script:Package "notes.txt") -Value "stray"
		}

		It "Should empty the folder and rebuild both zips on an All run" {
			Publish-Project MyProject -Profile "my-client-test"

			@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-api.zip", "my-client-test-ui.zip")
			Get-TestZipEntries -Path $script:ApiZip | Should -Contain "web.config"
			Get-TestZipEntries -Path $script:UiZip | Should -Be @("index.html")
		}

		It "Should replace only the API zip on an Api run, keeping the UI zip" {
			Publish-Project MyProject -Profile "my-client-test" -Part Api

			$global:LASTEXITCODE | Should -Be 0
			Get-TestZipEntries -Path $script:ApiZip | Should -Contain "web.config"
			Get-Content -Path $script:UiZip | Should -Be "old ui"
			Join-Path $script:Package "notes.txt" | Should -Exist
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
		}

		It "Should replace only the UI zip on a Ui run, keeping the API zip" {
			Publish-Project MyProject -Profile "my-client-test" -Part Ui

			$global:LASTEXITCODE | Should -Be 0
			Get-TestZipEntries -Path $script:UiZip | Should -Be @("index.html")
			Get-Content -Path $script:ApiZip | Should -Be "old api"
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should leave the old package untouched when the API of an All run fails" {
			$script:FailingApi = @("my-client-test")

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Get-Content -Path $script:ApiZip | Should -Be "old api"
			Get-Content -Path $script:UiZip | Should -Be "old ui"
			Join-Path $script:Package "notes.txt" | Should -Exist
		}

		It "Should leave the old package untouched when the UI of an All run fails" {
			$script:FailingUi = @("my-client-test")

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Get-Content -Path $script:ApiZip | Should -Be "old api"
			Get-Content -Path $script:UiZip | Should -Be "old ui"
		}

		It "Should leave the old package untouched when the API check fails" {
			Set-TestPublishProject -Entry @{ ApiMarker = "missing.config" }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Get-Content -Path $script:ApiZip | Should -Be "old api"
		}

		It "Should package every published file with -Skip PruneAppSettings" {
			Publish-Project MyProject -Profile "my-client-test" -Skip PruneAppSettings

			$global:LASTEXITCODE | Should -Be 0
			$entries = Get-TestZipEntries -Path $script:ApiZip
			$entries | Should -Contain "appsettings.Development.json"
			$entries | Should -Contain "appsettings.my-client-test.local.json"
		}
	}

	Context "UiRequire" {
		BeforeEach {
			Set-TestPublishProject -Entry @{ UiRequire = @("env\.env.{Profile}.local") }
		}

		It "Should build both parts when the required file exists" {
			Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.my-client-test.local") -Value "VITE_KEY=x"

			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 0
			$records[0].Status | Should -Be "OK"
			$script:UiZip | Should -Exist
		}

		It "Should package the API only and never build the UI when the file is missing on an All run" {
			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 0
			$records[0].Api | Should -Be "OK"
			$records[0].Ui | Should -Be "Skipped"
			$records[0].Status | Should -Be "Partial"
			$records[0].Message | Should -BeLike "*env\.env.my-client-test.local*"
			@(Get-ChildItem -Path $script:Package -Force).Name | Should -Be @("my-client-test-api.zip")
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { "$Message" -like "*env\.env.my-client-test.local*" }
		}

		It "Should not install the dependencies when every profile lacks its file" {
			Publish-Project MyProject -Profile "my-client-test", "my-client-prod"

			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
		}

		It "Should build the UI of the profiles that have their file" {
			Set-Content -LiteralPath (Join-Path $script:Ui "env\.env.my-client-prod.local") -Value "VITE_KEY=x"

			$records = @(Publish-Project MyProject -Profile "my-client-test", "my-client-prod" -PassThru)

			($records | Where-Object Profile -eq "my-client-test").Status | Should -Be "Partial"
			($records | Where-Object Profile -eq "my-client-prod").Status | Should -Be "OK"
			Should -Invoke Invoke-NpmInstallCommand -Times 1 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -like "*my-client-prod" }
		}

		It "Should fail the profile on a Ui run and leave the package folder alone" {
			$records = @(Publish-Project MyProject -Profile "my-client-test" -Part Ui -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$records[0].Ui | Should -Be "Failed"
			$records[0].Status | Should -Be "Failed"
			$script:Package | Should -Not -Exist
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
		}

		It "Should build without the file with -Skip UiRequire" {
			Publish-Project MyProject -Profile "my-client-test" -Skip UiRequire

			$global:LASTEXITCODE | Should -Be 0
			$script:UiZip | Should -Exist
		}

		It "Should build without the file when the UiRequire step is off in the configuration" {
			Set-TestPublishProject -Entry @{ UiRequire = @("env\.env.{Profile}.local") } -Steps @{ OpenFolder = $false; UiRequire = $false }

			Publish-Project MyProject -Profile "my-client-test"

			$script:UiZip | Should -Exist
		}

		It "Should not check on an Api run" {
			Publish-Project MyProject -Profile "my-client-test" -Part Api

			$global:LASTEXITCODE | Should -Be 0
			$script:ApiZip | Should -Exist
		}

		It "Should stop before anything builds on an unknown token in UiRequire" {
			Set-TestPublishProject -Entry @{ UiRequire = @("env\.env.{Nope}") }

			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$records.Count | Should -Be 0
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { "$Message" -like "*configuration error*{Nope}*" }
			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			$script:Package | Should -Not -Exist
		}

		It "Should accept a path token in UiRequire" {
			Set-TestPublishProject -Entry @{ UiRequire = @("{Desktop}\keys.{Profile}.local") }
			Set-Content -LiteralPath (Join-Path $script:Desktop "keys.my-client-test.local") -Value "VITE_KEY=x"

			$records = @(Publish-Project MyProject -Profile "my-client-test", "my-client-prod" -PassThru)

			($records | Where-Object Profile -eq "my-client-test").Status | Should -Be "OK"
			($records | Where-Object Profile -eq "my-client-prod").Status | Should -Be "Partial"
		}

		It "Should warn that an earlier UI zip goes when an All run builds no UI" {
			New-Item -ItemType Directory -Path $script:Package -Force | Out-Null
			Set-Content -Path $script:UiZip -Value "old ui"

			Publish-Project MyProject -Profile "my-client-test"

			$script:UiZip | Should -Not -Exist
			$script:ApiZip | Should -Exist
			Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { "$Message" -like "*existing UI output*my-client-test-ui.zip*removed*" }
		}
	}

	Context "The {Environment} token" {
		BeforeEach {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "My Client Demo.pubxml") -Value '<Project><PropertyGroup><EnvironmentName>my-client-demo</EnvironmentName></PropertyGroup></Project>'
			Mock Invoke-DotnetPublishCommand {
				foreach ($name in "web.config", "appsettings.json", "appsettings.my-client-demo.json", "appsettings.Development.json") {
					Set-Content -LiteralPath (Join-Path $OutputPath $name) -Value "new"
				}
				return 0
			}
		}

		It "Should pass the pubxml's EnvironmentName to UiBuild and UiRequire on an All run" {
			Set-TestPublishProject -Entry @{ UiBuild = "npm run build -- --mode {Environment}"; UiRequire = @(".env.{Environment}.local") }
			Set-Content -LiteralPath (Join-Path $script:Ui ".env.my-client-demo.local") -Value "VITE_KEY=x"

			$records = @(Publish-Project MyProject -Profile "My Client Demo" -PassThru)

			$records[0].Status | Should -Be "OK"
			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build -- --mode my-client-demo" }
			Get-TestZipEntries -Path (Join-Path $script:Desktop "My Client Demo-package\My Client Demo-api.zip") | Should -Contain "appsettings.my-client-demo.json"
		}

		It "Should name the environment's file when UiRequire misses it" {
			Set-TestPublishProject -Entry @{ UiBuild = "npm run build -- --mode {Environment}"; UiRequire = @(".env.{Environment}.local") }

			$records = @(Publish-Project MyProject -Profile "My Client Demo" -PassThru)

			$records[0].Status | Should -Be "Partial"
			$records[0].Message | Should -BeLike "*.env.my-client-demo.local*"
		}

		It "Should name the package after the environment when the names use {Environment}" {
			Set-TestPublishProject -Entry @{ PackageFolder = "{Environment}-package"; ApiName = "{Environment}-api"; UiName = "{Environment}-ui"; UiBuild = "npm run build -- --mode {Environment}" }

			Publish-Project MyProject -Profile "My Client Demo"

			$global:LASTEXITCODE | Should -Be 0
			@(Get-ChildItem -Path (Join-Path $script:Desktop "my-client-demo-package") -Force).Name | Sort-Object | Should -Be @("my-client-demo-api.zip", "my-client-demo-ui.zip")
		}

		It "Should use the profile name as the environment on a Ui run" {
			Set-TestPublishProject -Entry @{ UiBuild = "npm run build -- --mode {Environment}" }

			Publish-Project MyProject -Profile "my-client-test" -Part Ui

			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build -- --mode my-client-test" }
		}
	}

	Context "The {Version} token" {
		BeforeEach {
			Set-TestPublishProject -Entry @{ ApiName = "{Profile}-api-{Version}"; UiName = "{Profile}-ui-{Version}" }
			$script:Csproj = Join-Path $script:ApiRoot "MyProject.Api\MyProject.Api.csproj"
			Set-Content -Path $script:Csproj -Value "<Project><PropertyGroup><Version>1.4.0</Version></PropertyGroup></Project>"
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "version": "0.9.2", "scripts": { "build": "vite build" } }'
		}

		It "Should name each part with its own version" {
			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 0
			@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-api-1.4.0.zip", "my-client-test-ui-0.9.2.zip")
		}

		It "Should fail before anything builds when the API project names no version" {
			Set-Content -Path $script:Csproj -Value "<Project />"

			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$records[0].Message | Should -BeLike "*{Version}*"
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			$script:Package | Should -Not -Exist
		}

		It "Should fail before anything builds when the UI's package.json names no version" {
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build": "vite build" } }'

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should keep the UI zip named with the UI's own version on an Api run" {
			New-Item -ItemType Directory -Path $script:Package -Force | Out-Null
			Set-Content -Path (Join-Path $script:Package "my-client-test-ui-0.9.2.zip") -Value "old ui"

			Publish-Project MyProject -Profile "my-client-test" -Part Api

			$global:LASTEXITCODE | Should -Be 0
			Join-Path $script:Package "my-client-test-api-1.4.0.zip" | Should -Exist
			Get-Content -Path (Join-Path $script:Package "my-client-test-ui-0.9.2.zip") | Should -Be "old ui"
			Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { "$Message" -like "Kept the existing UI output*my-client-test-ui-0.9.2.zip*" }
		}

		It "Should package the API only when the profile's UI is not built, whatever the UI's version" {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-demo.pubxml") -Value "<Project />"
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build": "vite build" } }'

			$records = @(Publish-Project MyProject -Profile "my-client-demo" -PassThru)

			$global:LASTEXITCODE | Should -Be 0
			$records[0].Status | Should -Be "Partial"
			$records[0].Ui | Should -Be "Skipped"
			@(Get-ChildItem -Path (Join-Path $script:Desktop "my-client-demo-package") -Force).Name | Should -Be @("my-client-demo-api-1.4.0.zip")
		}

		It "Should read the API version from the project under the configured Api folder on a Ui run" {
			Set-TestPublishProject -Entry @{ PackageFolder = "{Profile}-{Version}" }

			Publish-Project MyProject -Profile "my-client-test" -Part Ui

			$global:LASTEXITCODE | Should -Be 0
			Join-Path $script:Desktop "my-client-test-1.4.0\my-client-test-ui.zip" | Should -Exist
		}
	}

	Context "Ui part" {
		It "Should take the Ui profiles from the env files" {
			Publish-Project MyProject -Part Ui

			Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { ($OptionList -join ",") -eq "my-client-prod,my-client-test" }
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should take the profiles from build:* scripts for a script-per-environment UI" {
			Remove-Item -Path (Join-Path $script:Ui "env") -Recurse -Force
			Set-Content -Path (Join-Path $script:Ui "package.json") -Value '{ "scripts": { "build:my-client-test": "x", "build:my-client-prod": "x" } }'

			Publish-Project MyProject -Part Ui -Profile "my-client-test"

			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build:my-client-test" }
			$script:UiZip | Should -Exist
		}

		It "Should run a project's explicit UiBuild" {
			Set-TestPublishProject -Entry @{ UiBuild = "npm run build -- --mode {Profile} --base ./" }

			Publish-Project MyProject -Part Ui -Profile "my-client-test"

			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "npm run build -- --mode my-client-test --base ./" }
		}

		It "Should fail when the project has no Ui folder" {
			$global:MachineSpecificPaths = @{ Projects = @{ MyProject = @{ Api = $script:ApiRoot } } }

			Publish-Project MyProject -Part Ui -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
		}

		It "Should package the API only on an All run when the project has no Ui folder" {
			$global:MachineSpecificPaths = @{ Projects = @{ MyProject = @{ Api = $script:ApiRoot } } }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 0
			@(Get-ChildItem -Path $script:Package -Force).Name | Should -Be @("my-client-test-api.zip")
		}
	}

	Context "Configured layouts" {
		It "Should write the old DotnetPublish folder layout with Archive off" {
			Set-TestPublishProject -Entry @{ Archive = $false; PackageFolder = "{Project}_{Profile}_{Date}"; ApiName = "" }

			Publish-Project MyProject -Profile "my-client-test" -Part Api

			$global:LASTEXITCODE | Should -Be 0
			$folder = @(Get-ChildItem -Path $script:Desktop -Directory -Filter "MyProject_my-client-test_*")
			$folder.Count | Should -Be 1
			Join-Path $folder[0].FullName "web.config" | Should -Exist
			Join-Path $folder[0].FullName "appsettings.Development.json" | Should -Not -Exist
			@(Get-ChildItem -Path $folder[0].FullName -Filter "*.zip").Count | Should -Be 0
		}

		It "Should refuse an All run whose part names collide and write nothing" {
			Set-TestPublishProject -Entry @{ ApiName = "{Profile}"; UiName = "{Profile}" }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			@(Get-ChildItem -Path $script:Desktop -Force).Count | Should -Be 0
		}

		It "Should refuse an All run with both names empty" {
			Set-TestPublishProject -Entry @{ Archive = $false; ApiName = ""; UiName = "" }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			@(Get-ChildItem -Path $script:Desktop -Force).Count | Should -Be 0
		}

		It "Should fail on an unknown token in a name" {
			Set-TestPublishProject -Entry @{ PackageFolder = "{Nope}-package" }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			@(Get-ChildItem -Path $script:Desktop -Force).Count | Should -Be 0
		}

		It "Should never empty OutputRoot when PackageFolder is [<Folder>]" -ForEach @(
			@{ Folder = "." }
			@{ Folder = ".\" }
			@{ Folder = ".." }
			@{ Folder = "{Desktop}" }
		) {
			Set-Content -Path (Join-Path $script:Desktop "keep-me.txt") -Value "x"
			Set-TestPublishProject -Entry @{ PackageFolder = $Folder }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Join-Path $script:Desktop "keep-me.txt" | Should -Exist
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should refuse the user's <Folder> folder as the package folder, before anything is built or removed" -ForEach @(
			@{ Folder = "Desktop" }
			@{ Folder = "MyDocuments" }
		) {
			$target = [Environment]::GetFolderPath($Folder)
			if ([string]::IsNullOrWhiteSpace($target)) {
				Set-ItResult -Skipped -Because "this account has no $Folder folder"
				return
			}
			# Nothing here may ever write: a regression must fail this test, not empty the folder.
			Mock Save-PublishPackage { throw "Save-PublishPackage must never be reached" }
			Mock Clear-PublishPackageFolder { throw "Clear-PublishPackageFolder must never be reached" }
			Set-TestPublishProject -Entry @{ OutputRoot = (Split-Path -Path $target -Parent); PackageFolder = (Split-Path -Path $target -Leaf) }

			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$records[0].Message | Should -BeLike "*is or holds*"
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			Should -Invoke Save-PublishPackage -Times 0 -Exactly
			Should -Invoke Clear-PublishPackageFolder -Times 0 -Exactly
		}

		It "Should refuse a package folder that holds the project's sources, building and deleting nothing" {
			Set-TestPublishProject -Entry @{ OutputRoot = $script:Work; PackageFolder = "Repo" }

			$records = @(Publish-Project MyProject -Profile "my-client-test" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$records[0].Message | Should -BeLike "*is or holds*"
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			Join-Path $script:ApiRoot "MyProject.Api\MyProject.Api.csproj" | Should -Exist
			Join-Path $script:Ui "package.json" | Should -Exist
		}

		It "Should refuse a package folder that is the UI folder itself on a Ui run" {
			Set-TestPublishProject -Entry @{ OutputRoot = $script:Repo; PackageFolder = "Ui"; UiName = ""; Archive = $false }

			Publish-Project MyProject -Profile "my-client-test" -Part Ui

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly
			Join-Path $script:Ui "package.json" | Should -Exist
		}

		It "Should refuse a package folder that holds a git repository" {
			New-Item -ItemType Directory -Path (Join-Path $script:Package ".git") -Force | Out-Null
			Set-Content -Path (Join-Path $script:Package "notes.txt") -Value "mine"

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Join-Path $script:Package "notes.txt" | Should -Exist
		}

		It "Should refuse a part name that is a path out of the package folder" {
			Set-TestPublishProject -Entry @{ ApiName = "..\{Profile}-api"; Archive = $false }
			$outside = Join-Path $script:Desktop "my-client-test-api"
			New-Item -ItemType Directory -Path $outside -Force | Out-Null
			Set-Content -Path (Join-Path $outside "mine.txt") -Value "mine"

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Join-Path $outside "mine.txt" | Should -Exist
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should never run dotnet publish for a profile that deploys (<Method>)" -ForEach @(
			@{ Method = "MSDeploy" }
			@{ Method = "FTP" }
			@{ Method = "ZipDeploy" }
		) {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><WebPublishMethod>$Method</WebPublishMethod></PropertyGroup></Project>"

			$records = @(Publish-Project MyProject -Profile "my-client-test", "my-client-prod" -PassThru)

			$global:LASTEXITCODE | Should -Be 1
			$failed = $records | Where-Object Profile -eq "my-client-test"
			$failed.Api | Should -Be "Failed"
			$failed.Message | Should -BeLike "*$Method*only FileSystem*"
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly -ParameterFilter { $Profile -eq "my-client-test" }
			Should -Invoke Invoke-NpmBuildCommand -Times 0 -Exactly -ParameterFilter { $Command -like "*my-client-test" }
			$script:Package | Should -Not -Exist
			($records | Where-Object Profile -eq "my-client-prod").Status | Should -Be "OK"
		}

		It "Should package a profile that names the FileSystem method" {
			Set-Content -LiteralPath (Join-Path $script:ProfilesPath "my-client-test.pubxml") -Value "<Project><PropertyGroup><WebPublishMethod>FileSystem</WebPublishMethod></PropertyGroup></Project>"

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 0
			$script:ApiZip | Should -Exist
		}

		It "Should stop with LASTEXITCODE 1 on an invalid configuration" {
			Set-TestPublishProject -Defaults @{ ZipLayout = "Nested" }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
			Should -Invoke Invoke-NpmInstallCommand -Times 0 -Exactly
		}

		It "Should stop with LASTEXITCODE 1 for a project without configured folders" {
			$global:MachineSpecificPaths = @{ Projects = @{} }

			Publish-Project MyProject -Profile "my-client-test"

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}
	}

	Context "Filesystem fallback" {
		It "Should find the API around the solution and the UI under the git root" {
			New-Item -ItemType Directory -Path (Join-Path $script:Repo ".git") -Force | Out-Null
			New-Item -ItemType Directory -Path (Join-Path $script:Repo "e2e") -Force | Out-Null
			Set-Content -Path (Join-Path $script:Repo "e2e\package.json") -Value '{ "scripts": { "build": "x" } }'
			Mock Find-Item { [pscustomobject]@{ Name = "MyProject.sln"; Path = $script:Repo } }

			Push-Location $script:Ui
			try {
				Publish-Project -Profile "my-client-test"
			}
			finally {
				Pop-Location
			}

			$global:LASTEXITCODE | Should -Be 0
			$script:ApiZip | Should -Exist
			$script:UiZip | Should -Exist
			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $WorkingDirectory -eq $script:Ui }
		}

		It "Should find the UI in the API project's repository when run from outside it" {
			New-Item -ItemType Directory -Path (Join-Path $script:Repo ".git") -Force | Out-Null
			Mock Find-Item { [pscustomobject]@{ Name = "MyProject.sln"; Path = $script:Repo } }
			$elsewhere = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
			New-Item -ItemType Directory -Path $elsewhere -Force | Out-Null

			Push-Location $elsewhere
			try {
				Publish-Project -Profile "my-client-test"
			}
			finally {
				Pop-Location
			}

			$global:LASTEXITCODE | Should -Be 0
			$script:UiZip | Should -Exist
			Should -Invoke Invoke-NpmBuildCommand -Times 1 -Exactly -ParameterFilter { $WorkingDirectory -eq $script:Ui }
		}

		It "Should stop when no solution is found on an Api run" {
			Publish-Project -Profile "my-client-test" -Part Api

			$global:LASTEXITCODE | Should -Be 1
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}
	}

	Context "OpenFolder" {
		It "Should open the package folder when OpenFolder is on" {
			Set-TestPublishProject -Steps @{ OpenFolder = $true }

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq "explorer.exe" -and "$ArgumentList" -eq $script:Package }
		}

		It "Should open the folder around the packages when several were written" {
			Set-TestPublishProject -Steps @{ OpenFolder = $true }

			Publish-Project MyProject -Profile "my-client-test", "my-client-prod"

			Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { "$ArgumentList" -eq $script:Desktop }
		}

		It "Should ask and open on Yes" {
			Set-TestPublishProject -Steps @{ OpenFolder = "Ask" }
			$script:OpenAnswer = "Yes"

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Start-Process -Times 1 -Exactly
		}

		It "Should ask and not open on No" {
			Set-TestPublishProject -Steps @{ OpenFolder = "Ask" }

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Resolve-Selection -Times 1 -Exactly -ParameterFilter { $MenuTitle -eq "[Open Output Folder]" }
			Should -Invoke Start-Process -Times 0 -Exactly
		}

		It "Should neither ask nor open with -Skip OpenFolder" {
			Set-TestPublishProject -Steps @{ OpenFolder = "Ask" }

			Publish-Project MyProject -Profile "my-client-test" -Skip OpenFolder

			Should -Invoke Resolve-Selection -Times 0 -Exactly -ParameterFilter { $MenuTitle -eq "[Open Output Folder]" }
			Should -Invoke Start-Process -Times 0 -Exactly
		}

		It "Should not offer to open anything when every profile failed" {
			Set-TestPublishProject -Steps @{ OpenFolder = $true }
			$script:FailingApi = @("my-client-test")

			Publish-Project MyProject -Profile "my-client-test"

			Should -Invoke Start-Process -Times 0 -Exactly
		}
	}

	Context "the tool check" {
		It "Should build nothing when dotnet is missing and the check fails" {
			# The real check stops the pipeline, which no test can observe: a plain error stands in.
			Mock Confirm-ExternalTool { throw "tool check stopped the command" }

			{ Publish-Project MyProject -Profile "my-client-test" } | Should -Throw "tool check stopped the command"

			Should -Invoke Confirm-ExternalTool -Times 1 -Exactly -ParameterFilter { @($Name).Count -eq 1 -and $Name[0] -eq "dotnet" }
			Should -Invoke Invoke-DotnetPublishCommand -Times 0 -Exactly
		}

		It "Should not ask for dotnet when only the UI is built" {
			Publish-Project MyProject -Profile "my-client-test" -Part Ui

			Should -Invoke Confirm-ExternalTool -Times 0 -Exactly
		}
	}
}
