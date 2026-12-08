function Get-FunctionFileBundle {
	<#
	.SYNOPSIS
		Returns the files a module loader (or the profile) should dot-source for a set of function
		files: one cached bundle of all of them when it can, the files themselves otherwise.

	.DESCRIPTION
		Dot-sourcing each Functions\*.ps1 file of a module on its own costs about 7-8 ms per file
		whatever its size (opening, parsing and scanning a script is a per-file cost). Joined into
		one file, a module of 80 files loads several times faster. This function keeps that joined
		file - the bundle - in the cache folder of the checkout (Get-WinuXCachePath) and returns its
		path, so a loader does

		  Get-FunctionFileBundle -File $files -Name Logging -Source $modules | ForEach-Object { . $_ }

		and gets either the bundle or, when anything is in the way, exactly the files themselves.
		Dot-sourcing has to stay with the caller: a file dot-sourced inside this function would
		define its functions in this function's scope. The one caller that does it for every module
		and for every startup stage of the profile is the script Helper\Import-FunctionFiles.ps1,
		which they dot-source in one line each.

		The bundle is rebuilt whenever its key changes. The key is a SHA-256 over the name, length
		and last-write time of every file, in order, and of this function's own file, so adding,
		removing, renaming or editing a file - or a new version of this function - rebuilds it. The
		key is the bundle's first line, so checking a fresh bundle reads one line.

		In the bundle each file keeps its text, with one change: $PSScriptRoot is replaced by
		$('<that file's folder>'), a subexpression that yields the folder the file really lives in,
		so a function that locates the repository from its own folder (Get-RepositoryPath
		-StartPath $PSScriptRoot) finds the same place it finds when dot-sourced on its own. The
		subexpression works both bare and inside a double-quoted string.

		A bundle is written to a temporary file in the same folder and moved over the old one in one
		step, so shells starting together (a workspace opening several tabs, parallel test workers)
		never read a half-written bundle; the last writer wins with identical content.

		The files themselves are returned, unbundled, when:
		- WINUX_NO_MODULE_CACHE is 1 (debugging: error positions, breakpoints and code coverage then
		  point at the real files instead of the bundle);
		- there is at most one file (nothing to join);
		- the bundle cannot be read or written (a read-only or full profile folder);
		- the joined text does not parse - a file holding the variable's name inside a
		  single-quoted string would be changed by the rewrite, and such a bundle is never written
		  or loaded.

		The accepted cost of bundling: an error raised inside a bundled function reports the bundle
		file and its line, not the source file. Each file's section in the bundle starts with a
		`# ---- <file name>` line to find it.

	.PARAMETER File
		The function files to bundle, in the order they are dot-sourced (FileInfo objects, as
		Get-ChildItem returns them, or paths).

	.PARAMETER Name
		The bundle's name - the module's name, or a profile stage's - which names its file
		(Bundles\<Name>.ps1 in the cache folder).

	.PARAMETER Source
		The folder whose cache folder holds the bundle, normally the Modules folder of the
		checkout, so every checkout keeps bundles of its own.

	.PARAMETER CacheRoot
		The folder all caches live under. Defaults to Get-WinuXCachePath's own default; a parameter
		so tests can point it at a temporary folder.

	.OUTPUTS
		[string[]] - the path of the bundle, or the paths of the files themselves.

	.EXAMPLE
		foreach ($file in (Get-FunctionFileBundle -File (Get-ChildItem "$PSScriptRoot\Functions\*.ps1") -Name MyModule -Source (Split-Path $PSScriptRoot -Parent))) { . $file }
		Loads MyModule's functions from one bundle file.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter(Mandatory = $true)]
		[AllowEmptyCollection()]
		[object[]]$File,

		[Parameter(Mandatory = $true)]
		[ValidatePattern('^[A-Za-z0-9._-]+$')]
		[string]$Name,

		[Parameter(Mandatory = $true)]
		[ValidateNotNullOrEmpty()]
		[string]$Source,

		[Parameter()]
		[string]$CacheRoot
	)

	$items = @(foreach ($entry in $File) {
			if ($entry -is [System.IO.FileInfo]) { [System.IO.FileInfo]::new($entry.FullName) } elseif ($entry) { [System.IO.FileInfo]::new([string]$entry) }
		})
	$paths = [string[]]@($items | ForEach-Object { $_.FullName })

	if ($env:WINUX_NO_MODULE_CACHE -eq "1" -or $items.Count -le 1) {
		return $paths
	}

	try {
		# The key: every input file, then this function's own file (a new bundle format rebuilds).
		# Its own file is found from its folder, which stays the source folder inside a bundle too,
		# so a copy loaded from the Helper bundle computes the same key as the file itself.
		$keyText = [System.Text.StringBuilder]::new()
		$keyItems = @($items) + @([System.IO.FileInfo]::new((Join-Path $PSScriptRoot "Get-FunctionFileBundle.ps1")))
		foreach ($item in $keyItems) {
			[void]$keyText.Append($item.FullName).Append('|').Append($item.Length).Append('|').Append($item.LastWriteTimeUtc.Ticks).Append("`n")
		}
		$hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($keyText.ToString()))
		$header = "# WinuX function bundle $([System.Convert]::ToHexString($hash))"

		# The Function: drive, not Get-Command: a lookup by name autoloads Helper, so a module loader
		# running this would import a second Helper beside the one being imported.
		if (-not (Test-Path -LiteralPath Function:\Get-WinuXCachePath)) {
			. (Join-Path $PSScriptRoot "Get-WinuXCachePath.ps1")
		}
		$cacheArguments = @{ Name = "Bundles\$Name.ps1"; Source = $Source }
		if ($CacheRoot) { $cacheArguments.Root = $CacheRoot }
		$bundle = Get-WinuXCachePath @cacheArguments

		if ([System.IO.File]::Exists($bundle)) {
			$reader = [System.IO.StreamReader]::new($bundle)
			try { $firstLine = $reader.ReadLine() } finally { $reader.Dispose() }
			if ($firstLine -ceq $header) { return [string[]]@($bundle) }
		}

		# The pattern is assembled from two halves so this file, which is bundled too, never holds
		# the variable's name inside a string the rewrite would change.
		$pattern = '(?i)\$PSScript' + 'Root\b'
		$text = [System.Text.StringBuilder]::new()
		[void]$text.Append($header).Append("`r`n")
		foreach ($item in $items) {
			# The replacement text is $('<folder>'), quotes doubled for the single-quoted literal and
			# every $ doubled because $ is special in a .NET replacement string.
			$replacement = ("`$('" + $item.DirectoryName.Replace("'", "''") + "')").Replace('$', '$$')
			$content = [System.IO.File]::ReadAllText($item.FullName)
			$content = [regex]::Replace($content, $pattern, $replacement)
			[void]$text.Append("# ---- $($item.Name)`r`n").Append($content).Append("`r`n")
		}

		# A rewrite that broke the code (the variable's name inside a single-quoted string, say)
		# must never be loaded: a bundle that does not parse is not written, and the files are
		# dot-sourced as they are.
		$parseErrors = $null
		$null = [System.Management.Automation.Language.Parser]::ParseInput($text.ToString(), [ref]$null, [ref]$parseErrors)
		if ($parseErrors -and $parseErrors.Count -gt 0) {
			return $paths
		}

		$directory = Split-Path -Path $bundle -Parent
		[void][System.IO.Directory]::CreateDirectory($directory)
		$temporary = "$bundle.$PID.tmp"
		try {
			[System.IO.File]::WriteAllText($temporary, $text.ToString(), [System.Text.UTF8Encoding]::new($true))
			[System.IO.File]::Move($temporary, $bundle, $true)
		}
		finally {
			if ([System.IO.File]::Exists($temporary)) { [System.IO.File]::Delete($temporary) }
		}
		return [string[]]@($bundle)
	}
	catch {
		return $paths
	}
}
