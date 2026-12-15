function Select-BrowserTab {
	<#
	.SYNOPSIS
		Makes a browser tab the active tab of its window, through UI Automation.

	.DESCRIPTION
		Selects a tab returned by Get-BrowserTab through its SelectionItemPattern and confirms the
		selection took effect. No keystroke is sent and the window does not need to be in the
		foreground, so the selection can never land in another application.

	.PARAMETER Tab
		A tab object returned by Get-BrowserTab.

	.PARAMETER TimeoutMilliseconds
		How long to wait for the tab to report itself selected. Default 500.

	.OUTPUTS
		Boolean. $true once the tab reports itself selected, otherwise $false.

	.EXAMPLE
		$tabs = @(Get-BrowserTab -WindowHandle $handle); Select-BrowserTab -Tab $tabs[0]
		Activates the first tab of the window.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory)]
		[object]$Tab,

		[Parameter()]
		[int]$TimeoutMilliseconds = 500
	)

	if (-not $Tab -or -not $Tab.Element) {
		return $false
	}

	try {
		$pattern = $null
		if (-not $Tab.Element.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$pattern)) {
			return $false
		}

		$pattern.Select()

		$stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
		while ($true) {
			if ($pattern.Current.IsSelected) {
				return $true
			}
			if ($stopwatch.ElapsedMilliseconds -ge $TimeoutMilliseconds) {
				return $false
			}
			Start-Sleep -Milliseconds 50
		}
	}
	catch {
		Write-LogDebug "  [Select-BrowserTab] Could not select tab [$($Tab.Name)]: $($_.Exception.Message)" -Style Warning
		return $false
	}
}
