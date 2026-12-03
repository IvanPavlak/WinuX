function Invoke-ShellStartupSample {
	<#
	.SYNOPSIS
		Starts one child shell to its first prompt and returns how long it took - one sample for
		Measure-ShellStartup.

	.DESCRIPTION
		Launches PowerShell in the CURRENT console (a plain call, not Start-Process) with the given
		skip list in WINUX_STARTUP_SKIP and a fresh trace file in WINUX_STARTUP_TRACE, runs its
		profile to completion and exits. The wall time from launch to exit is the sample; the
		trace file the profile's stage guards wrote is read back into per-stage milliseconds.

		Sharing the console matters: it is what makes the sample honest. The child inherits
		WT_SESSION, an interactive console and the terminal that answers the cell-size query, so the
		image logo, the sixel path and everything else the greeting does for real is what gets
		measured. The price is that the child clears the screen and draws its panel - the caller
		prints its table afterwards.

		-Bare launches with -NoProfile instead: the floor a shell costs before any profile runs,
		which is the first row of every measurement.

		-IncludeDeferred makes the sample end where typing is accepted instead of where the profile
		returns. A child started with -Command exits before PowerShell.OnIdle ever fires, so the
		work the profile queues for after the prompt would otherwise never be timed. With the
		switch the child gets WINUX_STARTUP_DRAIN=1, which makes the profile run that queue inline
		(each entry traced as Deferred-<Name>), and the child then draws its prompt twice (traced as
		FirstPrompt) before it exits: the prompt the startup-task check installs only takes over
		from the second one. Startup tasks run as a rehearsal in that mode, so a sample never
		starts a real task.

		-ProfilePath measures a profile other than the deployed one - a worktree's copy. The child
		starts with -NoProfile and dot-sources the all-hosts profile.ps1 found beside the given
		file (when there is one) and then the file itself, the order PowerShell loads its own
		profiles in.

		The environment variables are restored to what they were, whatever happens, and the trace
		file is deleted after it is read.

	.PARAMETER Skip
		The WINUX_STARTUP_SKIP value for the child: a comma-separated list of stage names, or
		empty for a full start.

	.PARAMETER Bare
		Launch with -NoProfile - no stages at all.

	.PARAMETER IncludeDeferred
		Also time the deferred startup queue and the first two prompts - the sample then ends where
		the shell accepts typing.

	.PARAMETER ProfilePath
		The host profile to measure instead of the deployed one. The all-hosts profile.ps1 beside
		it is loaded first when it exists.

	.PARAMETER Executable
		The PowerShell executable to launch. Defaults to the one running this function, so the
		child is the same build as the shell being measured.

	.OUTPUTS
		[pscustomobject] with Milliseconds (wall time, one decimal) and Stages (hashtable of stage
		name => milliseconds from the trace file; empty for -Bare).

	.EXAMPLE
		Invoke-ShellStartupSample
		One full shell start; Milliseconds is the wall time, Stages the per-stage breakdown.

	.EXAMPLE
		Invoke-ShellStartupSample -Skip "Greeting,Terminal-Icons"
		One start without those two stages.

	.EXAMPLE
		Invoke-ShellStartupSample -Bare
		One start with -NoProfile.

	.EXAMPLE
		Invoke-ShellStartupSample -IncludeDeferred -ProfilePath C:\MyRepo\Windows\PowerShell\Microsoft.PowerShell_profile.ps1
		One start of a checkout's profile, timed until the shell accepts typing.
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Position = 0)]
		[AllowNull()]
		[AllowEmptyString()]
		[string]$Skip = "",

		[Parameter()]
		[switch]$Bare,

		[Parameter()]
		[switch]$IncludeDeferred,

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string]$ProfilePath,

		[Parameter()]
		[ValidateNotNullOrEmpty()]
		[string]$Executable = (Get-Process -Id $PID).Path
	)

	$previousSkip = $env:WINUX_STARTUP_SKIP
	$previousTrace = $env:WINUX_STARTUP_TRACE
	$previousDrain = $env:WINUX_STARTUP_DRAIN
	$tracePath = Join-Path ([System.IO.Path]::GetTempPath()) ("winux-startup-{0}.trace" -f [guid]::NewGuid().ToString("N"))

	try {
		$env:WINUX_STARTUP_SKIP = $Skip
		$env:WINUX_STARTUP_TRACE = $tracePath
		$env:WINUX_STARTUP_DRAIN = if ($IncludeDeferred -and -not $Bare) { "1" } else { $null }

		# What the child runs after its profile. With -IncludeDeferred the prompt is drawn twice
		# inside a FirstPrompt stage; the stage guards exist only once a WinuX profile has loaded.
		$command = "exit"
		if ($IncludeDeferred -and -not $Bare) {
			$command = 'if (${function:Test-StartupStage}) { $null = Test-StartupStage -Name FirstPrompt -Required }; $null = prompt; $null = prompt; if (${function:Complete-StartupStage}) { Complete-StartupStage }; exit'
		}

		$arguments = if ($Bare) {
			@("-NoLogo", "-NoProfile", "-Command", "exit")
		}
		elseif ($ProfilePath) {
			# PowerShell's own order: the all-hosts profile first, then the host profile.
			$profiles = @(
				Join-Path (Split-Path -Path $ProfilePath -Parent) "profile.ps1"
				$ProfilePath
			) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -Unique
			$load = ($profiles | ForEach-Object { ". '{0}'" -f $_.Replace("'", "''") }) -join "; "
			@("-NoLogo", "-NoProfile", "-Command", "$load; $command")
		}
		else {
			@("-NoLogo", "-NoProfileLoadTime", "-Command", $command)
		}

		$clock = [System.Diagnostics.Stopwatch]::StartNew()
		& $Executable @arguments
		$clock.Stop()

		$stages = if ($Bare) { @{} } else { Read-ShellStartupTrace -Path $tracePath }

		return [pscustomobject]@{
			Milliseconds = [math]::Round($clock.Elapsed.TotalMilliseconds, 1)
			Stages       = $stages
		}
	}
	finally {
		$env:WINUX_STARTUP_SKIP = $previousSkip
		$env:WINUX_STARTUP_TRACE = $previousTrace
		$env:WINUX_STARTUP_DRAIN = $previousDrain
		Remove-Item -LiteralPath $tracePath -Force -ErrorAction SilentlyContinue
	}
}
