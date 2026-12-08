#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Application\Functions\Confirm-ExternalTool.ps1"

	# Everything Confirm-ExternalTool calls is a stand-in: no test looks at the real PATH, asks a
	# real question or starts an installer. The tools are made-up names, so an installed program
	# can never answer for one.
	function Test-ExternalTool { param([string]$Name) }
	function Get-ExternalToolSettings { }
	function Resolve-ExternalToolPackage { param([string]$Name) }
	function Invoke-ExternalToolInstall { param([string]$PackageManager, [string]$Id) }
	function Update-SessionPath { }
	function Test-InteractiveSession { }
	function Resolve-Selection { param([string]$MenuTitle, [string]$ConfirmationMessage) }

	if (-not (Get-Command Write-LogError -ErrorAction SilentlyContinue)) { function Write-LogError { param([string]$Message) } }
	if (-not (Get-Command Write-LogTitle -ErrorAction SilentlyContinue)) { function Write-LogTitle { param([string]$Message, [switch]$BlankLineAfter) } }
}

Describe "Confirm-ExternalTool" {
	BeforeEach {
		# The machine: which tools are on PATH, what the catalog knows, what an install does.
		$script:Present = [System.Collections.Generic.List[string]]::new()
		$script:Catalog = @{
			'winux-tool-one' = 'Vendor.ToolOne'
			'winux-tool-two' = 'Vendor.ToolTwo'
		}
		$script:Mode = "Ask"
		$script:Interactive = $true
		$script:Answer = "Yes"
		$script:InstallExitCode = 0
		$script:InstallMakesToolAppear = $true
		$script:Installed = [System.Collections.Generic.List[string]]::new()

		Mock Test-ExternalTool { $script:Present -contains $Name }
		Mock Get-ExternalToolSettings { @{ Mode = $script:Mode; Tools = @{} } }
		Mock Resolve-ExternalToolPackage {
			$id = $script:Catalog[$Name]
			[pscustomobject]@{
				Name           = $Name
				PackageManager = if ($id) { 'WinGet' } else { $null }
				Id             = $id
				Hint           = if ($id) { "winget install $id" } else { "" }
				CanInstall     = [bool]$id
			}
		}
		Mock Invoke-ExternalToolInstall {
			$script:Installed.Add($Id)
			if ($script:InstallMakesToolAppear) {
				$script:Present.Add(($script:Catalog.Keys | Where-Object { $script:Catalog[$_] -eq $Id }))
			}
			$script:InstallExitCode
		}
		Mock Update-SessionPath { }
		Mock Test-InteractiveSession { $script:Interactive }
		Mock Resolve-Selection { $script:Answer }
		Mock Write-LogError { }
		Mock Write-LogTitle { }
	}

	Context "nothing is missing" {
		It "returns true without asking, installing or reading the catalog" {
			$script:Present.Add('winux-tool-one')

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeTrue

			Should -Invoke Resolve-ExternalToolPackage -Times 0 -Exactly
			Should -Invoke Resolve-Selection -Times 0 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 0 -Exactly
		}
	}

	Context "a missing tool the catalog knows" {
		It "installs it on Yes, refreshes PATH and returns true" {
			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeTrue

			Should -Invoke Resolve-Selection -Times 1 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 1 -Exactly -ParameterFilter { $PackageManager -eq 'WinGet' -and $Id -eq 'Vendor.ToolOne' }
			Should -Invoke Update-SessionPath -Times 1 -Exactly
			Should -Invoke Write-LogTitle -Times 1 -Exactly -ParameterFilter { $Message -eq "Installing winux-tool-one with WinGet" -and $BlankLineAfter }
			Should -Invoke Write-LogError -Times 0 -Exactly
		}

		It "installs nothing on No and returns false" {
			$script:Answer = "No"

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
		}

		It "does not ask and installs nothing when nobody can answer" {
			$script:Interactive = $false

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Resolve-Selection -Times 0 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
		}

		It "does not ask and installs nothing when Mode is Never" {
			$script:Mode = "Never"

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Resolve-Selection -Times 0 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
		}

		It "counts a tool that is found after a non-zero exit code as installed" {
			$script:InstallExitCode = 1

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeTrue

			Should -Invoke Write-LogError -Times 0 -Exactly
		}

		It "returns false when the install fails and the tool is still missing" {
			$script:InstallExitCode = 1
			$script:InstallMakesToolAppear = $false

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Write-LogError -Times 1 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { "$Message" -like "*exit code 1*" }
		}

		It "returns false when the install succeeds but the session cannot find the tool" {
			$script:InstallMakesToolAppear = $false

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Update-SessionPath -Times 1 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { "$Message" -like "*new terminal*" }
		}
	}

	Context "a missing tool the catalog does not know" {
		It "does not ask, installs nothing and returns false" {
			Confirm-ExternalTool -Name winux-tool-unknown -PassThru | Should -BeFalse

			Should -Invoke Resolve-Selection -Times 0 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
		}

		It "installs none of the others either when one of several cannot be installed" {
			Confirm-ExternalTool -Name winux-tool-one, winux-tool-unknown -PassThru | Should -BeFalse

			Should -Invoke Resolve-Selection -Times 0 -Exactly
			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 2 -Exactly
		}
	}

	Context "several tools" {
		It "asks once and installs every missing one in order" {
			Confirm-ExternalTool -Name winux-tool-one, winux-tool-two -PassThru | Should -BeTrue

			Should -Invoke Resolve-Selection -Times 1 -Exactly
			$script:Installed | Should -Be @('Vendor.ToolOne', 'Vendor.ToolTwo')
		}

		It "leaves a tool that is already there alone" {
			$script:Present.Add('winux-tool-one')

			Confirm-ExternalTool -Name winux-tool-one, winux-tool-two -PassThru | Should -BeTrue

			$script:Installed | Should -Be @('Vendor.ToolTwo')
		}

		It "stops at the first tool that does not appear" {
			$script:InstallMakesToolAppear = $false

			Confirm-ExternalTool -Name winux-tool-one, winux-tool-two -PassThru | Should -BeFalse

			$script:Installed | Should -Be @('Vendor.ToolOne')
		}

		It "asks once for a tool named twice" {
			Confirm-ExternalTool -Name winux-tool-one, winux-tool-one -PassThru | Should -BeTrue

			$script:Installed | Should -Be @('Vendor.ToolOne')
		}
	}

	Context "a configuration that cannot be read" {
		It "installs nothing and returns false" {
			Mock Get-ExternalToolSettings { throw "ExternalTools: Mode must be `"Ask`" or `"Never`", not [Sometimes]." }

			Confirm-ExternalTool -Name winux-tool-one -PassThru | Should -BeFalse

			Should -Invoke Invoke-ExternalToolInstall -Times 0 -Exactly
			Should -Invoke Write-LogError -Times 1 -Exactly
		}
	}

	Context "without -PassThru" {
		BeforeAll {
			# Runs a function that calls Confirm-ExternalTool for one missing tool in an isolated
			# runspace. The refusal ends with throw [PipelineStoppedException], which no
			# try/catch (and so no Should -Throw) can observe: in a child runspace it only stops
			# that runspace, whose InvocationStateInfo then reports State = Stopped. The
			# collaborators are recording stubs and every call lands in Calls.
			$script:FunctionFile = "$ModuleRoot\Application\Functions\Confirm-ExternalTool.ps1"
			$script:InvokeIsolated = {
				param(
					[string]$Answer = "No",
					[bool]$Present = $false,
					[bool]$InstallMakesToolAppear = $true
				)

				$calls = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
				$powershell = [powershell]::Create()
				try {
					$null = $powershell.AddScript({
							param($FunctionFile, $Answer, $Present, $InstallMakesToolAppear, $Calls)

							. $FunctionFile
							$script:Found = $Present

							function Test-ExternalTool { param($Name) $script:Found }
							function Get-ExternalToolSettings { @{ Mode = "Ask"; Tools = @{} } }
							function Resolve-ExternalToolPackage {
								param($Name)
								[pscustomobject]@{ Name = $Name; PackageManager = "WinGet"; Id = "Vendor.ToolOne"; CanInstall = $true; Hint = "winget install Vendor.ToolOne" }
							}
							function Test-InteractiveSession { $true }
							function Resolve-Selection { $Calls.Enqueue("Resolve-Selection"); $Answer }
							function Invoke-ExternalToolInstall {
								$Calls.Enqueue("Invoke-ExternalToolInstall")
								$script:Found = $InstallMakesToolAppear
								0
							}
							function Update-SessionPath { }
							function Write-LogTitle { }
							function Write-LogError { $Calls.Enqueue("Write-LogError") }

							function Invoke-WinuxToolCaller {
								Confirm-ExternalTool -Name winux-tool-one
								$Calls.Enqueue("NextLine")
							}

							Invoke-WinuxToolCaller
							$Calls.Enqueue("Returned")
						}).AddArgument($script:FunctionFile).AddArgument($Answer).AddArgument($Present).AddArgument($InstallMakesToolAppear).AddArgument($calls)

					$output = $powershell.Invoke()

					[pscustomobject]@{
						State  = [string]$powershell.InvocationStateInfo.State
						Reason = $powershell.InvocationStateInfo.Reason
						Output = @($output)
						Errors = @($powershell.Streams.Error | ForEach-Object { "$_" })
						Calls  = @($calls.ToArray())
					}
				}
				finally {
					$powershell.Dispose()
				}
			}
		}

		It "returns nothing and lets the caller go on when the tool is there" {
			$result = & $script:InvokeIsolated -Present $true

			$result.State | Should -Be "Completed" -Because "errors: $($result.Errors -join '; ')"
			$result.Output.Count | Should -Be 0
			$result.Calls | Should -Be @("NextLine", "Returned")
		}

		It "returns nothing and lets the caller go on after a successful install" {
			$result = & $script:InvokeIsolated -Answer "Yes"

			$result.State | Should -Be "Completed" -Because "errors: $($result.Errors -join '; ')"
			$result.Output.Count | Should -Be 0
			$result.Calls | Should -Be @("Resolve-Selection", "Invoke-ExternalToolInstall", "NextLine", "Returned")
		}

		It "stops the calling command on No, after the report, without an error record" {
			$result = & $script:InvokeIsolated -Answer "No"

			$result.State | Should -Be "Stopped" -Because "errors: $($result.Errors -join '; ')"
			$result.Reason | Should -BeOfType ([System.Management.Automation.PipelineStoppedException])
			$result.Errors.Count | Should -Be 0
			$result.Calls | Should -Be @("Resolve-Selection", "Write-LogError")
		}

		It "stops the calling command when the tool is still missing after the install" {
			$result = & $script:InvokeIsolated -Answer "Yes" -InstallMakesToolAppear $false

			$result.State | Should -Be "Stopped" -Because "errors: $($result.Errors -join '; ')"
			$result.Reason | Should -BeOfType ([System.Management.Automation.PipelineStoppedException])
			$result.Calls | Should -Be @("Resolve-Selection", "Invoke-ExternalToolInstall", "Write-LogError")
		}
	}
}
