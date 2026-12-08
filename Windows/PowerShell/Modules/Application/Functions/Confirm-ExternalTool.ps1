function Confirm-ExternalTool {
	<#
	.SYNOPSIS
		Makes sure the external tools a command needs are installed, offering to install the missing ones.

	.DESCRIPTION
		A command that needs an external tool calls this on a line of its own, first thing:

			Confirm-ExternalTool -Name yt-dlp

		When the tool is there, or was installed just now, the call returns nothing and the
		command carries on. When it is not, the reason is logged and the calling command is
		stopped right here, the way Test-AdminPrivileges stops one: the function throws a
		PipelineStoppedException, which ends the running pipeline without printing an error
		of its own. The caller writes no `if` and no `return`.

		Every tool in -Name that is on PATH (Test-ExternalTool) is fine; when all are, nothing
		is printed. For the missing ones:

		- Each is looked up in the catalog (`ExternalTools.Tools`, through
		  Resolve-ExternalToolPackage).
		- When `ExternalTools.Mode` is "Never", when nobody can answer a question
		  (Test-InteractiveSession), or when one of them cannot be installed from the catalog
		  (no entry, no id for an installed package manager), nothing is installed: each
		  missing tool is reported with its install hint and the command stops.
		- Otherwise one Yes/No question names every missing tool (Enter means No). No reports
		  them the same way and stops the command.
		- Yes installs them in order (Invoke-ExternalToolInstall), brings the session PATH up
		  to date (Update-SessionPath) and checks for each tool again. A tool that is found
		  counts as installed whatever the exit code was. A tool that is still missing stops
		  the command: after exit code 0 it was installed but this session cannot see it yet
		  (open a new terminal), after any other exit code the install failed.

		Stopping the pipeline also stops whatever called the command. A function that runs as
		one step of a larger flow and must report "not available" instead of ending that flow
		passes -PassThru and gets a boolean back.

		Tools are installed at their latest version and are never pinned or added to an app
		list. Meant for a command a user runs; a step that runs unattended keeps its own
		skip or warning.

	.PARAMETER Name
		The executable names the command needs (for example "yt-dlp").

	.PARAMETER PassThru
		Return $true or $false instead of stopping the caller: $true when every tool is
		available, $false when the command must not go on.

	.OUTPUTS
		None by default. [bool] with -PassThru.

	.EXAMPLE
		Confirm-ExternalTool -Name yt-dlp
		Carries on when yt-dlp is there, or was installed just now; stops the command otherwise.

	.EXAMPLE
		Confirm-ExternalTool -Name yt-dlp, ffmpeg
		One question for both when both are missing.

	.EXAMPLE
		if (-not (Confirm-ExternalTool -Name docker -PassThru)) { return $notStarted }
		A step of a larger flow reports its own result instead of ending the flow.
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[ValidateNotNullOrEmpty()]
		[string[]]$Name,

		[Parameter()]
		[switch]$PassThru
	)

	$missing = @($Name | Select-Object -Unique | Where-Object { -not (Test-ExternalTool -Name $_) })
	$available = $missing.Count -eq 0
	$packages = @()
	$canOffer = $false

	if (-not $available) {
		try {
			$mode = (Get-ExternalToolSettings).Mode
			$packages = @($missing | ForEach-Object { Resolve-ExternalToolPackage -Name $_ })
			$canOffer = $mode -eq "Ask" -and @($packages | Where-Object { -not $_.CanInstall }).Count -eq 0 -and (Test-InteractiveSession)
		}
		catch {
			Write-LogError "$($missing -join ', ') not installed, and the ExternalTools configuration could not be read => $($_.Exception.Message)"
			$packages = @()
		}

		if ($canOffer) {
			$list = @($packages | ForEach-Object { "$($_.Name) ($($_.PackageManager))" }) -join ', '
			$answer = Resolve-Selection -MenuTitle "[Missing Tools]" -ConfirmationMessage "Install $list now?"
			$canOffer = $answer -eq "Yes"
		}

		if ($canOffer) {
			$available = $true
			foreach ($package in $packages) {
				Write-LogTitle "Installing $($package.Name) with $($package.PackageManager)" -BlankLineAfter

				$exitCode = Invoke-ExternalToolInstall -PackageManager $package.PackageManager -Id $package.Id
				Update-SessionPath | Out-Null

				if (Test-ExternalTool -Name $package.Name) { continue }

				if ($exitCode -eq 0) {
					Write-LogError "$($package.Name) was installed but this session cannot find it yet => open a new terminal and run the command again"
				}
				else {
					Write-LogError "Installing $($package.Name) failed (exit code $exitCode) => $($package.Hint)"
				}

				$available = $false
				break
			}
		}
		else {
			foreach ($package in $packages) {
				Write-LogError "$($package.Name) is not installed$(if ($package.Hint) { " => $($package.Hint)" })"
			}
		}
	}

	if ($PassThru) { return $available }

	# Ends the calling command without an error record of its own, as Test-AdminPrivileges does.
	if (-not $available) { throw [System.Management.Automation.PipelineStoppedException]::new() }
}
