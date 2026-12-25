#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	# Compile the native layer exactly as Window.psm1 does; the probe is a static call.
	if (-not ([System.Management.Automation.PSTypeName]'WindowModule.Native').Type) {
		Add-Type -TypeDefinition (Get-Content -Path (Join-Path $ModuleRoot "Window\WindowNative.cs") -Raw) -Language CSharp -ErrorAction Stop
	}

	. "$FunctionsPath\Test-WindowExists.ps1"

	# A real window owned by this process, never shown: an app that closed to the tray.
	Add-Type -AssemblyName System.Windows.Forms
	$script:HiddenForm = New-Object System.Windows.Forms.Form
	$script:HiddenForm.ShowInTaskbar = $false
	$script:HiddenHandle = $script:HiddenForm.Handle
}

AfterAll {
	if ($script:HiddenForm) { $script:HiddenForm.Dispose() }
}

Describe "Test-WindowExists" {
	It "is true for a hidden window of the process" {
		Test-WindowExists -Handle $script:HiddenHandle -ProcessId $PID | Should -BeTrue
	}

	It "is false when the window belongs to another process by now" {
		Test-WindowExists -Handle $script:HiddenHandle -ProcessId ($PID + 1) | Should -BeFalse
	}

	It "is false for a zero handle and for one no window owns" {
		Test-WindowExists -Handle ([IntPtr]::Zero) -ProcessId $PID | Should -BeFalse
		Test-WindowExists -Handle ([IntPtr]424243) -ProcessId $PID | Should -BeFalse
	}
}
