#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Helper\Functions\Get-MenuRow.ps1"
	. "$ModuleRoot\Helper\Functions\Split-ConsoleText.ps1"
	. "$ModuleRoot\Helper\Functions\Format-MenuView.ps1"

	# The rows without their colors.
	function Get-ViewText {
		param([object[]]$Option, [int]$Highlight, [int[]]$Ticked = @(), [switch]$Multiple, [int]$Width = 40, [int]$Height = 10)

		$state = [PSCustomObject]@{ Highlight = $Highlight; Ticked = $Ticked; Multiple = [bool]$Multiple }
		return @(Format-MenuView -Option $Option -State $state -Width $Width -Height $Height) -replace '\e\[[0-9;]*m'
	}

	function New-Options {
		param([string[]]$Text)
		$number = 0
		foreach ($item in $Text) { $number++; [PSCustomObject]@{ IndexPath = "$number"; Text = $item; Depth = 0 } }
	}
}

Describe "Format-MenuView" {
	It "shows the list as printed while nothing is highlighted" {
		Get-ViewText -Option (New-Options 'Alpha', 'Beta') -Highlight -1 -Multiple | Should -Be @(' [1] Alpha', ' [2] Beta')
	}

	It "keeps the last rows of a printed list that does not fit, wrapped options included" {
		$rows = Get-ViewText -Option (New-Options 'Alpha', ('b' * 30), 'Gamma') -Highlight -1 -Width 20 -Height 2
		$rows | Should -Be @(('b' * 15), ' [3] Gamma')
	}

	It "marks and inverts the highlighted option only" {
		$state = [PSCustomObject]@{ Highlight = 1; Ticked = @(); Multiple = $false }
		$rows = @(Format-MenuView -Option (New-Options 'Alpha', 'Beta') -State $state -Width 40 -Height 10)

		$rows[0] | Should -Not -Match ([regex]::Escape($PSStyle.Reverse))
		$rows[1] | Should -Match ([regex]::Escape($PSStyle.Reverse))
		$rows -replace '\e\[[0-9;]*m' | Should -Be @(' [1] Alpha', '>[2] Beta')
	}

	It "shows the ticks of a menu that takes several" {
		Get-ViewText -Option (New-Options 'Alpha', 'Beta') -Highlight 0 -Ticked 1 -Multiple | Should -Be @('>[ ] [1] Alpha', ' [x] [2] Beta')
	}

	It "indents nested options" {
		$options = @(
			[PSCustomObject]@{ IndexPath = '1'; Text = 'Group'; Depth = 0 }
			[PSCustomObject]@{ IndexPath = '1.1'; Text = 'Item'; Depth = 1 }
		)
		Get-ViewText -Option $options -Highlight 0 | Should -Be @('>[1] Group', '   [1.1] Item')
	}

	It "marks groups, and counts what a closed one holds" {
		$options = @(
			[PSCustomObject]@{ IndexPath = '1'; Text = 'Web'; Depth = 0 }
			[PSCustomObject]@{ IndexPath = '1.1'; Text = 'Home'; Depth = 1 }
			[PSCustomObject]@{ IndexPath = '1.2'; Text = 'Docs'; Depth = 1 }
			[PSCustomObject]@{ IndexPath = '1.2.1'; Text = 'Guide'; Depth = 2 }
			[PSCustomObject]@{ IndexPath = '2'; Text = 'Mail'; Depth = 0 }
		)
		$state = [PSCustomObject]@{ Highlight = 0; Ticked = @(1, 3); Multiple = $true; Open = @() }

		(Format-MenuView -Option $options -State $state -Width 40 -Height 10) -replace '\e\[[0-9;]*m' |
			Should -Be @('>[ ] + [1] Web (3, 2 ticked)', ' [ ]   [2] Mail')

		$state.Open = @(0)
		(Format-MenuView -Option $options -State $state -Width 40 -Height 10) -replace '\e\[[0-9;]*m' |
			Should -Be @('>[ ] - [1] Web', ' [x]     [1.1] Home', ' [ ]   + [1.2] Docs (1, 1 ticked)', ' [ ]   [2] Mail')

		$state.Highlight = -1
		(Format-MenuView -Option $options -State $state -Width 40 -Height 10 -PageSize 2) -replace '\e\[[0-9;]*m' |
			Should -Be @(' - [1] Web', '     [1.1] Home', ' ... 2 more')
	}

	It "gives a long or multi-line option one clipped row" {
		$rows = Get-ViewText -Option (New-Options ('a' * 50), "one`r`ntwo") -Highlight 0 -Width 20
		$rows.Count | Should -Be 2
		$rows[0].Length | Should -Be 19
		$rows[1] | Should -BeExactly ' [2] one two'
	}

	It "shows 15 options of a longer list, and how many follow" {
		$options = New-Options (1..20 | ForEach-Object { "o$_" })
		$expected = @(1..15 | ForEach-Object { " [$_] o$_" }) + ' ... 5 more'

		Get-ViewText -Option $options -Highlight -1 -Height 40 | Should -Be $expected
		Get-ViewText -Option (New-Options (1..15 | ForEach-Object { "o$_" })) -Highlight -1 -Height 40 | Should -Be $expected[0..14]
	}

	It "scrolls to option <Number> of 40, always 15 options and a count" -ForEach @(
		@{ Number = 1; First = '>[1] o1'; Count = ' ... 25 more' }
		@{ Number = 20; First = ' [13] o13'; Count = ' ... 12 above, 13 more' }
		@{ Number = 40; First = ' [26] o26'; Count = ' ... 25 above' }
	) {
		$rows = Get-ViewText -Option (New-Options (1..40 | ForEach-Object { "o$_" })) -Highlight ($Number - 1) -Height 30

		$rows.Count | Should -Be 16
		$rows[0] | Should -BeExactly $First
		$rows[-1] | Should -BeExactly $Count
		$rows | Should -Contain ">[$Number] o$Number"
	}

	It "never returns more rows than asked for and always shows the highlight" {
		$options = New-Options (1..18 | ForEach-Object { "o$_" })
		foreach ($height in 1..20) {
			foreach ($highlight in 0..17) {
				$rows = @(Get-ViewText -Option $options -Highlight $highlight -Height $height)
				$rows.Count | Should -Be ([Math]::Min($height, 16))
				$rows | Should -Contain ">[$($highlight + 1)] o$($highlight + 1)"
			}
		}
	}
}
