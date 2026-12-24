#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. (Join-Path $ModuleRoot "Window\Functions\Send-FancyZonesDragAnnouncement.ps1")

	# Compile the native layer exactly as Window.psm1 does.
	if (-not ([System.Management.Automation.PSTypeName]'WindowModule.Native').Type) {
		$nativePath = Join-Path $ModuleRoot "Window\WindowNative.cs"
		$nativeCode = Get-Content -Path $nativePath -Raw
		Add-Type -TypeDefinition $nativeCode -Language CSharp -ErrorAction Stop
	}
}

Describe "Send-FancyZonesDragAnnouncement" {
	# NOTE: no test announces a drag. The point lies outside every real screen, where the native
	# helper returns before it touches the cursor or a window.

	It "exposes the native entry point" {
		[WindowModule.Native].GetMethod('AnnounceWindowDrags') | Should -Not -BeNullOrEmpty
	}

	It "accepts an empty window list" {
		@(Send-FancyZonesDragAnnouncement -WindowHandle @() -X 0 -Y 0).Count | Should -Be 0
	}

	It "confirms nothing and leaves the cursor alone for a point outside every monitor" {
		# Without the native guard Windows would clamp the cursor to a screen corner and leave it
		# there. Three tries, so a mouse moved during the test does not fail it.
		$cursorStayed = $false
		for ($try = 0; $try -lt 3 -and -not $cursorStayed; $try++) {
			$before = New-Object WindowModule.POINT
			$after = New-Object WindowModule.POINT
			[void][WindowModule.Native]::GetCursorPos([ref]$before)
			$confirmed = @(Send-FancyZonesDragAnnouncement -WindowHandle @([IntPtr]11) -X 900000 -Y 900000 -TimeoutMs 10)
			[void][WindowModule.Native]::GetCursorPos([ref]$after)

			$confirmed.Count | Should -Be 0
			$cursorStayed = $before.X -eq $after.X -and $before.Y -eq $after.Y
		}
		$cursorStayed | Should -BeTrue
	}
}
