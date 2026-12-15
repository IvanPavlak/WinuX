function Get-BrowserTab {
	<#
	.SYNOPSIS
		Reads a browser window's own tabs, in tab strip order, through UI Automation.

	.DESCRIPTION
		Returns one object per tab of the browser window's tab strip: its zero-based `Index`, its
		`Name` (the page title the tab shows, without the browser's window-title suffix), whether
		it `IsSelected`, whether it sits `InTabGroup` (a browser tab group nests its tabs one level
		deeper), and the UI Automation `Element` that Select-BrowserTab acts on.

		Web pages expose their own role="tab" widgets as TabItems too, so only the browser's tab
		strip is read: the first Tab element of the window, which in Firefox and Chromium browsers
		is the browser's own strip and comes before the page. When that element sits inside a page
		Document (or holds no tabs), the whole window is searched instead and every TabItem inside
		a page Document is excluded. Both ways need no browser-specific automation ids; the first
		avoids walking the page, which is most of the tree. Dropping the page widgets, numbering
		the tabs and marking tab group members is ConvertTo-BrowserTab's part.

		Browsers build their accessibility tree lazily, per window: right after an idle period a
		search can return no tabs at all. Each read therefore walks the window's top-level children
		in the raw view first (which makes the browser build the tree), then searches, retrying
		until `TimeoutMilliseconds` has passed.

		An empty result means the tab strip could not be read, never that the window has no tabs.

	.PARAMETER WindowHandle
		Handle of the browser window to read.

	.PARAMETER TimeoutMilliseconds
		How long to keep retrying while the search returns no tabs. Default 1000; 0 reads once.

	.OUTPUTS
		PSCustomObject per tab: Index, Name, IsSelected, InTabGroup, Element.

	.EXAMPLE
		Get-BrowserTab -WindowHandle $window.Handle | Select-Object Index, Name, IsSelected
		Lists the tabs of a browser window and shows which one is active.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Mandatory)]
		[IntPtr]$WindowHandle,

		[Parameter()]
		[int]$TimeoutMilliseconds = 1000
	)

	if ($WindowHandle -eq [IntPtr]::Zero) {
		return
	}

	try {
		Add-Type -AssemblyName UIAutomationClient -ErrorAction Stop
		Add-Type -AssemblyName UIAutomationTypes -ErrorAction Stop

		$root = [System.Windows.Automation.AutomationElement]::FromHandle($WindowHandle)
		if (-not $root) {
			return
		}

		$controlTypeProperty = [System.Windows.Automation.AutomationElement]::ControlTypeProperty
		$tabItemCondition = [System.Windows.Automation.PropertyCondition]::new($controlTypeProperty, [System.Windows.Automation.ControlType]::TabItem)
		$tabStripCondition = [System.Windows.Automation.PropertyCondition]::new($controlTypeProperty, [System.Windows.Automation.ControlType]::Tab)
		$documentCondition = [System.Windows.Automation.PropertyCondition]::new($controlTypeProperty, [System.Windows.Automation.ControlType]::Document)
		$descendants = [System.Windows.Automation.TreeScope]::Descendants
		$rawWalker = [System.Windows.Automation.TreeWalker]::RawViewWalker
		$controlWalker = [System.Windows.Automation.TreeWalker]::ControlViewWalker

		$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
		$allTabs = $null
		$fromTabStrip = $false
		while ($true) {
			# Walking the top-level children makes a lazy accessibility tree get built.
			$child = $rawWalker.GetFirstChild($root)
			while ($child) {
				$child = $rawWalker.GetNextSibling($child)
			}

			# Fast path: the browser's tab strip comes before the page in tree order, so the first
			# Tab element found is the strip, unless it sits inside a page Document. Searching only
			# the strip never walks the page, which is most of the tree.
			$tabStrip = $root.FindFirst($descendants, $tabStripCondition)
			$stripInPage = $false
			$ancestor = $tabStrip
			while ($ancestor) {
				$ancestor = $controlWalker.GetParent($ancestor)
				if ($ancestor -and $ancestor.Current.ControlType -eq [System.Windows.Automation.ControlType]::Document) {
					$stripInPage = $true
					break
				}
			}
			if ($tabStrip -and -not $stripInPage) {
				$allTabs = $tabStrip.FindAll($descendants, $tabItemCondition)
				$fromTabStrip = $allTabs -and $allTabs.Count -gt 0
			}
			if (-not $fromTabStrip) {
				$allTabs = $root.FindAll($descendants, $tabItemCondition)
			}

			if (($allTabs -and $allTabs.Count -gt 0) -or $stopwatch.ElapsedMilliseconds -ge $TimeoutMilliseconds) {
				break
			}
			Start-Sleep -Milliseconds 100
		}

		if (-not $allTabs -or $allTabs.Count -eq 0) {
			Write-LogDebug "  [Get-BrowserTab] No tabs readable in window [$WindowHandle] after $($stopwatch.ElapsedMilliseconds) ms" -Style Warning
			return
		}

		# RuntimeIds of the TabItems inside page documents: the page's own tab widgets. Only the
		# whole-window search can find them; the tab strip holds none.
		$pageTabIds = [System.Collections.Generic.HashSet[string]]::new()
		if (-not $fromTabStrip) {
			foreach ($document in $root.FindAll($descendants, $documentCondition)) {
				foreach ($documentTab in $document.FindAll($descendants, $tabItemCondition)) {
					[void]$pageTabIds.Add(($documentTab.GetRuntimeId() -join '.'))
				}
			}
		}

		# Plain records of what was read; ConvertTo-BrowserTab decides which are browser tabs.
		$tabRecords = @(foreach ($tab in $allTabs) {
				$runtimeId = $tab.GetRuntimeId() -join '.'
				if ($pageTabIds.Contains($runtimeId)) {
					# A page widget: nothing more to read, the converter drops it.
					[PSCustomObject]@{ RuntimeId = $runtimeId }
					continue
				}

				$isSelected = $false
				$pattern = $null
				if ($tab.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$pattern)) {
					$isSelected = [bool]$pattern.Current.IsSelected
				}

				$parent = $controlWalker.GetParent($tab)
				[PSCustomObject]@{
					Name              = [string]$tab.Current.Name
					RuntimeId         = $runtimeId
					IsSelected        = $isSelected
					ParentControlType = if ($parent) { $parent.Current.ControlType.ProgrammaticName -replace '^ControlType\.', '' } else { $null }
					Element           = $tab
				}
			})

		ConvertTo-BrowserTab -TabRecord $tabRecords -PageTabId @($pageTabIds)
	}
	catch {
		Write-LogDebug "  [Get-BrowserTab] Tab strip read failed for window [$WindowHandle]: $($_.Exception.Message)" -Style Warning
		return
	}
}
