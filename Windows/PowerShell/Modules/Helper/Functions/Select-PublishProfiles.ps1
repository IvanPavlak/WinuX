function Select-PublishProfiles {
	<#
	.SYNOPSIS
		Picks the profiles one Publish-Project run builds.

	.DESCRIPTION
		-Requested (Publish-Project -Profile a,b) is checked against -Available through
		Resolve-Selection, which reports and drops unknown names. Without -Requested, a single
		available profile is taken as-is and several give a multi-select menu ("1,3" or names).
		When nothing is available (a UI with neither env files nor build:* scripts) the requested
		names are used as given. Returns the selected profile names; nothing when none.

	.PARAMETER Available
		The profiles discovered for this run (.pubxml names, UI env profiles or build:* suffixes).

	.PARAMETER Requested
		The profiles passed with -Profile.

	.PARAMETER MenuTitle
		The menu title.

	.EXAMPLE
		Select-PublishProfiles -Available "my-client-prod", "my-client-test" -Requested "my-client-test"
		Returns "my-client-test" without a menu.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Available = @(),

		[Parameter()]
		[AllowEmptyCollection()]
		[string[]]$Requested = @(),

		[Parameter()]
		[string]$MenuTitle = "[Available Publish Profiles]"
	)

	$Available = @($Available | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
	$Requested = @($Requested | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

	if ($Available.Count -eq 0) {
		return @($Requested)
	}

	if ($Requested.Count -eq 0 -and $Available.Count -eq 1) {
		Write-LogSuccess "Using profile: $($Available[0])"
		return @($Available[0])
	}

	$resolveParams = @{
		OptionList              = $Available
		MenuTitle               = $MenuTitle
		PromptMessage           = "Enter the number(s) of the profile(s) to publish (comma-separated)"
		AllowMultipleSelections = $true
	}
	if ($Requested.Count -gt 0) {
		$resolveParams.InputObject = $Requested
	}

	return @(Resolve-Selection @resolveParams | Where-Object { $_ } | Select-Object -Unique)
}
