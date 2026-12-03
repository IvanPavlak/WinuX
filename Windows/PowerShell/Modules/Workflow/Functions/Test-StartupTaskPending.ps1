function Test-StartupTaskPending {
	<#
	.SYNOPSIS
		Tells whether Invoke-StartupTasks has anything to do for a trigger, without loading the
		Workflow module.

	.DESCRIPTION
		The cheap question a new terminal asks before it pays for the Workflow module: would
		Invoke-StartupTasks -Trigger <Trigger> start a task or print anything? It returns $true when
		any Startup.Tasks entry is not valid (Invoke-StartupTasks reports those every time it runs),
		or when a valid entry with that trigger is enabled, covers this machine and is due by its
		own Frequency. Everything else Invoke-StartupTasks would only gate silently, so a $false
		means calling it would print nothing and start nothing.

		It decides with the same functions Invoke-StartupTasks uses - Get-StartupTaskDefinitions for
		validity and scope, Test-StartupTaskDue on each task's stamp file for the frequency - so the
		two can never disagree. Its own dependencies are Get-ConfigSetting, Test-MachineTypeScope
		(Bootstrap) and Get-LogPath (Logging), all loaded before the first prompt, which is why the
		profile can dot-source it with those two Workflow files and leave the module unloaded on
		the days nothing is due.

		A shell started to run a startup task ($global:WinuXStartupTaskShell) never has anything
		pending: Invoke-StartupTasks returns at once there for an inline trigger.

	.PARAMETER Trigger
		The trigger to ask for: SignIn, Unlock, Wake or TerminalOpen.

	.PARAMETER Configuration
		The configuration to read Startup.Tasks from. Defaults to $global:Configuration; a
		parameter so tests need not touch the global one.

	.PARAMETER Now
		The moment to decide for. Defaults to the current time; a parameter so tests need no clock.

	.OUTPUTS
		[bool] - $true when Invoke-StartupTasks would start a task or report a problem.

	.EXAMPLE
		if (Test-StartupTaskPending -Trigger TerminalOpen) { Invoke-StartupTasks -Trigger TerminalOpen }
		Loads the Workflow module only on the terminal that has a task to run.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateSet('SignIn', 'Unlock', 'Wake', 'TerminalOpen')]
		[string]$Trigger,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration,

		[Parameter()]
		[datetime]$Now = (Get-Date)
	)

	if ($Trigger -eq 'TerminalOpen' -and $global:WinuXStartupTaskShell) { return $false }

	$definitions = @(Get-StartupTaskDefinitions -Configuration $Configuration)
	if ($definitions.Count -eq 0) { return $false }

	$logsDirectory = $null
	foreach ($definition in $definitions) {
		if (-not $definition.Valid) { return $true }
		if ($definition.Trigger -notcontains $Trigger) { continue }
		if (-not $definition.InScope -or -not $definition.Parameters.Enabled) { continue }

		if (-not $logsDirectory) { $logsDirectory = Get-LogPath -Directory }
		$dueArguments = @{
			StampFile     = Join-Path $logsDirectory ".startup-task-$($definition.Name).stamp"
			Frequency     = $definition.Parameters.Frequency
			DayStartHour  = $definition.Parameters.DayStartHour
			IntervalHours = $definition.Parameters.IntervalHours
			Now           = $Now
		}
		if (Test-StartupTaskDue @dueArguments) { return $true }
	}

	return $false
}
