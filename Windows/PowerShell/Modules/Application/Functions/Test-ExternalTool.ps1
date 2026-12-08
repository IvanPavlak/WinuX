function Test-ExternalTool {
	<#
	.SYNOPSIS
		Tells whether an external program is on PATH.

	.DESCRIPTION
		Returns $true when -Name resolves to a program or a script shim on PATH (an
		application or an external script, such as `scoop.ps1`). A PowerShell function or an
		alias of the same name does not count: the question is whether the tool is installed.

	.PARAMETER Name
		The executable name, without a path (for example "yt-dlp").

	.OUTPUTS
		[bool]

	.EXAMPLE
		Test-ExternalTool -Name yt-dlp
		$true when yt-dlp is installed and on PATH.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateNotNullOrEmpty()]
		[string]$Name
	)

	return $null -ne (Get-Command -Name $Name -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1)
}
