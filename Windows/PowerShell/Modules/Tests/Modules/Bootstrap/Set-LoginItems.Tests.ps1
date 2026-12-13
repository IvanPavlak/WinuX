#Requires -Modules Pester

BeforeAll {
	$script:SavedConfiguration = $global:Configuration
	$script:SavedMachineType = $global:MachineType

	$ModuleRoot = (Get-RepositoryPath).Modules

	. "$ModuleRoot\Bootstrap\Functions\Set-LoginItems.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Test-MachineTypeScope.ps1"
	. "$ModuleRoot\Bootstrap\Functions\Expand-Hashtable.ps1"

	$script:UserRunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
	$script:MachineRunKey = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'
}

AfterAll {
	$global:Configuration = $script:SavedConfiguration
	$global:MachineType = $script:SavedMachineType
}

Describe "Set-LoginItems" {
	BeforeEach {
		$global:MachineType = 'PC'
		$global:Configuration = @{
			BasePaths  = @{ PC = @{ Dev = 'C:\dev'; User = 'C:\Users\TestUser' } }
			LoginItems = @()
		}

		# Run key values per key path, Startup folder files, and the executables that exist.
		$script:RunValues = @{}
		$script:StartupFiles = @()
		$script:Installed = @()
		$script:Written = [System.Collections.Generic.List[object]]::new()
		$script:WriteFails = $false

		# Nothing here reaches the real registry, Startup folders or file system.
		Mock Get-ItemProperty {
			$values = $script:RunValues[$Path]
			if (-not $values) { return $null }
			$object = [pscustomobject]@{ PSPath = "Microsoft.PowerShell.Core\Registry::$Path"; PSProvider = 'Registry' }
			foreach ($name in $values.Keys) { $object | Add-Member -NotePropertyName $name -NotePropertyValue $values[$name] }
			$object
		}
		Mock Get-ChildItem {
			if ($LiteralPath -eq [Environment]::GetFolderPath('Startup')) { $script:StartupFiles }
		}
		Mock Test-Path { $script:Installed -contains $LiteralPath }
		Mock New-ItemProperty {
			if ($script:WriteFails) { throw "Access is denied" }
			$script:Written.Add(@{ Path = $Path; Name = $Name; Value = $Value; PropertyType = "$PropertyType" })
		}
		Mock Write-LogTitle { }
		Mock Write-LogStep { }
		Mock Write-LogSuccess { }
		Mock Write-LogWarning { }
		Mock Write-LogError { }
	}

	It "adds a missing installed app to the user's Run key, quoted, with its arguments" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Program Files\MyApp\MyApp.exe'; Arguments = '--tray' })
		$script:Installed = @('C:\Program Files\MyApp\MyApp.exe')

		Set-LoginItems

		$script:Written.Count | Should -Be 1
		$script:Written[0].Path | Should -Be $script:UserRunKey
		$script:Written[0].Name | Should -Be 'MyApp'
		$script:Written[0].Value | Should -Be '"C:\Program Files\MyApp\MyApp.exe" --tray'
		$script:Written[0].PropertyType | Should -Be 'String'
	}

	It "uses the configured Name for the Run value" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Tools\tool.exe'; Name = 'My Tool' })
		$script:Installed = @('C:\Tools\tool.exe')

		Set-LoginItems

		$script:Written[0].Name | Should -Be 'My Tool'
		$script:Written[0].Value | Should -Be '"C:\Tools\tool.exe"'
	}

	It "leaves an app alone that already starts from a machine Run key, whatever the case of its name" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Program Files\MyApp\MyApp.exe' })
		$script:Installed = @('C:\Program Files\MyApp\MyApp.exe')
		$script:RunValues[$script:MachineRunKey] = @{ myapp = 'C:\Other\MyApp.exe -silent' }

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
	}

	It "leaves an app alone that already starts from the Startup folder" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Program Files\MyApp\MyApp.exe' })
		$script:Installed = @('C:\Program Files\MyApp\MyApp.exe')
		$script:StartupFiles = @([pscustomobject]@{ Name = 'MyApp.lnk'; BaseName = 'MyApp'; FullName = 'C:\Startup\MyApp.lnk' })

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
	}

	It "skips an app that is not installed, with a warning" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Missing\Gone.exe' })

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*Not installed*C:\Missing\Gone.exe*' }
	}

	It "skips an entry scoped to another machine type" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Tools\tool.exe'; Machine = 'Laptop' })
		$script:Installed = @('C:\Tools\tool.exe')

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
	}

	It "adds an entry whose scope names this machine type" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Tools\tool.exe'; Machine = 'PC/Laptop' })
		$script:Installed = @('C:\Tools\tool.exe')

		Set-LoginItems

		$script:Written.Count | Should -Be 1
	}

	It "reports an unknown key and a missing Path, and adds neither entry" {
		$global:Configuration.LoginItems = @(
			@{ Path = 'C:\Tools\tool.exe'; Hidden = $true }
			@{ Name = 'NoPath' }
		)
		$script:Installed = @('C:\Tools\tool.exe')

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*unknown key `[Hidden`]*' }
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*NoPath*Path is required*' }
	}

	It "expands configuration tokens and environment variables in Path" {
		$env:LOGIN_ITEMS_TEST_DIR = 'C:\EnvDir'
		try {
			$global:Configuration.LoginItems = @(
				@{ Path = '{User}\AppData\Local\MyTool\MyTool.exe' }
				@{ Path = '%LOGIN_ITEMS_TEST_DIR%\Other.exe' }
			)
			$script:Installed = @('C:\Users\TestUser\AppData\Local\MyTool\MyTool.exe', 'C:\EnvDir\Other.exe')

			Set-LoginItems

			@($script:Written | ForEach-Object { $_.Value }) | Should -Be @('"C:\Users\TestUser\AppData\Local\MyTool\MyTool.exe"', '"C:\EnvDir\Other.exe"')
		}
		finally {
			Remove-Item Env:\LOGIN_ITEMS_TEST_DIR -ErrorAction SilentlyContinue
		}
	}

	It "changes nothing with -DryRun and says what it would add" {
		$global:Configuration.LoginItems = @(@{ Path = 'C:\Tools\tool.exe' })
		$script:Installed = @('C:\Tools\tool.exe')

		Set-LoginItems -DryRun

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -like 'Would add `[tool`]*' }
	}

	It "lists every entry's state and the unlisted apps with -List, and changes nothing" {
		$global:Configuration.LoginItems = @(
			@{ Path = 'C:\Tools\present.exe' }
			@{ Path = 'C:\Tools\missing.exe' }
			@{ Path = 'C:\Tools\gone.exe' }
			@{ Path = 'C:\Tools\other.exe'; Machine = 'Laptop' }
		)
		$script:Installed = @('C:\Tools\present.exe', 'C:\Tools\missing.exe', 'C:\Tools\other.exe')
		$script:RunValues[$script:UserRunKey] = @{ present = '"C:\Tools\present.exe"'; Unrelated = 'C:\Unrelated.exe' }

		$result = @(Set-LoginItems -List)

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		($result | Where-Object Name -eq 'present').State | Should -Be 'Present'
		($result | Where-Object Name -eq 'present').Source | Should -Be 'HKCU Run'
		($result | Where-Object Name -eq 'missing').State | Should -Be 'Missing'
		($result | Where-Object Name -eq 'gone').State | Should -Be 'NotInstalled'
		($result | Where-Object Name -eq 'other').State | Should -Be 'OtherMachine'
		($result | Where-Object Name -eq 'Unrelated').State | Should -Be 'Unlisted'
		$result.Count | Should -Be 5
	}

	It "adds nothing and says so when LoginItems is empty" {
		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		Should -Invoke Write-LogStep -Times 1 -Exactly -ParameterFilter { $Message -like 'No login items to add*' }
	}

	It "reports two entries with one Name and adds neither" {
		$global:Configuration.LoginItems = @(
			@{ Path = 'C:\One\tool.exe' }
			@{ Path = 'C:\Two\tool.exe' }
		)
		$script:Installed = @('C:\One\tool.exe', 'C:\Two\tool.exe')

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 0 -Exactly
		Should -Invoke Write-LogError -Times 2 -Exactly -ParameterFilter { $Message -like '*more than one entry has the Name `[tool`]*' }
	}

	It "lists an entry that is not a hashtable as Invalid" {
		$global:Configuration.LoginItems = @('C:\Tools\tool.exe')

		$result = @(Set-LoginItems -List)

		$result.Count | Should -Be 1
		$result[0].State | Should -Be 'Invalid'
		Should -Invoke Write-LogError -Times 1 -Exactly -ParameterFilter { $Message -like '*not a hashtable*' }
	}

	It "reports an item it could not add and goes on with the next" {
		$global:Configuration.LoginItems = @(
			@{ Path = 'C:\Tools\one.exe' }
			@{ Path = 'C:\Tools\two.exe' }
		)
		$script:Installed = @('C:\Tools\one.exe', 'C:\Tools\two.exe')
		$script:WriteFails = $true

		Set-LoginItems

		Should -Invoke New-ItemProperty -Times 2 -Exactly
		Should -Invoke Write-LogError -Times 2 -Exactly -ParameterFilter { $Message -like 'Could not add*' }
		Should -Invoke Write-LogWarning -Times 1 -Exactly -ParameterFilter { $Message -like '*2 item(s) could not be added*' }
	}
}
