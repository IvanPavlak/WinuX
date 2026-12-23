#Requires -Modules Pester

BeforeAll {
	$script:OriginalConfiguration = $global:Configuration
	$script:OriginalMachineType = $global:MachineType

	$ModuleRoot = (Get-RepositoryPath).Modules
	. "$ModuleRoot\Bootstrap\Functions\Request-BootstrapAnswers.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Test-MachineTypeScope.ps1"

	# Stand-ins for the steps: each records that it was asked, and fails when it is run for real.
	$script:StepFunctions = @('Rename-Machine', 'Start-MicrosoftActivationScripts', 'Start-Win11Debloat', 'Configure-WSL', 'Create-CondaEnvironments', 'Configure-NuGetConfig', 'Configure-NpmConfig', 'Restart-Machine', 'Install-MyTool')
	foreach ($name in $script:StepFunctions) {
		Set-Item -Path "Function:$name" -Value ([scriptblock]::Create("param([switch]`$AskOnly) if (-not `$AskOnly) { throw 'ran' }; `$script:Asked.Add('$name'); @{ From = '$name' }"))
	}
	function Install-SilentTool { throw 'ran' }
}

AfterAll {
	$global:Configuration = $script:OriginalConfiguration
	$global:MachineType = $script:OriginalMachineType
}

Describe "Request-BootstrapAnswers" {
	BeforeEach {
		$script:Asked = [System.Collections.Generic.List[string]]::new()
		$script:Steps = @{ RenameMachine = $true; MicrosoftActivationScripts = $true; Win11Debloat = $true; WSL = $true; CondaEnvironments = $true; NuGetConfig = $true; NpmConfig = $true }
		$global:MachineType = 'Test'
		$global:Configuration = @{ ValidMachineTypes = @('PC', 'Test'); BootstrapConfig = @{ PersonalSteps = @() } }

		Mock Test-InteractiveSession { $true }
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogWarning { }
		Mock Write-LogDebug { }
	}

	It "asks every enabled step in order and returns each answer under its function" {
		$answers = Request-BootstrapAnswers -Steps $script:Steps -WithInitialSetup

		$script:Asked | Should -Be @('Rename-Machine', 'Start-MicrosoftActivationScripts', 'Start-Win11Debloat', 'Configure-WSL', 'Create-CondaEnvironments', 'Configure-NuGetConfig', 'Configure-NpmConfig', 'Restart-Machine')
		$answers.Count | Should -Be 8
		$answers['Configure-WSL'].From | Should -Be 'Configure-WSL'
	}

	It "leaves out the first-time steps without -WithInitialSetup and every step that is off" {
		$script:Steps.WSL = $false
		$script:Steps.NpmConfig = $false

		Request-BootstrapAnswers -Steps $script:Steps | Out-Null

		$script:Asked | Should -Be @('Create-CondaEnvironments', 'Configure-NuGetConfig', 'Restart-Machine')
	}

	It "asks a personal step that has -AskOnly and applies to this machine type" {
		$global:Configuration.BootstrapConfig.PersonalSteps = @('Install-SilentTool', @{ Function = 'Install-MyTool'; Machine = 'Test' }, @{ Command = 'mytool.exe' })
		(Request-BootstrapAnswers -Steps @{})['Install-MyTool'].From | Should -Be 'Install-MyTool'

		$global:Configuration.BootstrapConfig.PersonalSteps = @(@{ Function = 'Install-MyTool'; Machine = 'PC' })
		(Request-BootstrapAnswers -Steps @{}).ContainsKey('Install-MyTool') | Should -BeFalse
	}

	It "asks once for a function that is both a step and a personal step" {
		$global:Configuration.BootstrapConfig.PersonalSteps = @('Configure-NpmConfig')

		Request-BootstrapAnswers -Steps @{ NpmConfig = $true } | Out-Null

		$script:Asked | Should -Be @('Configure-NpmConfig', 'Restart-Machine')
	}

	It "warns about a question that fails and still asks the others" {
		function Configure-WSL { param([switch]$AskOnly) throw 'no console' }

		$answers = Request-BootstrapAnswers -Steps $script:Steps

		$answers.ContainsKey('Configure-WSL') | Should -BeFalse
		$answers.ContainsKey('Restart-Machine') | Should -BeTrue
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -match 'Configure-WSL' }
	}

	It "asks nothing when nobody can answer" {
		Mock Test-InteractiveSession { $false }

		(Request-BootstrapAnswers -Steps $script:Steps -WithInitialSetup).Count | Should -Be 0
		$script:Asked.Count | Should -Be 0
	}
}
