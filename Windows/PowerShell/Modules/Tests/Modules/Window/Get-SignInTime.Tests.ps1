#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	# Compile the native layer exactly as Window.psm1 does; the probe is a static call.
	if (-not ([System.Management.Automation.PSTypeName]'WindowModule.Native').Type) {
		Add-Type -TypeDefinition (Get-Content -Path (Join-Path $ModuleRoot "Window\WindowNative.cs") -Raw) -Language CSharp -ErrorAction Stop
	}

	. "$FunctionsPath\Get-SignInTime.ps1"
}

Describe "Get-SignInTime" {
	It "returns a time in the past, in UTC" {
		$signedIn = Get-SignInTime

		$signedIn | Should -BeLessThan ([datetime]::UtcNow)
		$signedIn.Kind | Should -Be ([DateTimeKind]::Utc)
	}

	It "is what Windows reports for this session, when it reports one" {
		$reported = [WindowModule.Native]::GetSessionLogonTimeUtc()
		if (-not $reported) {
			Set-ItResult -Skipped -Because "Windows reports no sign-in time for this session"
			return
		}

		Get-SignInTime -BootTime ([datetime]::UtcNow.AddYears(-5)) | Should -Be $reported
	}
}
