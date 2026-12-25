#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Set-WindowPosition.ps1"
	. (Join-Path $ModuleRoot "Tests\Modules\Support\TestWindow.ps1")

	$script:TestWindow = New-TestWindow
}

AfterAll {
	if ($script:TestWindow) { $script:TestWindow.Dispose() }
}

Describe "Set-WindowPosition" {
	BeforeEach {
		$script:WindowModuleDelays = @{ WindowRestoreMs = 1; WindowPositionMs = 1 }
		Mock Start-Sleep { }
	}

	It "returns false when window cannot be positioned" {
		$result = Set-WindowPosition -WindowHandle ([IntPtr]::Zero) -X 0 -Y 0 -Width 800 -Height 600

		$result | Should -BeFalse
	}

	It "skips every settle sleep for a window already in the normal show state" {
		$result = Set-WindowPosition -WindowHandle $script:TestWindow.Handle -X 140 -Y 150 -Width 500 -Height 350

		$result | Should -BeTrue
		# Already-normal window: no restore settle is needed, and the fixed
		# post-SetWindowPos delay is gone (callers verify or settle themselves) -
		# the previous behavior paid 2x25ms on EVERY call in the positioning pipeline.
		Should -Invoke Start-Sleep -Times 0

		$rect = New-Object WindowModule.RECT
		[void][WindowModule.Native]::GetWindowRect($script:TestWindow.Handle, [ref]$rect)
		$rect.Left, $rect.Top, $rect.Right, $rect.Bottom | Should -Be @(140, 150, 640, 500)
	}
}
