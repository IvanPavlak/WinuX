function Request-BootstrapAnswers {
	<#
	.SYNOPSIS
		Asks every question a Bootstrap run needs, in one go, before the first long step.

	.DESCRIPTION
		Bootstrap calls this at the start, so the rest of the run can be left alone. It goes over
		the steps that may ask something, in the order they run, and calls each one that is on
		with -AskOnly. The step itself decides whether its question is needed on this machine,
		asks it, and returns the answer as a hashtable of its own parameters. Bootstrap passes
		that hashtable to the step when its turn comes, so the step asks nothing then.

		The steps: RenameMachine, MicrosoftActivationScripts and Win11Debloat (only with
		-WithInitialSetup), WSL (the password of a new account), CondaEnvironments (the Terms of
		Service), NuGetConfig and NpmConfig (tokens), every PersonalSteps function that has an
		-AskOnly parameter and applies to this machine type, and the restart at the end.

		A function joins in by having an -AskOnly switch that asks, changes nothing, and returns
		a hashtable of its other parameters, or nothing when it has no question. It prints
		nothing but the question: its title and status belong to the real run.

		Not covered, because the question belongs to another program: the menus of Microsoft
		Activation Scripts and of Win11Debloat's Debloat option (both open right after these
		questions), an installer window, the sign-ins of AiProfileInit, a PersonalSteps Command,
		and the first-launch setup of a WSL distribution without DefaultWSLUsername.

		When nobody can answer (Test-InteractiveSession) nothing is asked and the result is
		empty: every step then behaves as it does on its own. The same goes for a single step
		whose question fails; the failure is a warning.

	.PARAMETER Steps
		The step map of this run, from Resolve-BootstrapSteps.

	.PARAMETER WithInitialSetup
		Includes the questions of the first-time-only steps.

	.OUTPUTS
		[hashtable] Function name => hashtable of parameters. A function without an answer has no key.

	.EXAMPLE
		$answers = Request-BootstrapAnswers -Steps (Resolve-BootstrapSteps)
		Asks what a run without -WithInitialSetup needs to know.
	#>
	[CmdletBinding()]
	[OutputType([hashtable])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[System.Collections.IDictionary]$Steps,

		[Parameter()]
		[switch]$WithInitialSetup
	)

	$answers = @{}
	if (-not (Test-InteractiveSession)) {
		Write-LogDebug "Nobody can answer a question => every step decides on its own"
		return $answers
	}

	$functions = [System.Collections.Generic.List[string]]::new()
	if ($WithInitialSetup) {
		if ($Steps['RenameMachine']) { $functions.Add('Rename-Machine') }
		if ($Steps['MicrosoftActivationScripts']) { $functions.Add('Start-MicrosoftActivationScripts') }
		if ($Steps['Win11Debloat']) { $functions.Add('Start-Win11Debloat') }
	}
	if ($Steps['WSL']) { $functions.Add('Configure-WSL') }

	foreach ($personalStep in @(Get-ConfigSetting -Path 'BootstrapConfig.PersonalSteps' -Default @())) {
		$isEntry = $personalStep -is [System.Collections.IDictionary]
		$name = if ($isEntry) { [string]$personalStep['Function'] } else { "$personalStep" }
		$scope = if ($isEntry -and $null -ne $personalStep['Machine']) { "$($personalStep['Machine'])" } else { "All" }
		if (-not $name -or $functions -contains $name) { continue }
		$command = Get-Command $name -ErrorAction SilentlyContinue
		if (-not $command -or -not $command.Parameters -or -not $command.Parameters.ContainsKey('AskOnly')) { continue }
		if (Test-MachineTypeScope -Scope $scope -Context "PersonalSteps [$name]") { $functions.Add($name) }
	}

	if ($Steps['CondaEnvironments']) { $functions.Add('Create-CondaEnvironments') }
	if ($Steps['NuGetConfig']) { $functions.Add('Configure-NuGetConfig') }
	if ($Steps['NpmConfig']) { $functions.Add('Configure-NpmConfig') }
	$functions.Add('Restart-Machine')

	Write-LogTitle "Questions First"
	Write-LogStep "Everything this run needs to know is asked now, the rest runs on its own"

	# A function that is both a step and a personal step is asked once.
	foreach ($function in $functions | Select-Object -Unique -CaseInsensitive) {
		try {
			$answer = & $function -AskOnly | Where-Object { $_ -is [System.Collections.IDictionary] } | Select-Object -Last 1
			if ($answer) { $answers[$function] = $answer }
		}
		catch {
			Write-LogWarning "[$function] could not ask its question now and may ask later => $($_.Exception.Message)"
		}
	}

	return $answers
}
