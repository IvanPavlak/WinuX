function New-PublishArchive {
	<#
	.SYNOPSIS
		Zips a built part into its package zip, replacing the old zip only once the new one is complete.

	.DESCRIPTION
		Helper of Publish-Project. Writes the archive of -SourcePath to a temporary name next to
		-DestinationPath and moves it into place only when the archive was written completely, so
		a failed run never leaves a truncated zip under the real name. The temporary file is
		removed when anything fails, and the error is rethrown.

		-Layout Flat puts the files at the zip's top level (System.IO.Compression.ZipFile
		CreateFromDirectory). -Layout Wrapped puts them under one top-level folder named
		-RootName, the other shape the deploy side accepts. Entry names use forward slashes.

	.PARAMETER SourcePath
		The folder to archive (a publish staging folder or the UI build output).

	.PARAMETER DestinationPath
		The zip file to create or replace.

	.PARAMETER Layout
		Flat (default) or Wrapped.

	.PARAMETER RootName
		The top-level folder name for Wrapped. Required with Wrapped.

	.EXAMPLE
		New-PublishArchive -SourcePath $staging -DestinationPath "C:\Users\You\Desktop\my-client-test-package\my-client-test-api.zip"
		Writes a flat zip of the staging folder.

	.EXAMPLE
		New-PublishArchive -SourcePath $dist -DestinationPath $zip -Layout Wrapped -RootName "my-client-test-ui"
		Writes the UI files under a single my-client-test-ui folder inside the zip.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$SourcePath,

		[Parameter(Mandatory = $true)]
		[string]$DestinationPath,

		[Parameter()]
		[ValidateSet("Flat", "Wrapped")]
		[string]$Layout = "Flat",

		[Parameter()]
		[AllowEmptyString()]
		[string]$RootName = ""
	)

	if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
		throw "Cannot archive [$SourcePath]: the folder does not exist."
	}

	if ($Layout -eq "Wrapped" -and [string]::IsNullOrWhiteSpace($RootName)) {
		throw "Cannot archive [$SourcePath] as Wrapped: ZipRoot is empty."
	}

	Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

	$destinationFolder = Split-Path -Path $DestinationPath -Parent
	if (-not (Test-Path -LiteralPath $destinationFolder -PathType Container)) {
		New-Item -ItemType Directory -Path $destinationFolder -Force | Out-Null
	}

	$leaf = Split-Path -Path $DestinationPath -Leaf
	$temporaryPath = Join-Path -Path $destinationFolder -ChildPath ".$leaf.$([guid]::NewGuid().ToString('N')).tmp"

	try {
		if ($Layout -eq "Flat") {
			[System.IO.Compression.ZipFile]::CreateFromDirectory($SourcePath, $temporaryPath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
		}
		else {
			$sourceRoot = [System.IO.Path]::GetFullPath($SourcePath).TrimEnd('\', '/')
			$archive = [System.IO.Compression.ZipFile]::Open($temporaryPath, [System.IO.Compression.ZipArchiveMode]::Create)
			try {
				foreach ($file in @(Get-ChildItem -LiteralPath $SourcePath -Recurse -File -Force)) {
					$relative = $file.FullName.Substring($sourceRoot.Length).TrimStart('\', '/').Replace('\', '/')
					[System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, "$RootName/$relative", [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
				}
			}
			finally {
				$archive.Dispose()
			}
		}

		Move-Item -LiteralPath $temporaryPath -Destination $DestinationPath -Force
	}
	catch {
		if (Test-Path -LiteralPath $temporaryPath) {
			Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
		}
		throw
	}

	return $DestinationPath
}
