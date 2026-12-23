@{
	ModuleVersion     = "1.0"
	Author            = "Ivan Pavlak"
	Description       = ""
	RootModule        = "Bootstrap.psm1"
	FunctionsToExport = @(
		'Bootstrap',
		'DetermineMachineType',
		'Expand-ConfigPaths',
		'Expand-Hashtable',
		'Import-AppCsv',
		'Initialize-Configuration',
		'Install-WinGetPackageManager',
		'Invoke-PersonalStepCommand',
		'Invoke-PersonalSteps',
		'Load-PathConfiguration',
		'Merge-Hashtable',
		'Request-BootstrapAnswers',
		'Resolve-BootstrapSteps',
		'Resolve-PackageManagers',
		'Resolve-RepositoryUpdateScope',
		'Set-LoginItems',
		'Set-StartupTasks',
		'Test-MachineTypeScope'
	)
}
