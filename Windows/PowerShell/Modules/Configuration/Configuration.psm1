$script:ConfigurationPath = Join-Path $PSScriptRoot "..\..\Configuration.psd1"
$script:LayoutsPath = Join-Path $PSScriptRoot "..\Window\Layouts"

$ModulesPath = Join-Path -Path $PSScriptRoot -ChildPath "\Functions"
$Functions = Get-ChildItem -Path (Join-Path $ModulesPath "*.ps1")
# One cached bundle instead of a file at a time (about 7-8 ms each) - see Get-FunctionFileBundle
# (Helper). It falls back to the files themselves, so the module loads without the cache too.
. (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath "Helper\Functions\Get-FunctionFileBundle.ps1")
foreach ($FunctionFile in (Get-FunctionFileBundle -File $Functions -Name (Split-Path -Path $PSScriptRoot -Leaf) -Source (Split-Path -Path $PSScriptRoot -Parent))) {
	. $FunctionFile
}
$Functions | ForEach-Object {
	$FunctionName = $_.BaseName
	Export-ModuleMember -Function $FunctionName
}
