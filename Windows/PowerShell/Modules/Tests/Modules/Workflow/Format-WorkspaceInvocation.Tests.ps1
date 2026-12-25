#Requires -Modules Pester

BeforeAll {
	. (Join-Path (Get-RepositoryPath).Modules "Workflow\Functions\Format-WorkspaceInvocation.ps1")
}

Describe "Format-WorkspaceInvocation" {
	It "writes <Expected>" -ForEach @(
		@{ Arguments = @{}; Expected = "Open-Workspace" }
		@{ Arguments = @{ Workspace = 'MyProject' }; Expected = "Open-Workspace -Workspace 'MyProject'" }
		@{ Arguments = @{ Workspace = 'MyProject', 'MyRepo'; Alongside = $true }; Expected = "Open-Workspace -Workspace 'MyProject', 'MyRepo' -Alongside" }
		@{ Arguments = @{ Workspace = 'MyProject'; Project = 'One', 'Two'; Alongside = $true }; Expected = "Open-Workspace -Workspace 'MyProject' -Project 'One', 'Two' -Alongside" }
		@{ Arguments = @{ Workspace = 'MyProject'; ExtraArgs = @('-Override', '-Name', 'some value') }; Expected = "Open-Workspace -Workspace 'MyProject' -Override -Name 'some value'" }
		@{ Arguments = @{ Workspace = 'MyProject'; ExtraArgs = @('-Flag', $false, '-List', @('a', 'b'), '-Count', 3) }; Expected = "Open-Workspace -Workspace 'MyProject' -Flag `$false -List 'a', 'b' -Count '3'" }
		@{ Arguments = @{ Workspace = $null; Project = $null; ExtraArgs = $null }; Expected = "Open-Workspace" }
	) {
		Format-WorkspaceInvocation @Arguments | Should -BeExactly $Expected
	}

	It "keeps a quote inside a name, and runs nothing that a name contains" {
		$name = "It's `$(1 + 1); more"
		$command = Format-WorkspaceInvocation -Workspace $name -ExtraArgs '-Title', $name

		function Open-Workspace { param($Workspace, $Title) $Workspace, $Title }
		& ([scriptblock]::Create($command)) | Should -Be @($name, $name)
	}
}
