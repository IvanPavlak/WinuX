
function Refresh-BrowserTabs {
	<#
	.SYNOPSIS
		Hard-refreshes every tab of every open browser window exactly once.

	.DESCRIPTION
		Enumerates Firefox, Chrome, Edge, and Brave windows and hard-refreshes (Ctrl+Shift+R)
		every tab in each window. Run by Set-SystemTheme as its opt-in `RefreshBrowserTabs` step
		(SystemTheme.Steps.RefreshBrowserTabs, off by default) to apply theme changes instantly
		without manual refresh.

		There is no cross-browser shortcut that reloads all tabs simultaneously, so tabs are
		visited one at a time. To guarantee each tab is hit exactly once - and never twice - the
		real browser tab strip is read through UI Automation (Get-BrowserTab) and each tab is
		activated directly (Select-BrowserTab) before the refresh keystroke is sent. This avoids two flaws
		of the previous Ctrl+Tab cycle:
		  - Web pages expose their own role="tab" widgets (mapped to ControlType.TabItem), which
		    inflated the tab count and caused the cycle to wrap around and re-refresh tabs.
		  - Dropped Ctrl+Tab keystrokes desynchronised the cycle.
		If a window's tabs cannot be activated through UI Automation, the function falls back to a
		deterministic Ctrl+Tab cycle driven by the accurate tab count, and finally to refreshing
		just the active tab.

		Refreshing moves the active tab around, so each window's originally-active tab is restored
		afterwards. When the original tab cannot be determined or re-selected, the window is left on
		its first tab.

	.EXAMPLE
		Refresh-BrowserTabs
	#>
	param()

	Write-LogTitle "Refreshing Browser Tabs"

	# Supported browsers - process names that match the Configuration.Universal.Browsers
	$browserProcesses = @("firefox", "chrome", "msedge", "brave")
	$refreshedBrowsers = @()
	$stoppedWindows = @()

	foreach ($browserName in $browserProcesses) {
		$browserWindows = Get-WindowHandle -ProcessName $browserName -ErrorAction SilentlyContinue

		if (-not $browserWindows) {
			continue
		}

		Write-LogStep " Refreshing [$browserName] tabs..."
		Write-LogDebug "  Found [$($browserWindows.Count) $browserName] window(s)!" -Style Step

		foreach ($window in $browserWindows) {
			$focusLostMessage = "Window [$($window.Title)] could not be brought back to the front - stopped refreshing it so no key reaches another window"
			try {
				# Reliably acquire and verify focus. Without confirmed focus the refresh keystroke
				# would land on whatever window happens to be foreground, so skip instead.
				if (-not (Confirm-WindowForeground -WindowHandle $window.Handle)) {
					Write-LogDebug "  Could not focus window [$($window.Title)] - skipping to avoid sending keys to the wrong window" -Style Warning
					continue
				}

				$browserTabs = @(Get-BrowserTab -WindowHandle $window.Handle)

				if ($browserTabs.Count -gt 0) {
					Write-LogDebug "  Detected [$($browserTabs.Count)] tab(s) in [$browserName] window [$($window.Title)]" -Style Step

					# Remember which tab was active so it can be restored once refreshing moves the
					# selection around. 0 means the active tab could not be determined.
					$originalTabIndex = 0
					for ($i = 0; $i -lt $browserTabs.Count; $i++) {
						if ($browserTabs[$i].IsSelected) {
							$originalTabIndex = $i + 1
							break
						}
					}

					# Primary path: activate each real tab directly, then hard-refresh it. Because we
					# iterate the actual tab elements (not a keystroke cycle), every tab is hit once.
					# Every key confirms the window is still in front: selecting a tab neither needs nor
					# keeps focus, so another app may have taken it since the last key.
					$refreshedCount = 0
					foreach ($tab in $browserTabs) {
						if (Select-BrowserTab -Tab $tab) {
							Start-Sleep -Milliseconds 50
							if (-not (Send-KeyStroke -KeySequence "^+r" -WindowHandle $window.Handle)) { throw $focusLostMessage }
							Start-Sleep -Milliseconds 40
							$refreshedCount++
						}
					}

					if ($refreshedCount -gt 0) {
						# Restore the originally-active tab; fall back to the first tab when it is
						# unknown or can no longer be selected.
						$restoreTab = if ($originalTabIndex -gt 0) { $browserTabs[$originalTabIndex - 1] } else { $browserTabs[0] }
						if (-not (Select-BrowserTab -Tab $restoreTab)) {
							[void](Select-BrowserTab -Tab $browserTabs[0])
						}
					}
					else {
						# Fallback: tab strip exposed no selectable tabs. Use a deterministic Ctrl+Tab
						# cycle bounded by the accurate tab count so each tab is still refreshed once.
						Write-LogDebug "  Tab selection unavailable - using Ctrl+Tab cycle for [$($window.Title)]" -Style Warning

						if (-not (Send-KeyStroke -KeySequence "^1" -WindowHandle $window.Handle)) { throw $focusLostMessage }
						Start-Sleep -Milliseconds 40
						if (-not (Send-KeyStroke -KeySequence "^+r" -WindowHandle $window.Handle)) { throw $focusLostMessage }
						Start-Sleep -Milliseconds 40

						for ($tabIndex = 2; $tabIndex -le $browserTabs.Count; $tabIndex++) {
							if (-not (Send-KeyStroke -KeySequence "^{TAB}" -WindowHandle $window.Handle)) { throw $focusLostMessage }
							Start-Sleep -Milliseconds 40
							if (-not (Send-KeyStroke -KeySequence "^+r" -WindowHandle $window.Handle)) { throw $focusLostMessage }
							Start-Sleep -Milliseconds 40
						}

						# Restore the originally-active tab. Ctrl+1..Ctrl+8 jump to a specific tab in
						# every supported browser; for an unknown tab or one beyond the eighth, land on
						# the first tab.
						$restoreKey = if ($originalTabIndex -ge 1 -and $originalTabIndex -le 8) { "^$originalTabIndex" } else { "^1" }
						if (-not (Send-KeyStroke -KeySequence $restoreKey -WindowHandle $window.Handle)) { throw $focusLostMessage }
						Start-Sleep -Milliseconds 40
					}
				}
				else {
					# Last resort: UI Automation gave us nothing, so refresh only the active tab.
					Write-LogDebug "  UI Automation tab list unavailable for [$($window.Title)] - refreshing active tab only" -Style Warning
					if (-not (Send-KeyStroke -KeySequence "^+r" -WindowHandle $window.Handle)) { throw $focusLostMessage }
					Start-Sleep -Milliseconds 40
				}

				Write-LogDebug "  Refreshed tabs in window: $($window.Title)" -Style Success
			}
			catch {
				if ($_.Exception.Message -eq $focusLostMessage) {
					Write-LogDebug "  $focusLostMessage" -Style Warning
					$stoppedWindows += [string]$window.Title
				}
				else {
					Write-LogDebug "  Error refreshing window [$($window.Title)]: $_" -Style Error
				}
			}
		}

		$refreshedBrowsers += $browserName
	}

	if ($stoppedWindows.Count -gt 0) {
		Write-LogWarning "Stopped refreshing [$($stoppedWindows.Count)] window(s) that could not be kept in front: [$($stoppedWindows -join ', ')]"
	}

	if ($refreshedBrowsers.Count -gt 0) {
		Write-LogSuccess "Refreshed [$($refreshedBrowsers -join ', ')] tabs!"
	}
	elseif ($stoppedWindows.Count -eq 0) {
		Write-LogWarning "No browser tabs to refresh!"
	}
}
