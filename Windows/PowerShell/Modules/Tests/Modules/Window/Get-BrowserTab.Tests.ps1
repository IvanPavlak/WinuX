#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Window\Functions\Get-BrowserTab.ps1"
}

Describe "Get-BrowserTab" {
	# Reading real tabs needs a live browser; the readable paths are covered through the mocks of
	# every caller. These cover the ways a read comes back empty.
	BeforeEach {
		Mock Write-LogDebug { }
		Mock Start-Sleep { }
	}

	It "returns nothing for a zero handle" {
		@(Get-BrowserTab -WindowHandle ([IntPtr]::Zero)).Count | Should -Be 0
	}

	It "returns nothing, without throwing, for a handle that is no window" {
		{ $script:Tabs = @(Get-BrowserTab -WindowHandle ([IntPtr]0x7FFFFFF0) -TimeoutMilliseconds 0) } | Should -Not -Throw
		$script:Tabs.Count | Should -Be 0
	}
}
