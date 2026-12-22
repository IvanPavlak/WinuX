#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\System\Functions\Get-WinGetInstalledApps.ps1"
	# Dot-sourced so it exists to Mock: every call to winget goes through it.
	. "$ModuleRoot\System\Functions\Invoke-PackageManagerCommand.ps1"
}

Describe "Get-WinGetInstalledApps" {
	BeforeEach {
		Mock Write-LogWarning { }
		$script:ExportFile = $null
		$script:UpdateExitCode = 0
		$script:UpdateLines = @(
			'Name     Id           Version   Available  Source'
			'-------------------------------------------------'
			'Git LFS  Git.GitLFS   3.6.1     3.7.0      winget'
			'1 upgrades available.'
			'The following packages have an upgrade available, but require explicit targeting for upgrade:'
			'Named    Some.Named   1.0       2.0        winget'
		)

		Mock Invoke-PackageManagerCommand {
			$script:ExportFile = $Arguments[[array]::IndexOf($Arguments, '--output') + 1]
			Set-Content -LiteralPath $script:ExportFile -Value '{"Sources":[{"SourceDetails":{"Name":"winget"},"Packages":[{"PackageIdentifier":"Git.Git","Version":"2.50"},{"PackageIdentifier":"Git.GitLFS","Version":"3.6.1"},{"PackageIdentifier":"Some.Named","Version":"1.0"}]},{"SourceDetails":{"Name":"msstore"},"Packages":[{"PackageIdentifier":"9P6K58THS811","Version":"1.1"}]}]}'
			$global:LASTEXITCODE = 0
		} -ParameterFilter { $Arguments[0] -eq 'export' }
		Mock Invoke-PackageManagerCommand {
			$global:LASTEXITCODE = $script:UpdateExitCode
			$script:UpdateLines
		} -ParameterFilter { $Arguments[0] -eq 'upgrade' }
	}

	It "returns every installed app of every source with its version" {
		$apps = @(Get-WinGetInstalledApps)

		$apps.Id | Should -Be @('Git.Git', 'Git.GitLFS', 'Some.Named', '9P6K58THS811')
		$apps[1].Version | Should -Be '3.6.1'
		$apps[3].Source | Should -Be 'msstore'
	}

	It "marks an update only for an ID listed as a whole, explicitly targeted apps included" {
		# Git.Git is part of Git.GitLFS, and must not count as listed.
		(Get-WinGetInstalledApps | Where-Object UpdateAvailable).Id | Should -Be @('Git.GitLFS', 'Some.Named')
	}

	It "reads an empty update list as no updates, whichever code winget answers with" -ForEach @(
		@{ Code = -1978335212 }
		@{ Code = -1978335189 }
	) {
		$script:UpdateExitCode = $Code
		$script:UpdateLines = @('Nothing found.')

		@(Get-WinGetInstalledApps | Where-Object UpdateAvailable) | Should -BeNullOrEmpty
	}

	It "throws when the update list fails, so it never reads as nothing to update" {
		$script:UpdateExitCode = 5

		{ Get-WinGetInstalledApps } | Should -Throw
	}

	It "throws when winget writes no export" {
		Mock Invoke-PackageManagerCommand { $global:LASTEXITCODE = 1 } -ParameterFilter { $Arguments[0] -eq 'export' }

		{ Get-WinGetInstalledApps } | Should -Throw
	}

	It "warns when winget shortened a cell of the update list" {
		$script:UpdateLines = @("Long  Some.Very.Long$([char]0x2026)  1.0  2.0  winget")

		Get-WinGetInstalledApps | Out-Null

		Should -Invoke Write-LogWarning -Times 1 -Exactly
	}

	It "removes its temporary file" {
		Get-WinGetInstalledApps | Out-Null

		Test-Path -LiteralPath $script:ExportFile | Should -BeFalse
	}
}
