#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Clear-PublishPackageFolder.ps1"
	. "$FunctionsPath\New-PublishArchive.ps1"
	. "$FunctionsPath\Write-PublishPartOutput.ps1"
	. "$FunctionsPath\Save-PublishPackage.ps1"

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

	function New-TestLayout {
		param([string]$Package, [string]$ApiKind = "Zip", [string]$UiKind = "Zip")
		$targets = @{}
		foreach ($part in @(@{ Name = "Api"; Kind = $ApiKind; Base = "my-client-test-api" }, @{ Name = "Ui"; Kind = $UiKind; Base = "my-client-test-ui" })) {
			$targets[$part.Name] = switch ($part.Kind) {
				"Zip" { [pscustomobject]@{ Kind = "Zip"; Path = (Join-Path $Package "$($part.Base).zip"); Leaf = "$($part.Base).zip"; ZipRoot = $part.Base } }
				"Folder" { [pscustomobject]@{ Kind = "Folder"; Path = (Join-Path $Package $part.Base); Leaf = $part.Base; ZipRoot = $part.Base } }
				"Root" { [pscustomobject]@{ Kind = "Root"; Path = $Package; Leaf = $null; ZipRoot = $part.Base } }
				"Unknown" { [pscustomobject]@{ Kind = "Unknown"; Path = $null; Leaf = $null; ZipRoot = $null } }
			}
		}
		[pscustomobject]@{ OutputRoot = (Split-Path $Package -Parent); PackageFolder = $Package; Api = $targets.Api; Ui = $targets.Ui }
	}
}

Describe "Save-PublishPackage" {
	BeforeEach {
		Mock Write-LogSuccess { }
		Mock Write-LogStep { }
		Mock Write-LogWarning { }

		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:ApiSource = Join-Path $script:Work "staging\api"
		$script:UiSource = Join-Path $script:Work "ui\dist"
		New-Item -ItemType Directory -Path $script:ApiSource, $script:UiSource -Force | Out-Null
		Set-Content -Path (Join-Path $script:ApiSource "web.config") -Value "new"
		Set-Content -Path (Join-Path $script:UiSource "index.html") -Value "new"

		$script:Package = Join-Path $script:Work "Desktop\my-client-test-package"
		New-Item -ItemType Directory -Path $script:Package -Force | Out-Null
		Set-Content -Path (Join-Path $script:Package "my-client-test-api.zip") -Value "old api"
		Set-Content -Path (Join-Path $script:Package "my-client-test-ui.zip") -Value "old ui"
		Set-Content -Path (Join-Path $script:Package "notes.txt") -Value "stray"
	}

	It "Should empty the package folder and write both zips on an All run" {
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part All -ApiSource $script:ApiSource -UiSource $script:UiSource

		@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-api.zip", "my-client-test-ui.zip")
		Get-TestZipEntries -Path $layout.Api.Path | Should -Be @("web.config")
		Get-TestZipEntries -Path $layout.Ui.Path | Should -Be @("index.html")
	}

	It "Should write only the API zip on an All run without a UI, removing the old UI zip" {
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part All -ApiSource $script:ApiSource -UiSource $null

		@(Get-ChildItem -Path $script:Package -Force).Name | Should -Be @("my-client-test-api.zip")
	}

	It "Should replace only the API zip on an Api run and keep the UI zip" {
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part Api -ApiSource $script:ApiSource

		Get-TestZipEntries -Path $layout.Api.Path | Should -Be @("web.config")
		Get-Content -Path $layout.Ui.Path | Should -Be "old ui"
		Join-Path $script:Package "notes.txt" | Should -Exist
	}

	It "Should replace only the UI zip on a Ui run and keep the API zip" {
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part Ui -UiSource $script:UiSource

		Get-TestZipEntries -Path $layout.Ui.Path | Should -Be @("index.html")
		Get-Content -Path $layout.Api.Path | Should -Be "old api"
	}

	It "Should write Wrapped zips when asked" {
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part All -ApiSource $script:ApiSource -UiSource $script:UiSource -ZipLayout Wrapped

		Get-TestZipEntries -Path $layout.Api.Path | Should -Be @("my-client-test-api/web.config")
		Get-TestZipEntries -Path $layout.Ui.Path | Should -Be @("my-client-test-ui/index.html")
	}

	It "Should create a missing package folder" {
		$package = Join-Path $script:Work "Desktop\my-client-prod-package"
		$layout = New-TestLayout -Package $package

		Save-PublishPackage -Layout $layout -Part Api -ApiSource $script:ApiSource

		Join-Path $package "my-client-test-api.zip" | Should -Exist
	}

	It "Should clear the package folder but keep the UI folder when the API writes into the root" {
		$layout = New-TestLayout -Package $script:Package -ApiKind Root -UiKind Folder
		New-Item -ItemType Directory -Path $layout.Ui.Path -Force | Out-Null
		Set-Content -Path (Join-Path $layout.Ui.Path "index.html") -Value "old ui"

		Save-PublishPackage -Layout $layout -Part Api -ApiSource $script:ApiSource

		@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-ui", "web.config")
		Get-Content -Path (Join-Path $layout.Ui.Path "index.html") | Should -Be "old ui"
	}

	It "Should not empty the package folder when the API writes into the root and the UI's name is unknown" {
		$layout = New-TestLayout -Package $script:Package -ApiKind Root -UiKind Unknown

		Save-PublishPackage -Layout $layout -Part Api -ApiSource $script:ApiSource

		Join-Path $script:Package "web.config" | Should -Exist
		Get-Content -Path (Join-Path $script:Package "my-client-test-ui.zip") | Should -Be "old ui"
		Join-Path $script:Package "notes.txt" | Should -Exist
		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "Should replace only the API zip when the UI's name is unknown" {
		$layout = New-TestLayout -Package $script:Package -UiKind Unknown

		Save-PublishPackage -Layout $layout -Part Api -ApiSource $script:ApiSource

		Get-TestZipEntries -Path $layout.Api.Path | Should -Be @("web.config")
		Get-Content -Path (Join-Path $script:Package "my-client-test-ui.zip") | Should -Be "old ui"
	}

	It "Should write folders instead of zips when Archive is off" {
		$layout = New-TestLayout -Package $script:Package -ApiKind Folder -UiKind Folder

		Save-PublishPackage -Layout $layout -Part All -ApiSource $script:ApiSource -UiSource $script:UiSource

		Join-Path $layout.Api.Path "web.config" | Should -Exist
		Join-Path $layout.Ui.Path "index.html" | Should -Exist
		@(Get-ChildItem -Path $script:Package -Force).Name | Sort-Object | Should -Be @("my-client-test-api", "my-client-test-ui")
	}

	It "Should never touch the folder around the package folder" {
		$outside = Join-Path (Split-Path $script:Package -Parent) "keep-me.txt"
		Set-Content -Path $outside -Value "x"
		$layout = New-TestLayout -Package $script:Package

		Save-PublishPackage -Layout $layout -Part All -ApiSource $script:ApiSource -UiSource $script:UiSource

		$outside | Should -Exist
	}
}
