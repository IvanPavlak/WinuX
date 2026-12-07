#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\New-PublishArchive.ps1"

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
}

Describe "New-PublishArchive" {
	BeforeEach {
		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:Source = Join-Path $script:Work "dist"
		New-Item -ItemType Directory -Path (Join-Path $script:Source "assets") -Force | Out-Null
		Set-Content -Path (Join-Path $script:Source "index.html") -Value "<html />"
		Set-Content -Path (Join-Path $script:Source "assets\app.js") -Value "x"
		$script:Destination = Join-Path $script:Work "my-client-test-package\my-client-test-ui.zip"
	}

	It "Should write a Flat zip with the files at the top" {
		$result = New-PublishArchive -SourcePath $script:Source -DestinationPath $script:Destination -Layout Flat

		$result | Should -Be $script:Destination
		Get-TestZipEntries -Path $script:Destination | Should -Be @("assets/app.js", "index.html")
	}

	It "Should write a Wrapped zip with one top-level folder" {
		$null = New-PublishArchive -SourcePath $script:Source -DestinationPath $script:Destination -Layout Wrapped -RootName "my-client-test-ui"

		Get-TestZipEntries -Path $script:Destination | Should -Be @("my-client-test-ui/assets/app.js", "my-client-test-ui/index.html")
	}

	It "Should create the destination folder" {
		$null = New-PublishArchive -SourcePath $script:Source -DestinationPath $script:Destination

		Split-Path $script:Destination -Parent | Should -Exist
	}

	It "Should replace an existing zip and leave no temporary file" {
		New-Item -ItemType Directory -Path (Split-Path $script:Destination -Parent) -Force | Out-Null
		Set-Content -Path $script:Destination -Value "old"

		$null = New-PublishArchive -SourcePath $script:Source -DestinationPath $script:Destination

		Get-TestZipEntries -Path $script:Destination | Should -Contain "index.html"
		@(Get-ChildItem -Path (Split-Path $script:Destination -Parent) -Force).Name | Should -Be @("my-client-test-ui.zip")
	}

	It "Should throw for a missing source and write nothing" {
		{ New-PublishArchive -SourcePath (Join-Path $script:Work "missing") -DestinationPath $script:Destination } | Should -Throw

		$script:Destination | Should -Not -Exist
	}

	It "Should refuse a Wrapped zip without a root name" {
		{ New-PublishArchive -SourcePath $script:Source -DestinationPath $script:Destination -Layout Wrapped -RootName "" } | Should -Throw

		$script:Destination | Should -Not -Exist
	}
}
