#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\New-PublishArchive.ps1"
	. "$FunctionsPath\Write-PublishPartOutput.ps1"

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

Describe "Write-PublishPartOutput" {
	BeforeEach {
		$script:Work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$script:Source = Join-Path $script:Work "staging"
		New-Item -ItemType Directory -Path (Join-Path $script:Source "wwwroot") -Force | Out-Null
		Set-Content -Path (Join-Path $script:Source "web.config") -Value "new"
		Set-Content -Path (Join-Path $script:Source "wwwroot\site.css") -Value "new"
		$script:Package = Join-Path $script:Work "package"
	}

	It "Should write a zip for a Zip target, honouring the layout" {
		$target = [pscustomobject]@{ Kind = "Zip"; Path = (Join-Path $script:Package "my-client-test-api.zip"); Leaf = "my-client-test-api.zip"; ZipRoot = "my-client-test-api" }

		$written = Write-PublishPartOutput -SourcePath $script:Source -Target $target -ZipLayout Wrapped

		$written | Should -Be $target.Path
		Get-TestZipEntries -Path $target.Path | Should -Be @("my-client-test-api/web.config", "my-client-test-api/wwwroot/site.css")
	}

	It "Should copy into a fresh folder for a Folder target, replacing the old one" {
		$target = [pscustomobject]@{ Kind = "Folder"; Path = (Join-Path $script:Package "my-client-test-api"); Leaf = "my-client-test-api"; ZipRoot = "" }
		New-Item -ItemType Directory -Path $target.Path -Force | Out-Null
		Set-Content -Path (Join-Path $target.Path "stale.dll") -Value "old"

		$written = Write-PublishPartOutput -SourcePath $script:Source -Target $target

		$written | Should -Be $target.Path
		Join-Path $target.Path "web.config" | Should -Exist
		Join-Path $target.Path "wwwroot\site.css" | Should -Exist
		Join-Path $target.Path "stale.dll" | Should -Not -Exist
		@(Get-ChildItem -Path $script:Package -Force).Name | Should -Be @("my-client-test-api")
	}

	It "Should copy straight into the package folder for a Root target, keeping other items" {
		$target = [pscustomobject]@{ Kind = "Root"; Path = $script:Package; Leaf = $null; ZipRoot = "" }
		New-Item -ItemType Directory -Path $script:Package -Force | Out-Null
		Set-Content -Path (Join-Path $script:Package "my-client-test-ui.zip") -Value "ui"
		Set-Content -Path (Join-Path $script:Package "web.config") -Value "old"

		$null = Write-PublishPartOutput -SourcePath $script:Source -Target $target

		Get-Content -Path (Join-Path $script:Package "web.config") | Should -Be "new"
		Join-Path $script:Package "wwwroot\site.css" | Should -Exist
		Join-Path $script:Package "my-client-test-ui.zip" | Should -Exist
	}

	It "Should create a missing package folder for a Root target" {
		$target = [pscustomobject]@{ Kind = "Root"; Path = $script:Package; Leaf = $null; ZipRoot = "" }

		$null = Write-PublishPartOutput -SourcePath $script:Source -Target $target

		Join-Path $script:Package "web.config" | Should -Exist
	}

	It "Should throw for a missing source" {
		$target = [pscustomobject]@{ Kind = "Folder"; Path = (Join-Path $script:Package "out"); Leaf = "out"; ZipRoot = "" }

		{ Write-PublishPartOutput -SourcePath (Join-Path $script:Work "missing") -Target $target } | Should -Throw
		$target.Path | Should -Not -Exist
	}

	It "Should throw for an unknown target kind" {
		$target = [pscustomobject]@{ Kind = "Cloud"; Path = $script:Package; Leaf = $null; ZipRoot = "" }

		{ Write-PublishPartOutput -SourcePath $script:Source -Target $target } | Should -Throw
	}
}
