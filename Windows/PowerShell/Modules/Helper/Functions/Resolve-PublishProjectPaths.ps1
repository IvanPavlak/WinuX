function Resolve-PublishProjectPaths {
	<#
	.SYNOPSIS
		Resolves a configured project's API and UI folders for Publish-Project.

	.DESCRIPTION
		Pure helper of Publish-Project. Finds the project's node in the machine-specific paths
		(PathTemplates.Projects after expansion) and returns its Api and Ui folders:
		1. -BasePath, when given (the project's PublishProject entry may set BasePath =
		   "Projects.MyOrg.MyProject" when the node is nested or named differently),
		2. otherwise Projects.<Project>,
		3. otherwise the first node named <Project> anywhere under Projects (so a grouped layout,
		   Projects.<Group>.<Project>, needs no BasePath),
		4. otherwise the BasePath of the ProjectTerminals entry with that Name.

		The API folder is the node's Api key, else its Backend key. Returns a [PSCustomObject]
		with Found, Api, Ui and BasePath; Api / Ui are $null when the node has no such key.

	.PARAMETER Project
		The project name.

	.PARAMETER BasePath
		Optional dot path of the project's node, for example "Projects.MyOrg.MyProject".

	.PARAMETER Paths
		The machine-specific paths hashtable. Defaults to $global:MachineSpecificPaths.

	.PARAMETER Configuration
		The configuration (for the ProjectTerminals fallback). Defaults to $global:Configuration.

	.EXAMPLE
		$paths = Resolve-PublishProjectPaths -Project "MyProject"
		$paths.Api   # the folder Projects.MyProject.Api points at
	#>
	[CmdletBinding()]
	[OutputType([pscustomobject])]
	param(
		[Parameter(Mandatory = $true, Position = 0)]
		[string]$Project,

		[Parameter()]
		[AllowEmptyString()]
		[AllowNull()]
		[string]$BasePath,

		[Parameter()]
		[AllowNull()]
		[object]$Paths = $global:MachineSpecificPaths,

		[Parameter()]
		[AllowNull()]
		[object]$Configuration = $global:Configuration
	)

	$node = $null
	$resolvedBasePath = $null

	if (-not [string]::IsNullOrWhiteSpace($BasePath)) {
		$node = Get-ConfigSetting -Path $BasePath -Configuration $Paths
		$resolvedBasePath = $BasePath
	}
	else {
		$projects = Get-ConfigSetting -Path 'Projects' -Configuration $Paths
		if ($projects -is [System.Collections.IDictionary]) {
			$direct = Get-ConfigSetting -Path 'Projects', $Project -Configuration $Paths
			if ($direct -is [System.Collections.IDictionary]) {
				$node = $direct
				$resolvedBasePath = "Projects.$Project"
			}
			else {
				# Breadth-first walk for a node of that name, nested under any group.
				$queue = [System.Collections.Generic.Queue[object]]::new()
				$queue.Enqueue(@{ Node = $projects; Path = "Projects" })
				while ($queue.Count -gt 0 -and $null -eq $node) {
					$current = $queue.Dequeue()
					foreach ($key in @($current.Node.Keys)) {
						$child = $current.Node[$key]
						if ($child -isnot [System.Collections.IDictionary]) { continue }
						if ([string]$key -eq $Project) {
							$node = $child
							$resolvedBasePath = "$($current.Path).$key"
							break
						}
						$queue.Enqueue(@{ Node = $child; Path = "$($current.Path).$key" })
					}
				}
			}
		}

		if ($null -eq $node) {
			$terminal = @(Get-ConfigSetting -Path 'ProjectTerminals' -Default @() -Configuration $Configuration) |
				Where-Object { $_ -is [System.Collections.IDictionary] -and $_['Name'] -eq $Project } |
				Select-Object -First 1
			if ($terminal -and $terminal['BasePath']) {
				$node = Get-ConfigSetting -Path $terminal['BasePath'] -Configuration $Paths
				$resolvedBasePath = $terminal['BasePath']
			}
		}
	}

	$api = $null
	$ui = $null
	if ($node -is [System.Collections.IDictionary]) {
		if ($node['Api']) { $api = [string]$node['Api'] }
		elseif ($node['Backend']) { $api = [string]$node['Backend'] }
		if ($node['Ui']) { $ui = [string]$node['Ui'] }
	}

	return [pscustomobject]@{
		Found    = $node -is [System.Collections.IDictionary]
		Api      = $api
		Ui       = $ui
		BasePath = $resolvedBasePath
	}
}
