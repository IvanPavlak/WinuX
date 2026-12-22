#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. (Join-Path $ModuleRoot "System\Functions\Resolve-OhMyPoshTheme.ps1")
	. (Join-Path $ModuleRoot "System\Functions\Initialize-OhMyPosh.ps1")

	$script:Original = @{}
	foreach ($name in "LOCALAPPDATA", "ProgramFiles", "ProgramFiles(x86)", "Path") {
		$script:Original[$name] = [Environment]::GetEnvironmentVariable($name)
	}

	# Stands in for an installed oh-my-posh.exe: Windows' own hostname.exe, which only prints.
	function New-OhMyPoshStub([string]$Folder) {
		$null = New-Item -ItemType Directory -Path $Folder -Force
		Copy-Item -LiteralPath (Join-Path $env:SystemRoot "System32\hostname.exe") -Destination (Join-Path $Folder "oh-my-posh.exe")
	}
}

AfterAll {
	foreach ($name in $script:Original.Keys) {
		[Environment]::SetEnvironmentVariable($name, $script:Original[$name])
	}
	Remove-Variable -Name OhMyPoshStubRun -Scope Global -ErrorAction SilentlyContinue
}

Describe "Initialize-OhMyPosh" {
	BeforeEach {
		$script:Case = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
		$env:LOCALAPPDATA = Join-Path $script:Case "Local"
		$env:ProgramFiles = Join-Path $script:Case "PF"
		[Environment]::SetEnvironmentVariable("ProgramFiles(x86)", (Join-Path $script:Case "PF86"))
		$env:Path = $script:Original["Path"]

		$script:Folders = @{
			WindowsApps = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps"
			UserMsi     = Join-Path $env:LOCALAPPDATA "Programs\oh-my-posh\bin"
			MachineMsi  = Join-Path $script:Case "PF86\oh-my-posh\bin"
		}

		Mock Get-Command { } -ParameterFilter { "$Name" -eq "oh-my-posh" }
		Mock Resolve-OhMyPoshTheme { "C:\themes\My.omp.json" }
		Mock Write-Host { }
		Mock Invoke-Expression { }
	}

	It "adds the folder of <Expected> to PATH when <Installed> are installed" -ForEach @(
		@{ Installed = "WindowsApps, UserMsi, MachineMsi"; Expected = "WindowsApps" }
		@{ Installed = "UserMsi, MachineMsi"; Expected = "UserMsi" }
		@{ Installed = "MachineMsi"; Expected = "MachineMsi" }
	) {
		foreach ($name in $Installed -split ', ') { New-OhMyPoshStub $script:Folders[$name] }

		. Initialize-OhMyPosh 2>$null

		($env:Path -split ';')[0] | Should -BeExactly $script:Folders[$Expected]
		Should -Invoke Write-Host -Times 0
	}

	It "runs the copy on PATH with the resolved theme and leaves PATH alone" {
		New-OhMyPoshStub $script:Folders.WindowsApps
		$stub = Join-Path $script:Case "on path.ps1"
		Set-Content -LiteralPath $stub -Value '$global:OhMyPoshStubRun = $args -join "|"; "init script"'
		Mock Get-Command { [pscustomobject]@{ Source = $stub } } -ParameterFilter { "$Name" -eq "oh-my-posh" }
		$before = $env:Path

		. Initialize-OhMyPosh

		$global:OhMyPoshStubRun | Should -BeExactly "init|pwsh|--config|C:\themes\My.omp.json"
		$env:Path | Should -BeExactly $before
		Should -Invoke Invoke-Expression -Times 1 -Exactly -ParameterFilter { $Command -eq "init script" }
	}

	It "gives one install hint and initializes nothing when no copy is found" {
		. Initialize-OhMyPosh

		Should -Invoke Write-Host -Times 1 -Exactly
		Should -Invoke Resolve-OhMyPoshTheme -Times 0
		Should -Invoke Invoke-Expression -Times 0
	}
}
