# Ensure the Logging module is available. The profile imports it before Bootstrap, but the
# cold-start path (Install-Bootstrap.ps1) imports this module by full path before the profile
# runs, so Bootstrap's functions would otherwise have no Write-Log* available. Import it from
# the sibling Logging directory when it isn't already loaded.
if (-not (Get-Module -Name Logging)) {
	$LoggingModulePath = Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Logging"
	if (Test-Path $LoggingModulePath) {
		Import-Module -Name $LoggingModulePath -Force -Global -ErrorAction SilentlyContinue
	}
}

# Every file of the Functions folder, each exported - through the loader all modules share
# (Helper\Import-FunctionFiles.ps1), which reads them from one cached bundle when it can.
. (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Helper\Import-FunctionFiles.ps1") -Module $PSScriptRoot
