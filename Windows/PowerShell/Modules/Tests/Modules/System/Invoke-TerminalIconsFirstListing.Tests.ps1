#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Invoke-TerminalIconsFirstListing.ps1"

	# A stand-in for Import-TerminalIcons, written to a file the function dot-sources, so the real
	# module is never imported. It counts its calls in a global.
	$script:fakeImport = Join-Path $TestDrive "Import-TerminalIcons.ps1"
	Set-Content -Path $script:fakeImport -Value 'function Import-TerminalIcons { $global:WinuXTestIconsImports++; $true }'
}

Describe "Invoke-TerminalIconsFirstListing" {
	BeforeEach {
		$script:previousState = $global:WinuXTerminalIconsLazy
		$global:WinuXTestIconsImports = 0
		$script:Folder = Join-Path $TestDrive ([System.IO.Path]::GetRandomFileName())
		New-Item -ItemType Directory -Path $script:Folder | Out-Null
		Set-Content -Path (Join-Path $script:Folder "one.txt") -Value "1"
		Set-Content -Path (Join-Path $script:Folder "two.log") -Value "2"

		Set-Alias -Name winuxtestls -Value Invoke-TerminalIconsFirstListing -Scope Global -Option AllScope -Force
		$global:WinuXTerminalIconsLazy = [pscustomobject]@{
			Aliases    = @([pscustomobject]@{ Name = "winuxtestls"; Definition = "Get-ChildItem"; Options = [System.Management.Automation.ScopedItemOptions]::AllScope })
			ImportFile = @($script:fakeImport)
		}
	}

	AfterEach {
		Remove-Item -LiteralPath "Alias:\winuxtestls" -Force -ErrorAction SilentlyContinue
		Remove-Variable -Name WinuXTestIconsImports -Scope Global -ErrorAction SilentlyContinue
		$global:WinuXTerminalIconsLazy = $script:previousState
	}

	It "restores the saved aliases with their options" {
		$null = Invoke-TerminalIconsFirstListing $script:Folder

		(Get-Alias -Name winuxtestls).Definition | Should -Be "Get-ChildItem"
		(Get-Alias -Name winuxtestls).Options | Should -Match "AllScope"
	}

	It "imports once, on the first call only" {
		$null = Invoke-TerminalIconsFirstListing $script:Folder
		$null = Invoke-TerminalIconsFirstListing $script:Folder

		$global:WinuXTestIconsImports | Should -Be 1
		$global:WinuXTerminalIconsLazy | Should -BeNullOrEmpty
	}

	It "lists what Get-ChildItem lists, positional and named arguments passed on" {
		$names = @(Invoke-TerminalIconsFirstListing $script:Folder -Filter "*.txt" | ForEach-Object Name)

		$names | Should -Be @("one.txt")
	}

	It "passes switches and dynamic FileSystem parameters on" {
		$names = @(Invoke-TerminalIconsFirstListing -Path $script:Folder -File -Name)

		$names | Sort-Object | Should -Be @("one.txt", "two.log")
	}

	It "passes pipeline input on" {
		$names = @($script:Folder | Invoke-TerminalIconsFirstListing -Name)

		$names | Sort-Object | Should -Be @("one.txt", "two.log")
	}

	It "only lists when there is no saved state" {
		$global:WinuXTerminalIconsLazy = $null

		$names = @(Invoke-TerminalIconsFirstListing $script:Folder -Name)

		$names | Sort-Object | Should -Be @("one.txt", "two.log")
		$global:WinuXTestIconsImports | Should -Be 0
	}
}
