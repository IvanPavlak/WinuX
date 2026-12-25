#Requires -Modules Pester

BeforeAll {
	$script:ModuleRoot = (Get-RepositoryPath).Modules
	$script:Native = Join-Path $script:ModuleRoot 'Window\WindowNative.cs'
	$script:TestWindow = Join-Path $script:ModuleRoot 'Tests\Modules\Support\TestWindow.ps1'
	if (-not ('WinuXTests.TestDesktop' -as [type])) {
		Add-Type -Path (Join-Path $script:ModuleRoot 'Tests\TestDesktop.cs') -ErrorAction Stop
	}
	$script:Desktop = [WinuXTests.TestDesktop]::new("WinuXTests_$([guid]::NewGuid().ToString('N'))")
	$script:Output = Join-Path $TestDrive 'out.txt'
	$script:Errors = Join-Path $TestDrive 'err.txt'
}

AfterAll {
	if ($script:Desktop) { $script:Desktop.Dispose() }
}

# Real processes on a real second desktop.
Describe "TestDesktop" -Tag 'Integration' {
	It "keeps the windows of its processes and those of this desktop apart" {
		$ready = Join-Path $TestDrive 'ready'
		$done = Join-Path $TestDrive 'done'
		$child = Join-Path $TestDrive 'child.ps1'
		Set-Content -LiteralPath $child -Value @"
Add-Type -Path '$script:Native'
. '$script:TestWindow'
`$window = New-TestWindow -Title 'Over there'
[WindowModule.Native]::GetAllWindows().Title
Set-Content -LiteralPath '$ready' -Value 1
for (`$i = 0; `$i -lt 300 -and -not (Test-Path -LiteralPath '$done'); `$i++) { Start-Sleep -Milliseconds 100 }
"@
		. $script:TestWindow
		$window = New-TestWindow -Title 'Over here'
		$process = $script:Desktop.Start((Join-Path $PSHOME 'pwsh.exe'), "-NoProfile -File `"$child`"", "$TestDrive", $script:Output, $script:Errors)
		try {
			for ($i = 0; $i -lt 300 -and -not (Test-Path -LiteralPath $ready) -and -not $process.HasExited; $i++) { Start-Sleep -Milliseconds 100 }
			$here = @([WindowModule.Native]::GetAllWindows().Title)
		}
		finally {
			Set-Content -LiteralPath $done -Value 1
			if (-not $process.WaitForExit(30000)) { $process.Kill() }
			$window.Dispose()
		}

		Get-Content -LiteralPath $script:Errors | Should -BeNullOrEmpty
		@(Get-Content -LiteralPath $script:Output) | Should -Be @('Over there')
		$here | Should -Contain 'Over here'
		$here | Should -Not -Contain 'Over there'
	}

	It "is where the worker that runs this test was started" {
		if ($env:GITHUB_ACTIONS) { Set-ItResult -Skipped -Because "-CI stays on the runner's own desktop"; return }
		if (-not ('TestDesktopProbe.User32' -as [type])) {
			Add-Type -Namespace TestDesktopProbe -Name User32 -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
[DllImport("user32.dll")] public static extern IntPtr GetThreadDesktop(uint threadId);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool GetUserObjectInformationW(IntPtr handle, int index, System.Text.StringBuilder info, int bytes, out int needed);
'@
		}
		$name = [System.Text.StringBuilder]::new(256)
		$needed = 0
		# 2 is UOI_NAME.
		$desktop = [TestDesktopProbe.User32]::GetThreadDesktop([TestDesktopProbe.User32]::GetCurrentThreadId())
		[TestDesktopProbe.User32]::GetUserObjectInformationW($desktop, 2, $name, 512, [ref]$needed) | Should -BeTrue

		"$name" | Should -BeLike 'WinuXTests_*' -Because 'a local run must not reach the desktop somebody works on'
	}

	It "returns the output, the errors and the exit code of a process that ends at once" {
		$process = $script:Desktop.Start("$env:SystemRoot\System32\cmd.exe", '/c "echo out& echo err 1>&2& exit 3"', "$TestDrive", $script:Output, $script:Errors)
		$process.WaitForExit(30000) | Should -BeTrue

		$process.ExitCode | Should -Be 3
		(Get-Content -LiteralPath $script:Output -Raw).Trim() | Should -Be 'out'
		(Get-Content -LiteralPath $script:Errors -Raw).Trim() | Should -Be 'err'
	}
}
