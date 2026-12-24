#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Window\Functions"

	. "$FunctionsPath\Clear-FancyZonesWindowZoneMap.ps1"

	# Stubbed so Mock can attach in a dot-sourced unit.
	function Get-CachedMonitors { }
	function Clear-MonitorCache { }
	function Send-FancyZonesDragAnnouncement { param([IntPtr[]]$WindowHandle, [int]$X, [int]$Y, [int]$TimeoutMs) }

	function Set-TestFancyZonesSettings {
		param([bool]$ShiftDrag, [bool]$RestoreSize)
		$folder = Join-Path $env:LOCALAPPDATA 'Microsoft\PowerToys\FancyZones'
		$null = New-Item -ItemType Directory -Path $folder -Force
		@{ properties = @{ fancyzones_shiftDrag = @{ value = $ShiftDrag }; fancyzones_restoreSize = @{ value = $RestoreSize } } } |
			ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $folder 'settings.json')
	}
}

Describe "Clear-FancyZonesWindowZoneMap" {
	# NOTE: no test announces a drag: Send-FancyZonesDragAnnouncement is mocked, and records its calls.
	BeforeEach {
		$script:localAppData = $env:LOCALAPPDATA
		$env:LOCALAPPDATA = Join-Path $TestDrive ([guid]::NewGuid())
		Set-TestFancyZonesSettings -ShiftDrag $true -RestoreSize $false

		Mock Write-LogDebug { }
		Mock Clear-MonitorCache { }
		# Two monitors, one above the other: Y is negative on the upper one.
		Mock Get-CachedMonitors {
			[PSCustomObject]@{ Bounds = [PSCustomObject]@{ Left = 0; Top = 0; Right = 1000; Bottom = 1000 } }
			[PSCustomObject]@{ Bounds = [PSCustomObject]@{ Left = 0; Top = -1000; Right = 1000; Bottom = 0 } }
		}
		$script:announced = [System.Collections.Generic.List[object]]::new()
		Mock Send-FancyZonesDragAnnouncement {
			$script:announced.Add([PSCustomObject]@{ Windows = @($WindowHandle); Lower = $Y -ge 0 })
			$WindowHandle
		}
	}

	AfterEach {
		$env:LOCALAPPDATA = $script:localAppData
	}

	It "accepts an empty window list" {
		@(Clear-FancyZonesWindowZoneMap -WindowHandle @()).Count | Should -Be 0
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 0 -Exactly
	}

	It "announces nothing when FancyZones shows its zones without Shift" {
		Set-TestFancyZonesSettings -ShiftDrag $false -RestoreSize $false

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)).Count | Should -Be 0
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 0 -Exactly
	}

	It "announces nothing when FancyZones restores the size of a window that leaves its zone" {
		Set-TestFancyZonesSettings -ShiftDrag $true -RestoreSize $true

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)).Count | Should -Be 0
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 0 -Exactly
	}

	It "announces nothing, and does not throw, when FancyZones' settings cannot be read" {
		$env:LOCALAPPDATA = Join-Path $TestDrive 'missing'

		{ $script:released = @(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)) } | Should -Not -Throw
		$script:released.Count | Should -Be 0
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 0 -Exactly
	}

	It "returns the windows confirmed on every monitor, after one announcement on each" {
		$released = @(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11, [IntPtr]12))

		$released | Should -Be @([IntPtr]11, [IntPtr]12)
		$script:announced.Lower | Should -Be @($true, $false)
	}

	It "does not return a window that one of the monitors did not confirm" {
		Mock Send-FancyZonesDragAnnouncement { $WindowHandle | Where-Object { $Y -ge 0 -or $_ -ne [IntPtr]12 } }

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11, [IntPtr]12)) | Should -Be @([IntPtr]11)
	}

	It "offers the next monitor only the windows confirmed so far" {
		Mock Send-FancyZonesDragAnnouncement {
			$script:announced.Add([PSCustomObject]@{ Windows = @($WindowHandle); Lower = $Y -ge 0 })
			$WindowHandle | Where-Object { $_ -ne [IntPtr]12 }
		}

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11, [IntPtr]12)) | Should -Be @([IntPtr]11)
		$upper = @($script:announced | Where-Object { -not $_.Lower })
		$upper.Count | Should -Be 1
		$upper[0].Windows | Should -Be @([IntPtr]11)
	}

	It "tries another point, with only the windows still waiting" {
		Mock Send-FancyZonesDragAnnouncement {
			$script:announced.Add([PSCustomObject]@{ Windows = @($WindowHandle); Lower = $Y -ge 0 })
			if ($script:announced.Count -gt 1) { $WindowHandle } else { [IntPtr]11 }
		}

		$released = @(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11, [IntPtr]12))

		$released.Count | Should -Be 2
		$released | Should -Contain ([IntPtr]12)
		$script:announced[1].Lower | Should -BeTrue
		$script:announced[1].Windows | Should -Be @([IntPtr]12)
	}

	It "gives up after four points on the first monitor when nothing is confirmed" {
		Mock Send-FancyZonesDragAnnouncement { }

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)).Count | Should -Be 0
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 4 -Exactly
		Should -Invoke Send-FancyZonesDragAnnouncement -Times 0 -Exactly -ParameterFilter { $Y -lt 0 }
	}

	It "visits a monitor that only a cleared cache shows" {
		$script:cacheCleared = $false
		Mock Clear-MonitorCache { $script:cacheCleared = $true }
		Mock Get-CachedMonitors {
			[PSCustomObject]@{ Bounds = [PSCustomObject]@{ Left = 0; Top = 0; Right = 1000; Bottom = 1000 } }
			if ($script:cacheCleared) { [PSCustomObject]@{ Bounds = [PSCustomObject]@{ Left = 0; Top = -1000; Right = 1000; Bottom = 0 } } }
		}

		$null = Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)

		$script:announced.Lower | Should -Contain $false
	}

	It "confirms no window when there is no monitor to visit" {
		Mock Get-CachedMonitors { }

		@(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)).Count | Should -Be 0
	}

	It "returns nothing instead of throwing when the native helper is missing" {
		Mock Send-FancyZonesDragAnnouncement { throw 'no such method' }

		{ $script:released = @(Clear-FancyZonesWindowZoneMap -WindowHandle @([IntPtr]11)) } | Should -Not -Throw
		$script:released.Count | Should -Be 0
	}
}
