#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	$FunctionsPath = Join-Path $ModuleRoot "Helper\Functions"

	. "$FunctionsPath\Get-ConfigSetting.ps1"
	. "$FunctionsPath\Resolve-PublishProjectPaths.ps1"
}

Describe "Resolve-PublishProjectPaths" {
	It "Should read Api and Ui from Projects.<Project>" {
		$paths = @{ Projects = @{ MyProject = @{ Api = "C:\Dev\MyProject\Api"; Ui = "C:\Dev\MyProject\Ui" } } }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}

		$result.Found | Should -BeTrue
		$result.Api | Should -Be "C:\Dev\MyProject\Api"
		$result.Ui | Should -Be "C:\Dev\MyProject\Ui"
		$result.BasePath | Should -Be "Projects.MyProject"
	}

	It "Should fall back to Backend when the node has no Api key" {
		$paths = @{ Projects = @{ MyProject = @{ Backend = "C:\Dev\MyProject\Backend" } } }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}

		$result.Api | Should -Be "C:\Dev\MyProject\Backend"
		$result.Ui | Should -BeNullOrEmpty
	}

	It "Should prefer Api over Backend" {
		$paths = @{ Projects = @{ MyProject = @{ Api = "C:\Api"; Backend = "C:\Backend" } } }

		(Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}).Api | Should -Be "C:\Api"
	}

	It "Should find a project nested under a group" {
		$paths = @{ Projects = @{ MyOrg = @{ Root = "C:\Dev\MyOrg"; MyProject = @{ Ui = "C:\Dev\MyOrg\MyProject\Ui" } } } }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}

		$result.Found | Should -BeTrue
		$result.Ui | Should -Be "C:\Dev\MyOrg\MyProject\Ui"
		$result.BasePath | Should -Be "Projects.MyOrg.MyProject"
	}

	It "Should use an explicit BasePath" {
		$paths = @{ Projects = @{ MyOrg = @{ Client = @{ Api = "C:\Dev\Client\Api" } } } }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -BasePath "Projects.MyOrg.Client" -Paths $paths -Configuration @{}

		$result.Found | Should -BeTrue
		$result.Api | Should -Be "C:\Dev\Client\Api"
		$result.BasePath | Should -Be "Projects.MyOrg.Client"
	}

	It "Should fall back to the BasePath of the ProjectTerminals entry" {
		$paths = @{ Projects = @{ Client = @{ Api = "C:\Dev\Client\Api" } } }
		$configuration = @{ ProjectTerminals = @(@{ Name = "MyProject"; BasePath = "Projects.Client" }) }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration $configuration

		$result.Found | Should -BeTrue
		$result.Api | Should -Be "C:\Dev\Client\Api"
	}

	It "Should report Found = `$false when no node exists" {
		$paths = @{ Projects = @{ MyOtherApp = @{ Api = "C:\Api" } } }

		$result = Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}

		$result.Found | Should -BeFalse
		$result.Api | Should -BeNullOrEmpty
		$result.Ui | Should -BeNullOrEmpty
	}

	It "Should report Found = `$false when the paths are null" {
		(Resolve-PublishProjectPaths -Project "MyProject" -Paths $null -Configuration @{}).Found | Should -BeFalse
	}

	It "Should not treat a string leaf named like the project as its node" {
		$paths = @{ Projects = @{ MyOrg = @{ MyProject = "C:\Dev\MyProject" } } }

		(Resolve-PublishProjectPaths -Project "MyProject" -Paths $paths -Configuration @{}).Found | Should -BeFalse
	}
}
