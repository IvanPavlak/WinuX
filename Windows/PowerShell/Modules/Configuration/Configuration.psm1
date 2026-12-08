$script:ConfigurationPath = Join-Path $PSScriptRoot "..\..\Configuration.psd1"
$script:LayoutsPath = Join-Path $PSScriptRoot "..\Window\Layouts"

# Every file of the Functions folder, each exported - through the loader all modules share
# (Helper\Import-FunctionFiles.ps1), which reads them from one cached bundle when it can.
. (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Helper\Import-FunctionFiles.ps1") -Module $PSScriptRoot
