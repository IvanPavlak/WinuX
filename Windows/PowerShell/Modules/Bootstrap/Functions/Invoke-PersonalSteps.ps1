function Invoke-PersonalSteps {
	<#
	.SYNOPSIS
		Runs the fork-defined personal install steps from BootstrapConfig.PersonalSteps, machine-gated.

	.DESCRIPTION
		Executes the optional, fork-defined bootstrap steps listed in BootstrapConfig.PersonalSteps
		(set in Configuration.local.psd1). When nothing applies - the list is empty (the base
		configuration ships it empty) or every entry is gated to other machine types - it reports
		so with a warning naming the current machine type. Called automatically by Bootstrap right
		after Upgrade-All.

		Each entry is one of:
		- a plain function name: runs on every machine type;
		- @{ Function = "Name"; Machine = "PC/Laptop" }: a function the fork's modules export;
		- @{ Command = "{Dev}\MyRepo\install.ps1"; Arguments = @("deploy"); Machine = "All";
		  Elevation = "Administrator"; Interactive = $true }: an external program or script (.ps1, .exe, .cmd, .bat),
		  run through Invoke-PersonalStepCommand.

		Machine is gated exactly like the app CSVs' Machine column - scope tokens are validated by
		Test-MachineTypeScope, so unknown machine types are reported instead of silently never
		matching. Entries whose machine scope does not cover the current machine type are skipped
		silently (a debug line records the skip).

		A Command is a full path or a bare program name. Placeholders ({Dev}, {User},
		{MachineType}, {RepoRoot}) and %VARIABLES% are expanded in Command and in every Arguments
		string; write paths with backslashes, in Arguments too (a "/" path that expands to a drive
		becomes a WSL /mnt path). A path must be absolute after expansion and must
		exist; it runs in its own folder. A bare name is looked up on PATH and runs in the current
		folder. Elevation = "Administrator" marks an entry that needs administrator rights: it is
		only allowed on a Command entry and is announced before the entry runs. Bootstrap already
		runs elevated, so on Windows every entry runs as Administrator; the marker says which
		entries need it.

		What a Command prints is shown line by line and kept in the Bootstrap log. Interactive = $true
		gives it the console itself instead: for a program that asks something, draws a menu, or
		prints what must not end up in the log. The log then has none of its output. A function that
		calls a program gets its errors into the log with Invoke-LoggedCommand.

		Failures never stop the other entries:
		- a configuration error (unknown key, both Function and Command, Arguments, Elevation
		  or Interactive on a Function entry, an Elevation other than "Administrator", an Interactive
		  that is not $true or $false, a relative or missing path, a file type other
		  than .ps1, .exe, .cmd or .bat) is
		  logged as an error and the entry is not run;
		- a Command that exits non-zero, or a function that throws, is logged as an error;
		- a function or bare program name that cannot be found is skipped with a warning.
		The names of the entries that failed are written to the pipeline at the end (nothing when
		every entry succeeded); Bootstrap reports them before it finishes. Everything the steps
		print goes to the console, never to the pipeline.

		Every entry runs again on every Bootstrap: write steps that are safe to rerun.

		Requires administrator privileges - personal steps install software. The check runs up
		front via Test-AdminPrivileges, so a non-elevated invocation fails fast (offering the
		elevated rerun) instead of aborting mid-run inside a step.

	.PARAMETER Answers
		What Request-BootstrapAnswers returned: function name => hashtable of parameters. A
		Function entry found in it runs with those parameters, so it does not ask again.

	.EXAMPLE
		Invoke-PersonalSteps
		Runs every configured personal step applicable to the current machine type.

	.EXAMPLE
		$failed = @(Invoke-PersonalSteps)
		Runs the steps and keeps the names of the ones that failed.
	#>
	[CmdletBinding()]
	[OutputType([string])]
	param(
		[Parameter()]
		[hashtable]$Answers = @{}
	)

	Test-AdminPrivileges

	Write-LogTitle "Invoking Personal Steps"

	$personalSteps = @((Get-ConfigSetting -Path 'BootstrapConfig.PersonalSteps' -Default @()) | Where-Object { $_ })
	$validKeys = @('Function', 'Command', 'Arguments', 'Machine', 'Elevation', 'Interactive')

	# Placeholder expansion as Set-LoginItems does it: Expand-Hashtable needs every base path, and
	# without them the tokens stay as written (a path then reports as not found).
	$basePaths = Get-ConfigSetting -Path 'BasePaths' -Default @{}
	$machinePaths = if ($basePaths -is [System.Collections.IDictionary]) { $basePaths[$global:MachineType] } else { $null }
	$devPath = if ($machinePaths) { [string]$machinePaths.Dev } else { '' }
	$userPath = if ($machinePaths) { [string]$machinePaths.User } else { '' }
	$repoRoot = [string]$global:MachineSpecificPaths.Projects.Self.Root

	# Set once any entry's machine scope covers this machine (resolvable or not). When nothing
	# applies - empty list, or every entry gated to other machine types - say so, instead of
	# ending silently under the title (out-of-scope skips only log at debug level).
	$anyStepInScope = $false
	$failed = [System.Collections.Generic.List[string]]::new()

	foreach ($personalStep in $personalSteps) {
		$isEntry = $personalStep -is [System.Collections.IDictionary]
		$functionName = if ($isEntry) { [string]$personalStep['Function'] } else { "$personalStep" }
		$command = if ($isEntry) { [string]$personalStep['Command'] } else { '' }
		$stepName = if ($functionName) { $functionName } else { $command }
		$stepScope = if ($isEntry -and $null -ne $personalStep['Machine']) { "$($personalStep['Machine'])" } else { "All" }

		if (-not $stepName) {
			Write-LogWarning "Personal step entry has neither a Function nor a Command - skipping"
			continue
		}

		$errors = @()
		if ($isEntry) {
			$errors = @(foreach ($key in @($personalStep.Keys)) {
					if ($key -notin $validKeys) { "unknown key [$key] - valid keys: $($validKeys -join ', ')" }
				})
			if ($functionName -and $command) { $errors += 'give either Function or Command, not both' }
			if ($functionName -and $null -ne $personalStep['Arguments']) { $errors += 'Arguments is only allowed on a Command entry' }
			if ($null -ne $personalStep['Elevation']) {
				if ($functionName) { $errors += 'Elevation is only allowed on a Command entry' }
				elseif ("$($personalStep['Elevation'])" -ne 'Administrator') { $errors += "Elevation must be Administrator, not [$($personalStep['Elevation'])]" }
			}
		}
		if ($isEntry -and $null -ne $personalStep['Interactive']) {
			if ($functionName) { $errors += 'Interactive is only allowed on a Command entry' }
			elseif ($personalStep['Interactive'] -isnot [bool]) { $errors += "Interactive must be `$true or `$false, not [$($personalStep['Interactive'])]" }
		}
		if ($errors.Count -gt 0) {
			Write-LogError "Personal step [$stepName] not run => $($errors -join '; ')"
			$failed.Add($stepName)
			continue
		}

		if (-not (Test-MachineTypeScope -Scope $stepScope -Context "PersonalSteps [$stepName]")) {
			Write-LogDebug "Personal step [$stepName] skipped (machine scope => [$stepScope])"
			continue
		}

		$anyStepInScope = $true

		if ($functionName) {
			if (-not (Get-Command $functionName -ErrorAction SilentlyContinue)) {
				Write-LogWarning "Personal step [$functionName] not found - skipping"
				continue
			}
			try {
				$answer = $Answers[$functionName] ?? @{}
				& $functionName @answer | Out-Host
			}
			catch {
				Write-LogError "Personal step [$functionName] failed => $($_.Exception.Message)"
				$failed.Add($functionName)
			}
			continue
		}

		# Command first, then each argument. Only the command's slashes become backslashes:
		# Expand-Hashtable turns a "/" path into a WSL /mnt path, and an argument may be a switch.
		$values = @($command -replace '/', '\') + @(@($personalStep['Arguments']) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
		$expanded = @(foreach ($value in $values) {
				if ($value.Contains('{') -and $devPath -and $userPath -and $global:MachineType) {
					$value = [string](Expand-Hashtable -Source $value -DevPath $devPath -UserPath $userPath -MachineTypeName $global:MachineType -RepoRoot $repoRoot)
				}
				[Environment]::ExpandEnvironmentVariables($value)
			})
		$commandPath = $expanded[0]
		$arguments = @($expanded | Select-Object -Skip 1)

		$workingDirectory = $null
		if ($commandPath.Contains('\')) {
			if (-not [System.IO.Path]::IsPathFullyQualified($commandPath)) {
				Write-LogError "Personal step [$command] not run => the path must be absolute after expansion => [$commandPath]"
				$failed.Add($command)
				continue
			}
			if (-not (Test-Path -LiteralPath $commandPath -PathType Leaf)) {
				Write-LogError "Personal step [$command] not run => file not found => [$commandPath]"
				$failed.Add($command)
				continue
			}
			$workingDirectory = Split-Path -Parent $commandPath
		}
		else {
			$resolved = Get-Command $commandPath -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
			if (-not $resolved) {
				Write-LogWarning "Personal step [$command] not found - skipping"
				continue
			}
			$commandPath = $resolved.Source
		}

		if ([System.IO.Path]::GetExtension($commandPath).ToLowerInvariant() -notin '.ps1', '.exe', '.cmd', '.bat') {
			Write-LogError "Personal step [$command] not run => supported file types are .ps1, .exe, .cmd and .bat => [$commandPath]"
			$failed.Add($command)
			continue
		}

		if ($personalStep['Elevation']) {
			Write-LogWarning "Personal step [$command] runs as Administrator"
		}
		Write-LogStep "Personal step => $commandPath $($arguments -join ' ')"

		$exitCode = Invoke-PersonalStepCommand -Path $commandPath -Arguments $arguments -WorkingDirectory $workingDirectory -Interactive:([bool]$personalStep['Interactive'])
		if ($exitCode -ne 0) {
			Write-LogError "Personal step [$command] failed with exit code $exitCode"
			$failed.Add($command)
		}
	}

	if (-not $anyStepInScope -and $failed.Count -eq 0) {
		Write-LogWarning "No personal steps configured for this [$global:MachineType] machine!"
	}

	foreach ($name in $failed) { $name }
}
