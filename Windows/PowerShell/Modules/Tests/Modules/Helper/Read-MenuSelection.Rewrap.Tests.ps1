#Requires -Modules Pester

# Windows Terminal rewraps the lines on the screen when its width changes, which a hidden console
# does not. These menus run on a small stand-in that does, with the keys and sizes queued up front.
# Look keeps a copy of the window while the menu waits for the next key.
Describe "Read-MenuSelection in a terminal that rewraps lines" -Tag 'Unit' {
	BeforeAll {
		$functions = Join-Path (Get-RepositoryPath).Modules 'Helper\Functions'
		foreach ($name in 'Split-ConsoleText', 'Get-MenuRow', 'Step-MenuState', 'Format-MenuView') {
			. (Join-Path $functions "$name.ps1")
		}

		if (-not ('RewrapScreen' -as [type])) {
			Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.Linq; using System.Text;
public class RewrapEvent { public ConsoleKeyInfo Key; public int Width, Height; public bool Look; }
public static class RewrapScreen {
	class Row { public StringBuilder Text = new StringBuilder(); public bool Wraps; }
	static List<Row> rows; static int x, y, top; static bool isFull, isReading;
	public static int WindowWidth, WindowHeight; public static string Seen; public static Encoding OutputEncoding = Encoding.Latin1;
	public static Queue<RewrapEvent> Events = new Queue<RewrapEvent>();
	public static int CursorTop { get { return y - top; } }
	public static int CursorLeft { get { return x; } }
	public static void Reset(int width, int height) {
		WindowWidth = width; WindowHeight = height; rows = new List<Row> { new Row() };
		x = y = top = 0; isFull = isReading = false; Seen = null; Events.Clear();
	}
	public static string Window() { return string.Join("\n", rows.Skip(top).Take(WindowHeight).Select(r => r.Text.ToString().TrimEnd())); }
	static void Fill() { while (rows.Count <= y) { rows.Add(new Row()); } if (y - top >= WindowHeight) { top = y - WindowHeight + 1; } }
	public static void SetCursorPosition(int left, int row) {
		if (row < 0 || row >= WindowHeight) { throw new ArgumentOutOfRangeException("row"); }
		x = left; y = top + row; isFull = false; Fill();
	}
	public static void Write(string text) {
		for (var i = 0; i < text.Length; i++) {
			var c = text[i];
			if (c == '\x1b') {
				var end = i + 2; while (!char.IsLetter(text[end])) { end++; }
				if (text[end] == 'K') { rows[y].Text.Clear(); rows[y].Wraps = false; }
				if (text[end] == 'J') { if (rows[y].Text.Length > x) { rows[y].Text.Length = x; } rows[y].Wraps = false; rows.RemoveRange(y + 1, rows.Count - y - 1); }
				i = end; continue;
			}
			if (c == '\r') { x = 0; isFull = false; continue; }
			if (c == '\n') { y++; Fill(); isFull = false; continue; }
			if (isFull) { rows[y].Wraps = true; y++; Fill(); x = 0; isFull = false; rows[y].Text.Clear(); rows[y].Wraps = false; }
			var row = rows[y].Text; while (row.Length <= x) { row.Append(' '); }
			row[x] = c; if (x == WindowWidth - 1) { isFull = true; } else { x++; }
		}
	}
	static void Resize(int width, int height) {
		var rewrapped = new List<Row>(); int newY = 0, newX = 0;
		for (var i = 0; i < rows.Count; i++) {
			var line = new StringBuilder(); var cursor = -1;
			while (true) {
				if (i == y) { cursor = line.Length + x + (isFull ? 1 : 0); }
				line.Append(rows[i].Text);
				if (!rows[i].Wraps || i + 1 >= rows.Count) { break; }
				i++;
			}
			// As the terminal does: spaces at the end of a line are not rewrapped
			if (cursor < 0) { while (line.Length > 0 && line[line.Length - 1] == ' ') { line.Length--; } }
			var first = rewrapped.Count; var from = 0;
			do {
				var row = new Row(); var length = Math.Min(width, line.Length - from);
				row.Text.Append(line.ToString(from, length)); from += length; row.Wraps = from < line.Length; rewrapped.Add(row);
			} while (from < line.Length);
			if (cursor >= 0) { newY = first + cursor / width; newX = cursor % width; }
		}
		rows = rewrapped; y = newY; x = newX; isFull = false; WindowWidth = width; WindowHeight = height; Fill();
		top = Math.Max(Math.Max(0, y - height + 1), Math.Min(top, Math.Max(0, rows.Count - height)));
	}
	public static bool KeyAvailable { get {
		if (isReading) { isReading = false; return false; }
		while (Events.Peek().Look) { Seen = Window(); Events.Dequeue(); }
		if (Events.Peek().Width == 0) { return true; }
		var size = Events.Dequeue(); Resize(size.Width, size.Height); return false;
	} }
	public static ConsoleKeyInfo ReadKey(bool intercept) { isReading = true; return Events.Dequeue().Key; }
}
'@
		}

		$source = Get-Content -LiteralPath (Join-Path $functions 'Read-MenuSelection.ps1') -Raw
		if ($source -match '(?i)System\.Console\]') { throw 'Read-MenuSelection has to write [Console]::, which is what the stand-in replaces' }
		. ([scriptblock]::Create($source.Replace('[Console]::', '[RewrapScreen]::')))

		function Invoke-RewrappedMenu {
			param([string[]]$Text, [string]$Prompt, [string[]]$Do)

			[RewrapScreen]::Reset(80, 30)
			$option = for ($i = 0; $i -lt $Text.Count; $i++) { [PSCustomObject]@{ IndexPath = "$($i + 1)"; Text = $Text[$i]; Depth = 0 } }
			[RewrapScreen]::Write("[Available Options]`r`n`r`n")
			$option | ForEach-Object { [RewrapScreen]::Write(" [$($_.IndexPath)] $($_.Text)`r`n") }

			foreach ($step in $Do) {
				$queued = [RewrapEvent]::new()
				if ($step -eq 'Look') { $queued.Look = $true }
				elseif ($step -match '^(\d+)x(\d+)$') { $queued.Width = $Matches[1]; $queued.Height = $Matches[2] }
				else { $queued.Key = [ConsoleKeyInfo]::new([char]0, [ConsoleKey]$step, $false, $false, $false) }
				[RewrapScreen]::Events.Enqueue($queued)
			}

			Read-MenuSelection -Option $option -Prompt $Prompt
		}
	}

	BeforeEach {
		Mock Start-Sleep { }
		Mock Write-Host { [RewrapScreen]::Write("$Object`n".Replace("`n", "`r`n")) }
	}

	It "restores a wrapped option that had scrolled out of the window in part" {
		$options = @("Long 1$(' word' * 40)", 'Short 2', 'Short 3')
		$answer = Invoke-RewrappedMenu -Text $options -Prompt 'Pick: ' -Do 'DownArrow', '40x8', 'DownArrow', 'Escape', 'DownArrow', 'DownArrow', '80x30', 'Look', 'Enter'

		$answer.Rows | Should -Be 1
		[RewrapScreen]::Seen | Should -Match '(?m)^\[Available Options\]\n\n \[1\] Long 1[ word]+\n>\[2\] Short 2\n \[3\] Short 3\n'
		[regex]::Matches([RewrapScreen]::Seen, 'Long 1|Short 3|Up/Down|Pick:').Count | Should -Be 4
		[regex]::Matches([RewrapScreen]::Window(), 'Long 1|Short 3|Pick:').Count | Should -Be 3
		[RewrapScreen]::Window() | Should -Not -Match 'Up/Down|(?m)^>'
	}

	It "leaves one hint and one prompt after the window was lower than the prompt" {
		$prompt = "Enter one$(' word' * 30): "
		$answer = Invoke-RewrappedMenu -Text 'Alpha', 'Beta' -Prompt $prompt -Do '60x2', 'DownArrow', '20x4', 'DownArrow', '80x30', 'Look', 'Enter'

		$answer.Rows | Should -Be 1
		[regex]::Matches([RewrapScreen]::Seen, 'Alpha|Beta|Up/Down|Enter one').Count | Should -Be 4
		[regex]::Matches([RewrapScreen]::Window(), 'Alpha|Beta \n|Enter one').Count | Should -Be 2
		[RewrapScreen]::Window() | Should -Not -Match 'Up/Down|(?m)^>'
	}

	It "keeps one menu when the window becomes exactly as wide as the prompt, resized to <Sizes>" -ForEach @(
		@{ Sizes = @('51x30') }
		@{ Sizes = @('51x30', '60x30') }
	) {
		$answer = Invoke-RewrappedMenu -Text 'Alpha', 'Beta' -Prompt "Pick$(' word' * 9): " -Do (@('DownArrow') + $Sizes + 'Look', 'DownArrow', 'Enter')

		$answer.Rows | Should -Be 1
		[RewrapScreen]::Seen | Should -Match '(?m)^\[Available Options\]\n\n>\[1\] Alpha\n \[2\] Beta\n\n Up/Down'
	}

	It "keeps the title when an option that ends in a space becomes as wide as the window" {
		$options = @("Alpha$(' word' * 9) ", "Gamma$(' word' * 9) ")
		$answer = Invoke-RewrappedMenu -Text $options -Prompt 'Pick: ' -Do 'DownArrow', '55x30', 'Look', 'Enter'

		$answer.Rows | Should -Be 0
		[RewrapScreen]::Seen | Should -Match '(?m)^\[Available Options\]\n\n>\[1\] Alpha[ word]+\n \[2\] Gamma[ word]+\n\n Up/Down'
	}

	It "leaves a wrapped option in one piece for the terminal to rewrap" {
		$options = @("Long 1$(' word' * 12)", 'Short 2')
		$null = Invoke-RewrappedMenu -Text $options -Prompt 'Pick: ' -Do 'DownArrow', '40x30', 'Escape', '80x30', 'Look', 'Enter'

		[RewrapScreen]::Seen | Should -Match '(?m)^ \[1\] Long 1( word){12}\n \[2\] Short 2\n'
	}

	It "paints in Unicode and puts the console's encoding back" {
		Mock Step-MenuState { $script:PaintedIn = [RewrapScreen]::OutputEncoding.WebName; $State.Done = $true; $State }

		$null = Invoke-RewrappedMenu -Text 'Alpha', 'Beta' -Prompt 'Pick: ' -Do 'Enter'

		$script:PaintedIn | Should -Be 'utf-8'
		[RewrapScreen]::OutputEncoding.WebName | Should -Be 'iso-8859-1'
	}
}
