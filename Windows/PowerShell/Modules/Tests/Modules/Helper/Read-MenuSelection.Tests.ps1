#Requires -Modules Pester

# Drives real menus: a child shell in a hidden console of its own presses keys into its own input
# buffer, answers the menus with them and saves what the screen and the transcript then hold.
# Each key waits until the one before it was read, so the menu repaints between them. Narrow and
# Wide resize the console instead, and Look saves the screen while the menu is still open.
Describe "Read-MenuSelection" -Tag 'Integration' {
	BeforeAll {
		$functions = Join-Path (Get-RepositoryPath).Modules 'Helper\Functions'
		$script:Child = Join-Path $TestDrive 'menus.ps1'
		$resultPath = Join-Path $TestDrive 'result.json'
		$transcriptPath = Join-Path $TestDrive 'transcript.txt'

		Set-Content -LiteralPath $script:Child -Value @'
param($Functions, $ResultPath, $TranscriptPath)
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices; using System.Threading;
public static class MenuKeys {
	[StructLayout(LayoutKind.Explicit)] struct Record {
		[FieldOffset(0)] public ushort Type; [FieldOffset(4)] public int Down; [FieldOffset(8)] public ushort Repeat;
		[FieldOffset(10)] public ushort Key; [FieldOffset(12)] public ushort Scan; [FieldOffset(14)] public ushort Character; [FieldOffset(16)] public uint Control;
	}
	[DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int handle);
	[DllImport("kernel32.dll")] static extern bool WriteConsoleInputW(IntPtr handle, Record[] records, uint count, out uint written);
	[DllImport("kernel32.dll")] static extern bool GetNumberOfConsoleInputEvents(IntPtr handle, out uint count);
	public static void PressInTurn(int[] keys, int[] characters) {
		var thread = new Thread(() => {
			for (var i = 0; i < keys.Length; i++) {
				uint waiting = 0;
				do { Thread.Sleep(80); GetNumberOfConsoleInputEvents(GetStdHandle(-10), out waiting); } while (waiting > 0);
				Thread.Sleep(80);
				if (keys[i] > 0 || characters[i] > 0) { Press(keys[i], characters[i]); }
				else if (keys[i] < 0) { Resize(-keys[i]); Thread.Sleep(500); }
				else { Seen = Read(); }
			}
		});
		thread.IsBackground = true;
		thread.Start();
	}
	public static string[] Seen;
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool ReadConsoleOutputCharacterW(IntPtr handle, [Out] char[] text, uint length, uint position, out uint read);
	static string[] Read() {
		var rows = new string[Console.CursorTop + 1];
		for (var y = 0; y < rows.Length; y++) {
			uint read;
			var text = new char[Console.BufferWidth];
			ReadConsoleOutputCharacterW(GetStdHandle(-11), text, (uint)text.Length, (uint)y << 16, out read);
			rows[y] = new string(text, 0, (int)read).TrimEnd();
		}
		return rows;
	}
	static void Resize(int width) {
		if (width < Console.WindowWidth) { Console.SetWindowSize(width, Console.WindowHeight); Console.SetBufferSize(width, Console.BufferHeight); }
		else { Console.SetBufferSize(width, Console.BufferHeight); Console.SetWindowSize(width, Console.WindowHeight); }
	}
	static void Press(int key, int character) {
		uint written;
		var down = new Record { Type = 1, Down = 1, Repeat = 1, Key = (ushort)key, Character = (ushort)character };
		var up = down; up.Down = 0;
		WriteConsoleInputW(GetStdHandle(-10), new[] { down, up }, 2, out written);
	}
}
"@
foreach ($name in 'Get-ConfigSetting', 'Test-InteractiveSession', 'Test-MenuKeyInput', 'Split-ConsoleText', 'Get-MenuRow', 'Step-MenuState', 'Format-MenuView', 'Resolve-MenuAnswer', 'Read-MenuSelection', 'ProcessGroupRecursive', 'Resolve-Selection') {
	. "$Functions\$name.ps1"
}
$codes = @{ Up = 38, 0; Down = 40, 0; End = 35, 0; Enter = 13, 13; Escape = 27, 27; Space = 32, 32; Right = 39, 0; Left = 37, 0; Tab = 9, 9; Narrow = -40, 0; Wide = -90, 0; Look = 0, 0 }
$abc = 'Alpha', 'Beta', 'Gamma'
$tall = 1..60 | ForEach-Object { "Option $_" }
$long = 1..3 | ForEach-Object { "Long $_$(' word' * 12)" }
$groups = 1..3 | ForEach-Object { @{ "Group $_" = @(1..4 | ForEach-Object { @{ Name = "Item $_"; Url = 'http://localhost' } }) } }
$cases = [ordered]@{
	Single  = @{ Keys = 'Down', 'Down', 'Enter'; Menu = @{ OptionList = $abc } }
	Several = @{ Keys = 'Down', 'Space', 'End', 'Space', 'Enter'; Menu = @{ OptionList = $abc; AllowMultipleSelections = $true } }
	Typed   = @{ Keys = 'Down', '3', 'Enter'; Menu = @{ OptionList = $abc } }
	Empty   = @{ Keys = 'Down', 'Escape', 'Enter'; Menu = @{ OptionList = $abc; AllowEmptyPromptResponse = $true } }
	Confirm = @{ Keys = @('Enter'); Menu = @{ ConfirmationMessage = 'Sure?' } }
	Retry   = @{ Keys = '9', 'Enter', 'Down', 'Enter'; Menu = @{ OptionList = $abc } }
	Tall    = @{ Keys = 'End', 'Up', 'Enter'; Menu = @{ OptionList = $tall } }
	All     = @{ Keys = 'End', 'Up', 'Enter'; Menu = @{ OptionList = $tall }; PageSize = 0 }
	Groups  = @{ Keys = 'Down', 'Right', 'Down', 'Space', 'Left', 'Left', 'Tab', 'Tab', 'Down', 'Look', 'Space', 'Enter'; Menu = @{ GroupsConfig = $groups; AllowMultipleSelections = $true } }
	Regroup = @{ Keys = 'Tab', 'Down', 'Down', 'Escape', 'Down', 'Look', 'Enter'; Menu = @{ GroupsConfig = $groups } }
	Ticked  = @{ Keys = 'Down', 'Space', 'Enter'; Menu = @{ OptionList = $abc; OptionGroups = @(@{ Samples = @(@{ Alpha = 'Alpha' }, @{ Beta = 'Beta' }) }, @{ Gamma = 'Gamma' }); AllowMultipleSelections = $true } }
	Heading = @{ Keys = 'Down', 'Enter', 'Look', 'Down', 'Down', 'Enter'; Menu = @{ OptionList = $abc; OptionGroups = @(@{ Samples = @(@{ Alpha = 'Alpha' }, @{ Beta = 'Beta' }) }, @{ Gamma = 'Gamma' }) } }
	Settled = @{ Keys = 'Down', 'Narrow', 'Look', 'Enter'; Menu = @{ OptionList = $long } }
	Resized = @{ Keys = 'Narrow', 'Down', 'Wide', 'Down', 'Narrow', 'Wide', 'Look', 'Enter'; Menu = @{ OptionList = $long } }
}
$result = [ordered]@{ CanRun = [bool](Test-MenuKeyInput) }
if ($result.CanRun) {
	Start-Transcript -Path $TranscriptPath | Out-Null
	foreach ($name in $cases.Keys) {
		if ($name -eq 'Several') { Stop-Transcript | Out-Null }
		Clear-Host
		$presses = @(foreach ($key in $cases[$name].Keys) {
			if ($codes.ContainsKey($key)) { , $codes[$key] } else { , @(0, [int][char]$key) }
		})
		[MenuKeys]::PressInTurn([int[]]@($presses | ForEach-Object { $_[0] }), [int[]]@($presses | ForEach-Object { $_[1] }))
		$global:Configuration = @{ MenuPageSize = $cases[$name].PageSize }
		$menu = $cases[$name].Menu
		$answer = @(Resolve-Selection @menu | ForEach-Object { if ($_ -is [string]) { $_ } else { $_.Path } })
		$area = [System.Management.Automation.Host.Rectangle]::new(0, 0, [Console]::WindowWidth - 1, [Console]::CursorTop)
		$cells = $Host.UI.RawUI.GetBufferContents($area)
		$screen = for ($y = 0; $y -lt $cells.GetLength(0); $y++) {
			(-join $(for ($x = 0; $x -lt $cells.GetLength(1); $x++) { $cells[$y, $x].Character })).TrimEnd()
		}
		$result[$name] = @{ Answer = $answer; Screen = @($screen); Open = @([MenuKeys]::Seen) }
	}
}
$result | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $ResultPath
'@

		$process = Start-Process -FilePath ([System.Environment]::ProcessPath) -WindowStyle Hidden -PassThru -ArgumentList @(
			'-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$script:Child`"", "`"$functions`"", "`"$resultPath`"", "`"$transcriptPath`"")
		if (-not $process.WaitForExit(60000)) { $process.Kill() }

		$script:Result = if (Test-Path -LiteralPath $resultPath) { Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json }
		$script:Transcript = if (Test-Path -LiteralPath $transcriptPath) { @(Get-Content -LiteralPath $transcriptPath) }
	}

	BeforeEach {
		$script:Result | Should -Not -BeNullOrEmpty -Because 'the child shell answers every menu and saves the result'
		if (-not $script:Result.CanRun) { Set-ItResult -Skipped -Because 'this machine gives a child shell no usable console' }
	}

	It "answers <Expected> in the case <Case>" -ForEach @(
		@{ Case = 'Single'; Expected = @('Beta') }
		@{ Case = 'Several'; Expected = @('Alpha', 'Gamma') }
		@{ Case = 'Typed'; Expected = @('Gamma') }
		@{ Case = 'Confirm'; Expected = @('No') }
		@{ Case = 'Retry'; Expected = @('Alpha') }
		@{ Case = 'Tall'; Expected = @('Option 59') }
		@{ Case = 'All'; Expected = @('Option 59') }
		@{ Case = 'Groups'; Expected = @('1.1', '2') }
		@{ Case = 'Regroup'; Expected = @('1') }
		@{ Case = 'Heading'; Expected = @('Beta') }
		@{ Case = 'Ticked'; Expected = @('Alpha', 'Beta') }
		@{ Case = 'Settled'; Expected = @("Long 1$(' word' * 12)") }
		@{ Case = 'Resized'; Expected = @("Long 2$(' word' * 12)") }
	) {
		@($script:Result.$Case.Answer) | Should -Be $Expected
	}

	It "answers nothing after Escape and Enter where that is allowed" {
		@($script:Result.Empty.Answer | Where-Object { $_ }).Count | Should -Be 0
	}

	It "leaves the list as printed, with the answer behind the prompt" {
		$screen = @($script:Result.Several.Screen) -join "`n"

		$screen | Should -Match '(?m)^ \[1\] Alpha\n \[2\] Beta\n \[3\] Gamma\n\nEnter selection.*: Alpha, Gamma$'
		$screen | Should -Not -Match 'Up/Down|\[x\]|(?m)^>'
	}

	It "leaves the first 15 options of a long list and the number of the others" {
		$screen = @($script:Result.Tall.Screen)

		@($screen | Where-Object { $_ -match '^ \[\d+\] Option \d+$' }).Count | Should -Be 15
		$screen | Should -Contain ' ... 45 more'
		$screen -join "`n" | Should -Not -Match 'above|Up/Down'
	}

	It "leaves a list taller than the window whole when every option is shown" {
		$screen = @($script:Result.All.Screen)

		@($screen | Where-Object { $_ -match '^ \[\d+\] Option \d+$' }).Count | Should -Be 60
		$screen -join "`n" | Should -Not -Match ' more|above|Up/Down'
	}

	It "removes the copy of the list it draws after an error" {
		$screen = @($script:Result.Retry.Screen) -join "`n"

		$screen | Should -Match '(?m)^ \[1\] Alpha\n \[2\] Beta\n \[3\] Gamma\n\nEnter selection.*: 9\n\n=> Invalid selection => \[9\]\n\n  Try again!\n\nEnter selection.*: Alpha$'
		[regex]::Matches($screen, '\[1\] Alpha').Count | Should -Be 1
	}

	It "opens and closes groups in place, and leaves the list as printed" {
		$closed = ' \+ \[1\] Group 1 \(4\)\n \+ \[2\] Group 2 \(4\)\n \+ \[3\] Group 3 \(4\)\n\nEnter'
		$open = @($script:Result.Groups.Open) -join "`n"
		$screen = @($script:Result.Groups.Screen) -join "`n"

		$open | Should -Match '(?m)^ \[ \] \+ \[1\] Group 1 \(4, 1 ticked\)\n>\[ \] \+ \[2\] Group 2 \(4\)\n \[ \] \+ \[3\] Group 3 \(4\)\n\n Up/Down move, Right/Left open/close, Tab all'
		$screen | Should -Match "(?m)^$closed"
		[regex]::Matches($open, 'Group 1').Count | Should -Be 1
		[regex]::Matches($screen, 'Group 1').Count | Should -Be 1
	}

	It "shows the groups as at the start when moving again after Escape" {
		@($script:Result.Regroup.Open) -join "`n" | Should -Match '(?m)^>\+ \[1\] Group 1 \(4\)\n \+ \[2\] Group 2 \(4\)\n \+ \[3\] Group 3 \(4\)\n\n Up/Down'
	}

	It "opens a group of a flat menu with Enter, and says so" {
		$open = @($script:Result.Heading.Open) -join "`n"
		$screen = @($script:Result.Heading.Screen) -join "`n"

		$open | Should -Match '(?m)^>- \[1\] Samples\n     \[1\.1\] Alpha\n     \[1\.2\] Beta\n   \[2\] Gamma\n\n Up/Down move, Right/Left open/close, Tab all, Enter select or open/close'
		$screen | Should -Match '(?m)^ \+ \[1\] Samples \(2\)\n   \[2\] Gamma\n\nEnter selection.*: Beta$'
	}

	It "keeps one copy of the menu when the console is resized, blank lines around the hint" {
		$open = @($script:Result.Resized.Open) -join "`n"

		$open | Should -Match '(?m)^\[Available Options\]\n\n \[1\] Long 1[ word]+\n>\[2\] Long 2[ word]+\n \[3\] Long 3[ word]+\n\n Up/Down move, Enter select\n\nEnter selection.*:$'
		[regex]::Matches($open, 'Long 1|Up/Down|Enter selection').Count | Should -Be 3
	}

	It "repaints for the new width without waiting for a key" {
		$open = @($script:Result.Settled.Open) -join "`n"

		$open | Should -Match '(?m)^>\[1\] Long 1[ word]{1,30}\n \[2\] Long 2[ word]{1,30}\n \[3\] Long 3[ word]{1,30}\n\n*\n Up/Down'
	}

	It "leaves one list and one prompt after a resize" {
		$screen = @($script:Result.Resized.Screen) -join "`n"

		[regex]::Matches($screen, 'Long 1').Count | Should -Be 1
		[regex]::Matches($screen, 'Enter selection').Count | Should -Be 1
		$screen | Should -Not -Match 'Up/Down|(?m)^>'
	}

	It "puts the menu and its answer into the transcript once" {
		@($script:Transcript | Where-Object { $_ -match '\[1\] Alpha' }).Count | Should -Be 1
		@($script:Transcript | Where-Object { $_ -match 'Enter selection by number or name: Beta' }).Count | Should -Be 1
		@($script:Transcript | Where-Object { $_ -match 'Up/Down' }).Count | Should -Be 0
	}
}
