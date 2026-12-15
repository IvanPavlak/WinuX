#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Window\Functions\Send-KeyStroke.ps1"
	. "$ModuleRoot\Window\Functions\Ensure-WindowsFormsLoaded.ps1"
	. "$ModuleRoot\Window\Functions\Confirm-WindowForeground.ps1"
}

Describe "Send-KeyStroke" {
	# A real keystroke would go to whatever window has focus, so no test lets one through.
	It "requires the key sequence to send" {
		(Get-Command Send-KeyStroke).Parameters['KeySequence'].Attributes.Mandatory | Should -Contain $true
	}

	It "loads Windows Forms before sending" {
		Mock Ensure-WindowsFormsLoaded { throw 'stopped before sending' }

		{ Send-KeyStroke -KeySequence '^+{PGUP}' } | Should -Throw '*stopped before sending*'
		Should -Invoke Ensure-WindowsFormsLoaded -Times 1 -Exactly
	}

	It "sends nothing and returns false when its window cannot be brought to the front" {
		Mock Write-LogDebug { }
		Mock Confirm-WindowForeground { $false }
		Mock Ensure-WindowsFormsLoaded { throw 'a key would have been sent' }

		Send-KeyStroke -KeySequence '^+r' -WindowHandle ([IntPtr]10) | Should -BeFalse
		Should -Invoke Ensure-WindowsFormsLoaded -Times 0
		Should -Invoke Confirm-WindowForeground -Times 1 -Exactly -ParameterFilter { $WindowHandle -eq [IntPtr]10 }
	}

	It "confirms its window before sending, when one is given" {
		Mock Confirm-WindowForeground { $true }
		Mock Ensure-WindowsFormsLoaded { throw 'stopped before sending' }

		{ Send-KeyStroke -KeySequence '^+r' -WindowHandle ([IntPtr]10) } | Should -Throw '*stopped before sending*'
		Should -Invoke Confirm-WindowForeground -Times 1 -Exactly
	}

	It "confirms nothing when no window is given" {
		Mock Confirm-WindowForeground { $false }
		Mock Ensure-WindowsFormsLoaded { throw 'stopped before sending' }

		{ Send-KeyStroke -KeySequence '^+r' } | Should -Throw '*stopped before sending*'
		Should -Invoke Confirm-WindowForeground -Times 0
	}
}