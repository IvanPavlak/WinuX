# Loads function files into the scope of whoever dot-sources this script - the one loader every
# module (.psm1) and every startup stage of the profile shares, so none of them repeats the
# Get-ChildItem / Get-FunctionFileBundle / dot-source / export sequence.
#
#   A module, as the whole body of its .psm1 - every file of its Functions folder, each exported:
#     . (Join-Path (Split-Path $PSScriptRoot -Parent) "Helper\Import-FunctionFiles.ps1") -Module $PSScriptRoot
#
#   The profile, for the few functions one stage needs, without importing their module:
#     . $ImportFunctionFiles -Bundle "ProfilePowerPlan" -From "System" -Function "Get-ChassisType", "Test-PowerPlan"
#
# The files are read through Get-FunctionFileBundle (Helper): one cached bundle instead of one file
# at a time (about 7-8 ms each), or the files themselves when the cache cannot be used, so loading
# never depends on it.
#
# It has to be a script that is dot-sourced, not a function: a function has a scope of its own, and
# what it dot-sources is gone when it returns. A dot-sourced script runs in the caller's scope, so
# the functions land in the module or in the profile's session. For the same reason its parameters
# and its one working variable are variables of the caller: they carry names nothing else uses
# (the short names are aliases) and are removed at the end, and the dot-sourcing itself runs
# inside ForEach-Object, which adds no variable.
param(
	# The root folder of a module: load and export every file of its Functions folder.
	[Alias('Module')]
	[string]$WinuXLoaderModule,

	# The name of the bundle for a group of files named with -From and -Function.
	[Alias('Bundle')]
	[string]$WinuXLoaderBundle,

	# The module whose Functions folder the -Function files are in.
	[Alias('From')]
	[string]$WinuXLoaderFrom,

	# The functions to load, by name.
	[Alias('Function')]
	[string[]]$WinuXLoaderFunction
)

# The Function: drive, not Get-Command: a lookup by name would autoload Helper, and a module loader
# must not import a second module just to load itself.
if (-not (Test-Path -LiteralPath Function:\Get-FunctionFileBundle)) {
	. (Join-Path $PSScriptRoot "Functions\Get-FunctionFileBundle.ps1")
}

if ($WinuXLoaderModule) {
	$WinuXLoaderFiles = @(Get-ChildItem -Path (Join-Path $WinuXLoaderModule "Functions\*.ps1"))
	Get-FunctionFileBundle -File $WinuXLoaderFiles -Name (Split-Path -Path $WinuXLoaderModule -Leaf) -Source (Split-Path -Path $PSScriptRoot -Parent) | ForEach-Object { . $_ }
	if ($WinuXLoaderFiles.Count -gt 0) {
		Export-ModuleMember -Function $WinuXLoaderFiles.BaseName
	}
}
else {
	$WinuXLoaderFiles = @($WinuXLoaderFunction.ForEach({ Join-Path (Split-Path -Path $PSScriptRoot -Parent) "$WinuXLoaderFrom\Functions\$_.ps1" }))
	Get-FunctionFileBundle -File $WinuXLoaderFiles -Name $WinuXLoaderBundle -Source (Split-Path -Path $PSScriptRoot -Parent) | ForEach-Object { . $_ }
}

Remove-Variable -Name WinuXLoaderModule, WinuXLoaderBundle, WinuXLoaderFrom, WinuXLoaderFunction, WinuXLoaderFiles
