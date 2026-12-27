function Resolve-VisibleWindowExclusions {
	<#
	.SYNOPSIS
		Returns the process names of Universal.VisibleWindowExclusions that apply to this machine.

	.DESCRIPTION
		The one reader of Configuration.Universal.VisibleWindowExclusions, the process names a
		teardown leaves alone: Terminate-AllProcessesWithVisibleWindows never force-kills them,
		Report-KillAllSurvivors does not report them, and Get-WorkspaceOpenDelta never adopts them.

		An entry is either a process name, which applies on every machine, or a hashtable
		@{ Name = "<process>"; Machine = "PC/Work" } that applies only on the machine types its
		Machine scope names (Test-MachineTypeScope, so an unknown type is reported and never
		matches). A hashtable without a Machine key applies everywhere; one without a Name is
		skipped. Blank names are dropped and duplicates collapse, case-insensitively.

		With -Everything it reads KillAll.EverythingExclusions instead: the much shorter list of
		what survives Kill-All -Everything. Its entries have the same two shapes.

	.PARAMETER MachineType
		Machine type the Machine scopes are tested against. Defaults to $global:MachineType.

	.PARAMETER Everything
		Return the processes that survive Kill-All -Everything (KillAll.EverythingExclusions).

	.OUTPUTS
		[string[]] The process names, in configuration order. Empty when nothing applies.

	.EXAMPLE
		Resolve-VisibleWindowExclusions
		With VisibleWindowExclusions = @("MyWidgetApp", @{ Name = "MyAgentApp"; Machine = "PC" }),
		returns MyWidgetApp and MyAgentApp on a PC, and MyWidgetApp alone everywhere else.

	.EXAMPLE
		Resolve-VisibleWindowExclusions -Everything
		Returns what stays open even after Kill-All -Everything.
	#>
	[CmdletBinding()]
	[OutputType([string[]])]
	param(
		[Parameter()]
		[string]$MachineType = $global:MachineType,

		[Parameter()]
		[switch]$Everything
	)

	$configPath = if ($Everything) { 'KillAll.EverythingExclusions' } else { 'Universal.VisibleWindowExclusions' }

	$names = [System.Collections.Generic.List[string]]::new()
	$seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
	foreach ($entry in @(Get-ConfigSetting -Path $configPath -Default @())) {
		if ($null -eq $entry) { continue }
		$name = [string]$entry
		if ($entry -is [System.Collections.IDictionary]) {
			$name = [string]$entry.Name
			if ([string]::IsNullOrWhiteSpace($name)) { continue }
			if ($entry.Machine -and -not (Test-MachineTypeScope -Scope ([string]$entry.Machine) -MachineType $MachineType -Context "$configPath [$name]")) { continue }
		}
		$name = $name.Trim()
		if ($name -and $seen.Add($name)) { $names.Add($name) }
	}
	return [string[]]$names.ToArray()
}
