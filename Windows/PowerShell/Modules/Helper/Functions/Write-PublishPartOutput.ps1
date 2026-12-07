function Write-PublishPartOutput {
	<#
	.SYNOPSIS
		Writes one built part into its place in the package folder.

	.DESCRIPTION
		Helper of Publish-Project, called only after every check of the part passed. The target
		comes from Resolve-PublishPackageLayout:
		- Zip    : New-PublishArchive writes the zip under a temporary name and moves it into place
		- Folder : the files are copied into a temporary folder next to the target, then the old
		           target folder is replaced by it
		- Root   : the files are copied straight into the package folder (the caller has already
		           cleared the previous files of this part)

		Returns the written path.

	.PARAMETER SourcePath
		The folder holding the built part (publish staging folder or UI build output).

	.PARAMETER Target
		The part target (Kind, Path, Leaf, ZipRoot) from Resolve-PublishPackageLayout.

	.PARAMETER ZipLayout
		Flat (default) or Wrapped; used by the Zip kind only.

	.EXAMPLE
		Write-PublishPartOutput -SourcePath $staging -Target $layout.Api -ZipLayout Flat
		Writes my-client-test-api.zip into the package folder.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter(Mandatory = $true)]
		[string]$SourcePath,

		[Parameter(Mandatory = $true)]
		[pscustomobject]$Target,

		[Parameter()]
		[ValidateSet("Flat", "Wrapped")]
		[string]$ZipLayout = "Flat"
	)

	if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
		throw "Cannot write [$SourcePath]: the folder does not exist."
	}

	$sourceContents = Join-Path -Path ([WildcardPattern]::Escape($SourcePath)) -ChildPath "*"

	switch ($Target.Kind) {
		"Zip" {
			return New-PublishArchive -SourcePath $SourcePath -DestinationPath $Target.Path -Layout $ZipLayout -RootName $Target.ZipRoot
		}
		"Folder" {
			$parent = Split-Path -Path $Target.Path -Parent
			if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
				New-Item -ItemType Directory -Path $parent -Force | Out-Null
			}

			$temporaryPath = Join-Path -Path $parent -ChildPath ".$($Target.Leaf).$([guid]::NewGuid().ToString('N')).tmp"
			try {
				New-Item -ItemType Directory -Path $temporaryPath -Force | Out-Null
				Copy-Item -Path $sourceContents -Destination $temporaryPath -Recurse -Force -ErrorAction Stop

				if (Test-Path -LiteralPath $Target.Path) {
					Remove-Item -LiteralPath $Target.Path -Recurse -Force -ErrorAction Stop
				}
				Rename-Item -LiteralPath $temporaryPath -NewName $Target.Leaf -ErrorAction Stop
			}
			catch {
				if (Test-Path -LiteralPath $temporaryPath) {
					Remove-Item -LiteralPath $temporaryPath -Recurse -Force -ErrorAction SilentlyContinue
				}
				throw
			}
			return $Target.Path
		}
		"Root" {
			if (-not (Test-Path -LiteralPath $Target.Path -PathType Container)) {
				New-Item -ItemType Directory -Path $Target.Path -Force | Out-Null
			}
			Copy-Item -Path $sourceContents -Destination $Target.Path -Recurse -Force -ErrorAction Stop
			return $Target.Path
		}
		default {
			throw "Unknown part target kind [$($Target.Kind)]."
		}
	}
}
