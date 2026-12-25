function Split-MenuSection {
	<#
	.SYNOPSIS
		Takes the groups out of an ordered configuration section.

	.DESCRIPTION
		An ordered section is an array of single-key hashtables, and any of its entries may sit
		inside named groups, to any depth:

			WorkspaceActions = @(
				@{ Samples = @(
						@{ Example = @( <actions> ) }
						@{ Empty   = @( <actions> ) }
					)
				}
				@{ MyProject = @{ Template = "Project" } }
			)

		Nothing marks a group, its shape does: the value is a list with at least one item, and
		every item is itself an entry - a single-key hashtable whose value is a list or a
		hashtable. A single-key hashtable with the key Action is an action row, never an entry, so
		an action list is not taken for a group.

		A section can also be a list of records, each with its own Name. With -Record an entry is a
		record, and a group is a single-key hashtable whose list holds only records and groups:

			VSCodeProjects = @(
				@{ Work = @(
						@{ Name = "MyProject"; Path = "Projects.MyProject.Root" }
						@{ Name = "MyRepo"; Path = "Projects.MyRepo.Root" }
					)
				}
				@{ Name = "MyOrg"; Path = "Projects.MyOrg.Root" }
			)

		A list that is written like a group but holds something else as well is not one, and stays
		the entry it is written as. Its name is returned under Mixed, because it is nearly always a
		group with a mistake in it.

		Reads no configuration and changes nothing: the entries returned are the same objects.
		Expand-MenuGroups runs it over the configuration at load.

	.PARAMETER Section
		The section to split. Accepts $null. A plain hashtable has no order and no groups, and
		comes back as its own only entry.

	.PARAMETER Record
		The section is a list of records with a Name.

	.OUTPUTS
		[PSCustomObject]
			Entries - the entries without their groups, in the order they are written
			Tree    - the names alone, still grouped: single-key hashtables whose value is the
			          entry's own name, or the list of what a group holds. This is what
			          Resolve-Selection takes as -OptionGroups
			Groups  - the names of the groups, each before the groups inside it
			Mixed   - the names of the entries that look like a group with a mistake in them

	.EXAMPLE
		(Split-MenuSection $Configuration.WorkspaceActions).Entries
		The workspaces as one flat ordered section.
	#>
	[CmdletBinding()]
	[OutputType([PSCustomObject])]
	param(
		[Parameter(Position = 0)]
		[AllowNull()]
		$Section,

		[Parameter()]
		[switch]$Record
	)

	$entries = [System.Collections.Generic.List[object]]::new()
	$tree = [System.Collections.Generic.List[object]]::new()
	$groups = [System.Collections.Generic.List[string]]::new()
	$mixed = [System.Collections.Generic.List[string]]::new()

	foreach ($item in @($Section)) {
		if ($null -eq $item) { continue }

		$isRecord = $Record -and $item -is [System.Collections.IDictionary] -and $item.Contains('Name')
		$name = $null
		# A plain assignment: the output of an if would unroll a list of one, and a group may hold one entry
		$value = $null
		if ($Section -isnot [System.Collections.IDictionary] -and $item -is [System.Collections.IDictionary] -and $item.Count -eq 1 -and -not $isRecord) {
			$name = [string]@($item.Keys)[0]
			$value = @($item.Values)[0]
		}

		# Inside counts what can stand in a group, and keyed what is written as if it could
		$inside = 0
		$keyed = 0
		if ($value -is [array]) {
			foreach ($child in $value) {
				if ($child -isnot [System.Collections.IDictionary]) { continue }
				if ($Record -and $child.Contains('Name')) {
					$inside++
					continue
				}
				if ($child.Count -ne 1 -or $child.Contains('Action')) { continue }
				$keyed++
				$childValue = @($child.Values)[0]
				if ($childValue -is [array] -or (-not $Record -and $childValue -is [System.Collections.IDictionary])) { $inside++ }
			}
		}

		if ($inside -gt 0 -and $inside -eq $value.Count) {
			$nested = Split-MenuSection -Section $value -Record:$Record
			$entries.AddRange([object[]]$nested.Entries)
			$tree.Add(@{ $name = $nested.Tree })
			$groups.Add($name)
			$groups.AddRange([string[]]$nested.Groups)
			$mixed.AddRange([string[]]$nested.Mixed)
			continue
		}

		# In a list of records only a group is written without a Name
		if ($inside + $keyed -gt 0 -or ($Record -and $null -ne $name)) { $mixed.Add($name) }
		$entries.Add($item)
		# Sorted for a plain hashtable, whose keys come in another order in every shell; any other entry has one name
		foreach ($entryName in @(if ($isRecord) { [string]$item.Name } elseif (-not $Record) { Get-OrderedNames @(, $item) | Sort-Object })) {
			$tree.Add(@{ $entryName = $entryName })
		}
	}

	return [PSCustomObject]@{
		Entries = $entries.ToArray()
		Tree    = $tree.ToArray()
		Groups  = $groups.ToArray()
		Mixed   = $mixed.ToArray()
	}
}
