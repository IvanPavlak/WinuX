function ConvertTo-BrowserTab {
	<#
	.SYNOPSIS
		Turns the TabItems read from a browser window into its tab list, page tab widgets removed.

	.DESCRIPTION
		The decision half of Get-BrowserTab, apart from the UI Automation reads so it can be tested
		with plain objects. Each record is one TabItem found in the window, in tree order. A record
		whose `RuntimeId` is in `PageTabId` is a tab widget of a web page (a role="tab" element
		inside a page Document), not a browser tab, and is dropped. The rest are numbered from 0 in
		order, and a tab whose parent is a `Group` is marked `InTabGroup` (browser tab groups nest
		their tabs one level deeper).

	.PARAMETER TabRecord
		One object per TabItem: `Name`, `RuntimeId` (string), `IsSelected`, `ParentControlType`
		(the parent's control type name, such as `Group` or `Tab`) and `Element`.

	.PARAMETER PageTabId
		RuntimeIds of the TabItems that sit inside a page Document.

	.OUTPUTS
		PSCustomObject per browser tab: Index, Name, IsSelected, InTabGroup, Element.

	.EXAMPLE
		ConvertTo-BrowserTab -TabRecord $records -PageTabId $pageIds
		Returns the browser's own tabs, numbered in tab strip order.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[AllowEmptyCollection()]
		[object[]]$TabRecord,

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$PageTabId = @()
	)

	$pageIds = [System.Collections.Generic.HashSet[string]]::new([string[]]@($PageTabId | Where-Object { $_ }))
	$index = 0
	foreach ($record in $TabRecord) {
		if (-not $record -or $pageIds.Contains([string]$record.RuntimeId)) {
			continue
		}

		[PSCustomObject]@{
			Index      = $index
			Name       = [string]$record.Name
			IsSelected = [bool]$record.IsSelected
			InTabGroup = ([string]$record.ParentControlType -eq 'Group')
			Element    = $record.Element
		}
		$index++
	}
}
