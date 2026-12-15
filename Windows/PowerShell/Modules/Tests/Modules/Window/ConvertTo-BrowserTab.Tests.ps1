#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Window\Functions\ConvertTo-BrowserTab.ps1"

	function New-TestRecord {
		param([string]$Name, [string]$RuntimeId, [bool]$IsSelected = $false, [string]$ParentControlType = 'Tab')
		[PSCustomObject]@{ Name = $Name; RuntimeId = $RuntimeId; IsSelected = $IsSelected; ParentControlType = $ParentControlType; Element = "element-$RuntimeId" }
	}
}

Describe "ConvertTo-BrowserTab" {
	It "drops the tab widgets of web pages and numbers the browser's tabs without gaps" {
		# A page with its own role="tab" widgets between the browser's tabs in tree order.
		$records = @(
			New-TestRecord -Name 'Inbox' -RuntimeId '42.1'
			New-TestRecord -Name 'Overview' -RuntimeId '42.7'
			New-TestRecord -Name 'Details' -RuntimeId '42.8'
			New-TestRecord -Name 'MyOrg/MyRepo' -RuntimeId '42.2' -IsSelected $true
		)

		$tabs = @(ConvertTo-BrowserTab -TabRecord $records -PageTabId '42.7', '42.8')

		$tabs.Name | Should -Be @('Inbox', 'MyOrg/MyRepo')
		$tabs.Index | Should -Be @(0, 1)
		$tabs[1].IsSelected | Should -BeTrue
		$tabs[1].Element | Should -Be 'element-42.2'
	}

	It "marks the tabs of a browser tab group" {
		$records = @(
			New-TestRecord -Name 'One' -RuntimeId '1'
			New-TestRecord -Name 'Two' -RuntimeId '2' -ParentControlType 'Group'
		)

		$tabs = @(ConvertTo-BrowserTab -TabRecord $records)

		$tabs.InTabGroup | Should -Be @($false, $true)
	}

	It "keeps every tab when no page widget was found" {
		$records = @(
			New-TestRecord -Name 'One' -RuntimeId '1'
			New-TestRecord -Name 'Two' -RuntimeId '2'
		)

		@(ConvertTo-BrowserTab -TabRecord $records -PageTabId @()).Count | Should -Be 2
	}

	It "returns nothing for no records" {
		@(ConvertTo-BrowserTab -TabRecord @()).Count | Should -Be 0
	}
}
