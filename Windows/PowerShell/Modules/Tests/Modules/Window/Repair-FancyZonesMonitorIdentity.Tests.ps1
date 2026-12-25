#Requires -Modules Pester

BeforeAll {
	$FunctionsPath = Join-Path (Get-RepositoryPath).Modules "Window\Functions"
	. "$FunctionsPath\Save-AppliedFancyZonesLayouts.ps1"
	. "$FunctionsPath\Repair-FancyZonesMonitorIdentity.ps1"

	$script:D1 = '{11111111-1111-1111-1111-111111111111}'
	$script:D2 = '{22222222-2222-2222-2222-222222222222}'
	$script:UuidTop = '{AAAAAAAA-0000-0000-0000-000000000001}'
	$script:UuidBottom = '{AAAAAAAA-0000-0000-0000-000000000002}'

	function New-IdentityEntry {
		param([string]$Monitor = 'TWIN001', [string]$Instance, [string]$Serial = '', [int]$Number, [string]$Desktop = $script:D1, [string]$Uuid = $script:UuidTop)
		[PSCustomObject]@{
			device           = [PSCustomObject]@{ monitor = $Monitor; 'monitor-instance' = $Instance; 'serial-number' = $Serial; 'monitor-number' = $Number; 'virtual-desktop' = $Desktop }
			'applied-layout' = [PSCustomObject]@{ uuid = $Uuid; type = 'custom'; 'show-spacing' = $true; spacing = 3; 'zone-count' = 2; 'sensitivity-radius' = 20 }
		}
	}

	function Set-IdentityFixture {
		param([object[]]$Entries)
		$json = [PSCustomObject]@{ 'applied-layouts' = [object[]]$Entries } | ConvertTo-Json -Depth 10 -Compress
		[System.IO.File]::WriteAllText($script:path, $json, [System.Text.UTF8Encoding]::new($false))
	}

	function Get-IdentityFixture {
		@((Get-Content -LiteralPath $script:path -Raw | ConvertFrom-Json).'applied-layouts')
	}

	# FancyZones' own comparison of two work-area ids (FancyZonesDataTypes.h): two set serial numbers
	# must agree, the EDID code must, and then the instance path OR the display number.
	function Test-SameWorkArea {
		param($Left, $Right)
		if ($Left.'virtual-desktop' -ne $Right.'virtual-desktop') { return $false }
		if ($Left.'serial-number' -and $Right.'serial-number' -and $Left.'serial-number' -cne $Right.'serial-number') { return $false }
		if ($Left.monitor -cne $Right.monitor) { return $false }
		if ($Left.'monitor-instance' -cne $Right.'monitor-instance') { return $Left.'monitor-number' -eq $Right.'monitor-number' }
		return $true
	}

	# The entries of the fixture a live monitor answers to. FancyZones stamps both twins with the
	# serial of the last one it enumerated, so the live serial is the same for both.
	function Get-MatchingEntry {
		param([string]$Instance, [int]$Number, [string]$Desktop = $script:D1)
		$live = [PSCustomObject]@{ monitor = 'TWIN001'; 'monitor-instance' = $Instance; 'serial-number' = 'SERIAL-B'; 'monitor-number' = $Number; 'virtual-desktop' = $Desktop }
		@(Get-IdentityFixture | Where-Object { Test-SameWorkArea $_.device $live })
	}

	function Invoke-IdentityRepair {
		Repair-FancyZonesMonitorIdentity -DisplayToEdidMap $script:edid -DisplayToInstanceMap $script:instance -AppliedLayoutsPath $script:path
	}
}

Describe "Repair-FancyZonesMonitorIdentity" {
	BeforeEach {
		Mock Write-LogDebug { }
		$script:AppliedLayoutsCache = @{ Data = @{ stale = $true }; Timestamp = [datetime]::Now; MaxAgeSec = 10 }
		$script:path = Join-Path $TestDrive ("applied-{0}.json" -f [guid]::NewGuid().ToString('N'))

		# Two monitors of one model whose display numbers swapped at the last boot: uid1 is number 1
		# now and uid2 number 2. The identity map upper-cases what FancyZones writes in lower case.
		$script:edid = @{ '\\.\DISPLAY1' = 'TWIN001'; '\\.\DISPLAY2' = 'TWIN001' }
		$script:instance = @{ '\\.\DISPLAY1' = '4&ABC&0&UID1'; '\\.\DISPLAY2' = '4&ABC&0&UID2' }
	}

	It "gives each identical monitor its own entry again after the display numbers swapped" {
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2 -Uuid $script:UuidTop),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 1 -Uuid $script:UuidBottom)
		)
		# The defect: uid1 is number 1 now, so the entry of uid2 answers for both monitors.
		(Get-MatchingEntry -Instance '4&abc&0&uid1' -Number 1).device.'monitor-instance' | Should -Be '4&abc&0&uid2'

		$result = Invoke-IdentityRepair

		$result.Repaired | Should -BeTrue
		$result.CorrectedCount | Should -Be 2
		$first = @(Get-MatchingEntry -Instance '4&abc&0&uid1' -Number 1)
		$second = @(Get-MatchingEntry -Instance '4&abc&0&uid2' -Number 2)
		$first.Count | Should -Be 1
		$first[0].'applied-layout'.uuid | Should -Be $script:UuidTop
		$second.Count | Should -Be 1
		$second[0].'applied-layout'.uuid | Should -Be $script:UuidBottom
	}

	It "keeps FancyZones' own spelling of the instance path and the whole layout block" {
		Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2)

		$null = Invoke-IdentityRepair

		$entry = @(Get-IdentityFixture)[0]
		$entry.device.'monitor-instance' | Should -BeExactly '4&abc&0&uid1'
		$entry.device.'monitor-number' | Should -Be 1
		$entry.device.'serial-number' | Should -Be ''
		$entry.device.'virtual-desktop' | Should -Be $script:D1
		$entry.'applied-layout'.uuid | Should -Be $script:UuidTop
		$entry.'applied-layout'.'zone-count' | Should -Be 2
		$entry.'applied-layout'.spacing | Should -Be 3
	}

	It "merges several entries of one monitor on one desktop, keeping the one with the right number" {
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-A' -Number 1 -Uuid $script:UuidTop),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 2 -Uuid $script:UuidBottom),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 2 -Desktop $script:D2 -Uuid $script:UuidTop)
		)

		$result = Invoke-IdentityRepair

		$result.MergedCount | Should -Be 1
		$entries = Get-IdentityFixture
		$entries.Count | Should -Be 2
		$entries[0].device.'virtual-desktop' | Should -Be $script:D1
		$entries[0].'applied-layout'.uuid | Should -Be $script:UuidBottom
		$entries[1].device.'virtual-desktop' | Should -Be $script:D2
	}

	It "keeps the first of several entries when none has the right number" {
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-A' -Number 1 -Uuid $script:UuidTop),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 1 -Uuid $script:UuidBottom)
		)

		$null = Invoke-IdentityRepair

		$entries = @(Get-IdentityFixture)
		$entries.Count | Should -Be 1
		$entries[0].'applied-layout'.uuid | Should -Be $script:UuidTop
	}

	It "takes the number of an attached monitor away from a detached one, but keeps its layout" {
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid9' -Serial 'SERIAL-B' -Number 1 -Uuid $script:UuidBottom),
			(New-IdentityEntry -Instance '4&abc&0&uid8' -Serial 'SERIAL-C' -Number 7 -Uuid $script:UuidBottom),
			(New-IdentityEntry -Instance '4&abc&0&uid1' -Number 1 -Uuid $script:UuidTop)
		)

		$result = Invoke-IdentityRepair

		$result.CorrectedCount | Should -Be 1
		$entries = Get-IdentityFixture
		$entries.Count | Should -Be 3
		$entries[0].device.'monitor-number' | Should -Be 0
		$entries[0].device.'serial-number' | Should -Be 'SERIAL-B'
		$entries[0].'applied-layout'.uuid | Should -Be $script:UuidBottom
		# Number 7 belongs to no attached monitor, so that entry is in nobody's way.
		$entries[1].device.'monitor-number' | Should -Be 7
		(Get-MatchingEntry -Instance '4&abc&0&uid1' -Number 1).'applied-layout'.uuid | Should -Be $script:UuidTop
	}

	Context "One monitor of the model attached" {
		BeforeEach {
			$script:edid = @{ '\\.\DISPLAY1' = 'TWIN001' }
			$script:instance = @{ '\\.\DISPLAY1' = '4&ABC&0&UID1' }
		}

		It "stops the entry of an unplugged twin from answering for it" {
			Set-IdentityFixture @(
				(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 1 -Uuid $script:UuidBottom),
				(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2 -Uuid $script:UuidTop)
			)

			(Invoke-IdentityRepair).Repaired | Should -BeTrue

			$matching = @(Get-MatchingEntry -Instance '4&abc&0&uid1' -Number 1)
			$matching.Count | Should -Be 1
			$matching[0].'applied-layout'.uuid | Should -Be $script:UuidTop
			# The twin's layout waits for it to come back.
			@(Get-IdentityFixture)[0].'applied-layout'.uuid | Should -Be $script:UuidBottom
		}

		It "keeps the only entry usable for a monitor that moved to another port" {
			# FancyZones has nothing under the new instance path yet and finds the old entry by number.
			Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid9' -Serial 'SERIAL-B' -Number 1)

			(Invoke-IdentityRepair).Repaired | Should -BeFalse

			@(Get-MatchingEntry -Instance '4&abc&0&uid1' -Number 1).Count | Should -Be 1
		}

		It "touches nothing when the file only knows this one monitor" {
			Set-IdentityFixture @(
				(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2),
				(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2 -Desktop $script:D2)
			)

			(Invoke-IdentityRepair).Repaired | Should -BeFalse
		}
	}

	It "tells three identical monitors apart" {
		$script:edid['\\.\DISPLAY3'] = 'TWIN001'
		$script:instance['\\.\DISPLAY3'] = '4&ABC&0&UID3'
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 3),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 1),
			(New-IdentityEntry -Instance '4&abc&0&uid3' -Serial 'SERIAL-C' -Number 2)
		)

		$null = Invoke-IdentityRepair

		foreach ($number in 1..3) {
			$matching = @(Get-MatchingEntry -Instance "4&abc&0&uid$number" -Number $number)
			$matching.Count | Should -Be 1
			$matching[0].device.'monitor-instance' | Should -Be "4&abc&0&uid$number"
		}
	}

	It "leaves the entries of every other monitor exactly as they are, in their place" {
		$script:edid['\\.\DISPLAY3'] = 'OTHER01'
		$script:instance['\\.\DISPLAY3'] = '4&ABC&0&UID3'
		Set-IdentityFixture @(
			(New-IdentityEntry -Monitor 'OTHER01' -Instance '4&abc&0&uid3' -Serial 'SERIAL-O' -Number 1),
			(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2)
		)

		$null = Invoke-IdentityRepair

		$entries = Get-IdentityFixture
		$entries[0].device.monitor | Should -Be 'OTHER01'
		$entries[0].device.'serial-number' | Should -Be 'SERIAL-O'
		$entries[0].device.'monitor-number' | Should -Be 1
	}

	It "changes nothing the second time" {
		Set-IdentityFixture @(
			(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2),
			(New-IdentityEntry -Instance '4&abc&0&uid2' -Serial 'SERIAL-B' -Number 1)
		)
		$null = Invoke-IdentityRepair
		$stamp = [System.IO.File]::GetLastWriteTimeUtc($script:path)

		$result = Invoke-IdentityRepair

		$result.Repaired | Should -BeFalse
		$result.CorrectedCount | Should -Be 0
		[System.IO.File]::GetLastWriteTimeUtc($script:path) | Should -Be $stamp
	}

	It "drops the cached state of the file only when it rewrote it" {
		Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid1' -Number 1)
		$null = Invoke-IdentityRepair
		$script:AppliedLayoutsCache.Data | Should -Not -BeNullOrEmpty

		Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid1' -Number 2)
		$null = Invoke-IdentityRepair
		$script:AppliedLayoutsCache.Data | Should -BeNullOrEmpty
	}

	Context "Nothing to tell apart" {
		BeforeEach {
			Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid1' -Serial 'SERIAL-A' -Number 2)
			Mock Save-AppliedFancyZonesLayouts { throw 'must not write' }
		}

		It "does nothing when the file holds one entry per model" {
			$script:edid['\\.\DISPLAY2'] = 'OTHER01'
			(Invoke-IdentityRepair).Repaired | Should -BeFalse
		}

		It "does nothing when one of the identical monitors has no instance path" {
			$script:instance.Remove('\\.\DISPLAY2')
			(Invoke-IdentityRepair).Repaired | Should -BeFalse
		}

		It "does nothing without an identity map" {
			(Repair-FancyZonesMonitorIdentity -DisplayToEdidMap $null -DisplayToInstanceMap $null -AppliedLayoutsPath $script:path).Repaired | Should -BeFalse
		}

		It "does nothing when the file does not exist" {
			$script:path = Join-Path $TestDrive 'no-such-file.json'
			$result = Invoke-IdentityRepair
			$result.Repaired | Should -BeFalse
			$result.Error | Should -BeNullOrEmpty
		}

		It "leaves a file that does not parse untouched and reports it" {
			[System.IO.File]::WriteAllText($script:path, '{ "applied-layouts": [')
			$result = Invoke-IdentityRepair
			$result.Repaired | Should -BeFalse
			$result.Error | Should -Not -BeNullOrEmpty
			Get-Content -LiteralPath $script:path -Raw | Should -Be '{ "applied-layouts": ['
		}
	}

	It "reports a failed write instead of claiming a repair" {
		Set-IdentityFixture @(New-IdentityEntry -Instance '4&abc&0&uid1' -Number 2)
		Mock Save-AppliedFancyZonesLayouts { [PSCustomObject]@{ Written = $false; WrittenAtUtc = $null; Error = 'disk full' } }

		$result = Invoke-IdentityRepair

		$result.Repaired | Should -BeFalse
		$result.Error | Should -Be 'disk full'
	}
}
