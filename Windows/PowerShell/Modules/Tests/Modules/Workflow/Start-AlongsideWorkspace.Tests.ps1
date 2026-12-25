#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	. "$ModuleRoot\Workflow\Functions\Format-WorkspaceInvocation.ps1"
	. "$ModuleRoot\Workflow\Functions\Start-AlongsideWorkspace.ps1"

	# Stand-ins for the other modules, so that no terminal is opened and no real window is read
	function Open-Terminal { param($Command, $WindowId) }
	function Clear-WindowCache { }
	function Get-WindowsTerminalWindow { }
}

Describe "Start-AlongsideWorkspace" {
	BeforeEach {
		$script:terminal = $null
		$script:windows = @(11, 12)
		$script:comesUp = $true

		Mock Clear-WindowCache { }
		Mock Start-Sleep { }
		Mock Write-LogDebug { }
		Mock Write-LogError { }
		Mock Write-LogWarning { }
		Mock Get-WindowsTerminalWindow { $script:windows | ForEach-Object { [PSCustomObject]@{ Handle = [IntPtr]$_ } } }
		Mock Open-Terminal {
			$script:terminal = [PSCustomObject]@{ Command = $Command; WindowId = $WindowId }
			if ($script:comesUp) { $script:windows += 13 }
		}
	}

	It "opens the workspaces alongside, in a window the new shell knows by its ID" {
		$start = [DateTimeOffset]::Parse('2026-01-02T03:04:05Z', [cultureinfo]::InvariantCulture)

		Start-AlongsideWorkspace -Workspace 'MyProject', 'MyRepo' -Project 'One' -ExtraArgs '-Override' -StartUtc $start | Should -BeTrue

		{ [guid]::Parse($script:terminal.WindowId) } | Should -Not -Throw
		$script:terminal.Command -split '; ' | Should -Be @(
			'$env:WT_PROJECT_TAB = $null'
			"`$env:WT_WINDOW_ID = '$($script:terminal.WindowId)'"
			"`$env:OPEN_WORKSPACE_START_UTC = '$($start.ToString('o'))'"
			"`$env:OPEN_WORKSPACE_ALONGSIDE_SHELL = '1'"
			"Open-Workspace -Workspace 'MyProject', 'MyRepo' -Project 'One' -Alongside -Override"
		)
	}

	It "does not look for the window without a timeout" {
		$script:comesUp = $false

		Start-AlongsideWorkspace -Workspace 'MyProject' | Should -BeTrue

		Should -Invoke Get-WindowsTerminalWindow -Times 0 -Exactly
		Should -Invoke Start-Sleep -Times 0 -Exactly
	}

	It "returns once the new window is there, past the cached window list" {
		Start-AlongsideWorkspace -Workspace 'MyProject' -TimeoutSeconds 10 | Should -BeTrue

		Should -Invoke Start-Sleep -Times 1 -Exactly
		Should -Invoke Clear-WindowCache -Times 2 -Exactly
		Should -Invoke Write-LogError -Times 0 -Exactly
	}

	It "does not take a window that closed meanwhile for a missing one" {
		Mock Open-Terminal { $script:windows = @(12, 13) }

		Start-AlongsideWorkspace -Workspace 'MyProject' -TimeoutSeconds 10 | Should -BeTrue
	}

	It "says how to open the workspace when the window does not come up" {
		$script:comesUp = $false
		# Real time, or the loop would spin for the whole second
		Mock Start-Sleep { [System.Threading.Thread]::Sleep(100) }

		Start-AlongsideWorkspace -Workspace 'MyProject' -TimeoutSeconds 1 | Should -BeFalse

		Should -Invoke Write-LogError -Times 1 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like "*Open-Workspace -Workspace 'MyProject' -Alongside" }
	}
}
