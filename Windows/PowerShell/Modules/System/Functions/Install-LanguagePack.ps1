function Install-LanguagePack {
	<#
	.SYNOPSIS
		Installs a Windows language pack through Windows PowerShell.

	.DESCRIPTION
		Runs `Install-Language` for the language in Windows PowerShell (powershell.exe), not in the
		calling session: a packaged (Store or MSIX) PowerShell 7 is refused by the language
		installer with "Access is denied" even when elevated, while Windows PowerShell is not.
		The call waits for the install, which downloads the pack and can take many minutes, and
		shows no progress. Requires administrator privileges; the caller checks them.

		Throws when Windows PowerShell is missing, when the install does not finish within
		-TimeoutSeconds, or when it fails; the message carries what the installer reported.

	.PARAMETER Language
		The language tag to install (e.g. "en-US").

	.PARAMETER TimeoutSeconds
		Longest wait for the install to finish. Default 3600.

	.EXAMPLE
		Install-LanguagePack -Language "en-US"
		Installs the English (United States) language pack.

	.EXAMPLE
		Install-LanguagePack -Language "de-DE" -TimeoutSeconds 1800
		Installs the German pack, giving up after 30 minutes.
	#>
	[CmdletBinding()]
	param (
		[Parameter(Mandatory = $true)]
		[ValidatePattern('^[A-Za-z0-9-]+$')]
		[string]$Language,

		[Parameter()]
		[ValidateRange(1, 3600)]
		[int]$TimeoutSeconds = 3600
	)

	$windowsPowerShell = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
	if (-not (Test-Path -Path $windowsPowerShell)) {
		throw "Windows PowerShell was not found at [$windowsPowerShell]"
	}

	# Progress is silenced: with its streams redirected, Windows PowerShell would write it as XML.
	$command = "`$ProgressPreference = 'SilentlyContinue'; try { Install-Language -Language '$Language' -ErrorAction Stop | Out-Null; exit 0 } catch { [Console]::Error.WriteLine(`$_.Exception.Message); exit 1 }"
	$result = Invoke-ProcessWithTimeout -FilePath $windowsPowerShell -ArgumentList "-NoProfile", "-NonInteractive", "-Command", $command -TimeoutSeconds $TimeoutSeconds

	if ($result.TimedOut) {
		throw "The install of [$Language] did not finish within $TimeoutSeconds seconds"
	}
	if ($result.ExitCode -ne 0) {
		$reported = (@($result.Output) -join ' ').Trim()
		if ([string]::IsNullOrWhiteSpace($reported)) { $reported = "exit code $($result.ExitCode)" }
		throw $reported
	}
}
