function Restart-Machine {
	<#
    .SYNOPSIS
        Prompts for confirmation and restarts the machine.

    .DESCRIPTION
        Shows a Yes/No confirmation prompt via Resolve-Selection.
        If confirmed, displays a 5-second countdown then calls `Restart-Computer`.

    .PARAMETER Selection
        Pre-selected answer ("Yes" or "No") to skip the interactive prompt.

    .PARAMETER AskOnly
        Asks whether to restart once the work is done and returns the answer as a hashtable of
        parameters for the real call. Restarts nothing. Used by Request-BootstrapAnswers.

    .EXAMPLE
        Restart-Machine
        Shows the confirmation prompt.

    .EXAMPLE
        Restart-Machine -Selection "Yes"
        Restarts without prompting, after the 5-second countdown.
    #>
	[CmdletBinding()]
	param(
		[Parameter()]
		[string[]]$Selection,

		[Parameter()]
		[switch]$AskOnly
	)

	try {
		$resolveParams = @{
			InputObject              = $Selection
			MenuTitle                = "[Restart Machine]"
			PromptMessage            = "Do you want to restart the machine? (Press Enter for default => No)"
			AllowEmptyPromptResponse = $true
		}

		if ($AskOnly) {
			$resolveParams.HideMenuTitle = $true
			$resolveParams.PromptMessage = "Restart the machine by itself when everything is done? (Press Enter for default => No)"
		}

		$resolvedSelection = Resolve-Selection @resolveParams

		if ($AskOnly) { return @{ Selection = $resolvedSelection ?? "No" } }

		if ($resolvedSelection -eq "Yes") {
			Write-LogStep "Machine will restart in:"
			Countdown -Seconds 5
			Restart-Computer
		}
		elseif ($resolvedSelection -eq "No" -or $null -eq $resolvedSelection) {
			Write-LogError "Restart cancelled"
		}
	}
	catch {
		Write-LogError "Error: $($_.Exception.Message)" -BlankLineAfter
	}
}
