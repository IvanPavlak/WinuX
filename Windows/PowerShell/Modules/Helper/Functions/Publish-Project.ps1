function Publish-Project {
	<#
	.SYNOPSIS
		Builds deployment packages of a .NET API and its npm UI, one package folder per profile.

	.DESCRIPTION
		One engine for DotnetPublish (-Part Api) and NpmRunBuild (-Part Ui). For every selected
		profile it writes a package folder (default {Desktop}\{Profile}-package) holding
		{Profile}-api.zip and {Profile}-ui.zip, the shape a server-side deploy script expects.

		Discovery: with -Project the API and UI folders come from Projects.<Project>.Api / .Ui of
		the machine-specific paths (Resolve-PublishProjectPaths) and the project's
		PublishProject.Projects entry overrides PublishProject.Defaults. Without -Project the
		API is the project with publish profiles in the solution around the current folder, and
		the UI is the npm project under the current git root whose package.json holds the build
		script (Find-NpmBuildCandidates; several give a menu).

		Profiles: -Part All and Api use the .pubxml names; -Part Ui uses the UI env files
		(UiProfiles, minus .env, .env.development and .env.local), or the build:* script
		suffixes of a script-per-environment UI. -Profile a,b selects without a menu; several
		profiles may be picked from the menu. In an All run each profile's UI builds under the
		same name; a profile without a UI env warns and packages the API only.

		Before anything builds, every selected profile is checked against UiRequire (files the
		UI build needs, for example "env\.env.{Profile}.local"): the UI of a profile with a
		missing file is never built. A Ui run fails that profile with the names; an All run
		warns, packages the API only and reports the profile as Partial.

		Mechanics per profile: dotnet publish into a staging folder under %TEMP%, prune the
		appsettings files, verify web.config; build the UI, verify index.html; only then write
		the outputs (a zip written under a temporary name and moved into place). An All run empties the package folder and rebuilds both parts; an Api or Ui
		run replaces only its own output and prints the build time of the one it kept. A failed
		check writes nothing for that profile. The staging folder is always removed.

		Several profiles: a failure does not stop the others; a per-profile summary table is
		printed and $LASTEXITCODE is set to 1 when any profile failed (0 otherwise). The npm
		dependency install runs once per run, is skipped when node_modules was installed after the
		last change to package.json and the lockfile, and an npm ci that fails with a system error
		while node_modules exists is retried once as npm install --no-save
		(Install-PublishUiDependencies).

		Steps (PublishProject.Steps, overridden by -Skip / -Include): InstallDependencies,
		PruneAppSettings, UiRequire, VerifyMarkers, OpenFolder ("Ask" prompts, $true opens,
		$false never).

		Tokens: {Profile}, {Project}, {Part}, {Date}, {Version} (names only: the <Version> of
		the API project for the API part, the package.json version for the UI part),
		{Environment} (ApiKeep, ApiMarker, UiBuild and UiRequire: the EnvironmentName of the
		profile's .pubxml when the run has an API project, else the profile name) and the path
		tokens. A token without a value is an error.

	.PARAMETER Project
		The configured project name. Omit for the filesystem fallback.

	.PARAMETER Profile
		The profile name(s) to build. Omit for a menu (or the only profile).

	.PARAMETER Part
		All (default), Api or Ui.

	.PARAMETER Skip
		Steps to skip for this run: InstallDependencies, PruneAppSettings, UiRequire,
		VerifyMarkers, OpenFolder.

	.PARAMETER Include
		Steps to run for this run even if config disables them. Same names as -Skip.

	.PARAMETER PassThru
		Return the per-profile result records (Profile, Api, Ui, Status, Package, Message).

	.EXAMPLE
		Publish-Project MyProject
		Picks the profile(s) from a menu and writes {Desktop}\<Profile>-package with both zips.

	.EXAMPLE
		Publish-Project MyProject -Profile my-client-test, my-client-prod -Skip OpenFolder
		Builds two package folders without menus and without the open-folder prompt.

	.EXAMPLE
		pp -Part Ui
		Builds only the UI zip of the project around the current folder, keeping the API zip.
	#>
	[CmdletBinding()]
	param(
		[Parameter(Position = 0)]
		[string]$Project,

		[Parameter()]
		[string[]]$Profile,

		[Parameter()]
		[ValidateSet("All", "Api", "Ui")]
		[string]$Part = "All",

		[Parameter()]
		[ValidateSet("InstallDependencies", "PruneAppSettings", "UiRequire", "VerifyMarkers", "OpenFolder")]
		[string[]]$Skip,

		[Parameter()]
		[ValidateSet("InstallDependencies", "PruneAppSettings", "UiRequire", "VerifyMarkers", "OpenFolder")]
		[string[]]$Include,

		[Parameter()]
		[switch]$PassThru
	)

	$global:LASTEXITCODE = 1

	try {
		$steps = Resolve-PublishProjectSteps -Skip $Skip -Include $Include
		$settings = Get-PublishProjectSettings -Project $Project
	}
	catch {
		Write-LogError "Publish-Project configuration error: $($_.Exception.Message)" -Exception $_
		return
	}

	$wantsApi = $Part -in @("All", "Api")
	$wantsUi = $Part -in @("All", "Ui")

	# The UI build command is configurable (npm by default), so only the API part's tool is
	# known here.
	if ($wantsApi) { Confirm-ExternalTool -Name dotnet }

	# ---- Sources ----
	$apiSearchPath = $null
	$uiSearchRoot = $null
	$configuredUi = $null
	if (-not [string]::IsNullOrWhiteSpace($Project)) {
		$projectPaths = Resolve-PublishProjectPaths -Project $Project -BasePath $settings.BasePath
		if (-not $projectPaths.Found) {
			Write-LogError "Project [$Project] has no folders in the Projects paths of the configuration!"
			return
		}
		if ($wantsApi -and -not $projectPaths.Api) {
			Write-LogError "Project [$Project] has no Api folder configured! Use -Part Ui to build the UI only."
			return
		}
		if ($Part -eq "Ui" -and -not $projectPaths.Ui) {
			Write-LogError "Project [$Project] has no Ui folder configured!"
			return
		}
		$apiSearchPath = $projectPaths.Api
		$uiSearchRoot = $projectPaths.Ui
		$configuredUi = $projectPaths.Ui
	}
	else {
		$uiSearchRoot = Find-GitRoot
		if (-not $uiSearchRoot) { $uiSearchRoot = (Get-Location).Path }
	}

	$apiProject = $null
	if ($wantsApi) {
		$apiProject = Select-PublishApiProject -SearchPath $apiSearchPath
		if (-not $apiProject) { return }

		# The solution search also looks above and below the current folder (a run from the
		# Desktop finds a repository elsewhere), so the UI is searched for in the repository of
		# the API project that was picked, not in the current folder's.
		if ([string]::IsNullOrWhiteSpace($Project)) {
			$apiRepository = Find-GitRoot -Path $apiProject.Path
			if ($apiRepository) { $uiSearchRoot = $apiRepository }
		}
	}

	$uiFolder = $null
	if ($wantsUi -and $uiSearchRoot) {
		$uiFolder = Select-PublishUiFolder -Root $uiSearchRoot -Settings $settings
	}
	if ($Part -eq "Ui" -and -not $uiFolder) {
		Write-LogError "No UI project with a build script found under [$uiSearchRoot]!"
		return
	}
	if ($Part -eq "All" -and -not $uiFolder) {
		Write-LogWarning "No UI project found - packaging the API only!"
	}

	$projectName = if (-not [string]::IsNullOrWhiteSpace($Project)) { $Project }
	elseif ($apiProject) { $apiProject.Name }
	else { Split-Path -Path $uiFolder -Leaf }

	# ---- Profiles ----
	$envProfiles = @()
	if ($uiFolder) {
		$envProfiles = @(Get-PublishUiProfiles -UiPath $uiFolder -Patterns $settings.UiProfiles)
	}

	if ($wantsApi) {
		$available = @($apiProject.Profiles)
	}
	elseif ($envProfiles.Count -gt 0) {
		$available = $envProfiles
	}
	else {
		$available = @(Get-NpmBuildScripts -Path $uiFolder -Pattern "build:*" | ForEach-Object { $_.Substring(6) })
	}

	if ($available.Count -eq 0 -and @($Profile).Count -eq 0) {
		Write-LogError "No profiles found for [$projectName] - pass one with -Profile!"
		return
	}

	$profiles = @(Select-PublishProfiles -Available $available -Requested $Profile -MenuTitle "[Available Publish Profiles for $projectName]")
	if ($profiles.Count -eq 0) {
		Write-LogError "No profile selected. Exiting..."
		return
	}

	try {
		$pathTokens = Get-PublishPathTokens
		$date = Get-Date -Format ([string]$settings.DateFormat)
	}
	catch {
		Write-LogError "Publish-Project configuration error: $($_.Exception.Message)" -Exception $_
		return
	}

	# ---- Versions, for {Version} ----
	# Each part names itself with its own version. A part-only run of a configured project
	# still reads the other part's version, so the name of the part it keeps stays right: the
	# API's from the one project with publish profiles under the configured Api folder.
	$apiVersionFile = $null
	if ($apiProject) {
		$apiVersionFile = $apiProject.ProjectFile
	}
	elseif ($apiSearchPath) {
		$versionProjects = @(Find-PublishApiProjects -Path $apiSearchPath)
		if ($versionProjects.Count -eq 1) { $apiVersionFile = $versionProjects[0].ProjectFile }
	}

	$uiVersionFolder = if ($uiFolder) { $uiFolder } else { $configuredUi }
	$uiVersionFile = if ($uiVersionFolder) { Join-Path -Path $uiVersionFolder -ChildPath "package.json" } else { $null }

	$apiVersion = Get-PublishPartVersion -Path $apiVersionFile
	$uiVersion = Get-PublishPartVersion -Path $uiVersionFile

	# ---- Environments and the UiRequire check, before anything builds ----
	$environments = @{}
	$requireFailures = @{}
	foreach ($profileName in $profiles) {
		$environment = $null
		if ($apiProject) {
			$environment = Get-PubxmlEnvironmentName -ProjectFile $apiProject.ProjectFile -Profile $profileName
		}
		if (-not $environment) { $environment = $profileName }
		$environments[$profileName] = $environment

		if ($uiFolder -and $steps.UiRequire -and @($settings.UiRequire).Count -gt 0) {
			# A UiRequire entry that cannot be expanded (an unknown token) is a configuration
			# error, not a missing file: the run stops before anything builds.
			try {
				$requireValues = $pathTokens.Clone()
				$requireValues.Profile = $profileName
				$requireValues.Environment = $environment
				$requireValues.Project = $projectName
				$requireValues.Date = $date
				$missing = @(Test-PublishUiRequire -UiPath $uiFolder -Patterns $settings.UiRequire -Values $requireValues)
			}
			catch {
				Write-LogError "Publish-Project configuration error: $($_.Exception.Message)" -Exception $_
				return
			}
			if ($missing.Count -gt 0) {
				$requireFailures[$profileName] = "the UI build needs missing file(s) [$($missing -join ', ')] in [$uiFolder] - the UI is not built for this profile"
			}
		}
	}

	# ---- Folders a package folder must never be or hold (a run empties the package folder) ----
	$protectedFolders = @(
		$(if ($apiProject) { $apiProject.Path; Find-GitRoot -Path $apiProject.Path })
		$(if ($uiFolder) { $uiFolder; Find-GitRoot -Path $uiFolder })
		$apiSearchPath
		$configuredUi
		$pathTokens.Desktop
		[Environment]::GetFolderPath('UserProfile')
		[Environment]::GetFolderPath('Desktop')
		[Environment]::GetFolderPath('MyDocuments')
	) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
		ForEach-Object { [System.IO.Path]::GetFullPath([string]$_).TrimEnd('\', '/') } |
		Select-Object -Unique

	# ---- Dependencies, once per run ----
	if ($uiFolder -and $requireFailures.Count -lt $profiles.Count -and $steps.InstallDependencies -and -not [string]::IsNullOrWhiteSpace([string]$settings.UiInstall)) {
		$installExit = Install-PublishUiDependencies -Command ([string]$settings.UiInstall) -UiPath $uiFolder
		if ($installExit -ne 0) {
			Write-LogError "UI dependency install exited with code $installExit - nothing was published! A file under node_modules may be held open by an editor, a dev server or antivirus: close it and run again, or pass -Skip InstallDependencies to build with the installed packages."
			return
		}
	}

	# ---- Profiles ----
	$results = [System.Collections.Generic.List[object]]::new()
	$stagingRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "WinuX-Publish\$([guid]::NewGuid().ToString('N'))"

	try {
		$index = 0
		foreach ($profileName in $profiles) {
			$index++
			Write-LogTitle "$projectName - $profileName"

			$result = [pscustomobject]@{ Profile = $profileName; Api = "-"; Ui = "-"; Status = "Failed"; Package = ""; Message = "" }
			$results.Add($result)

			# A UI that lacks a required file is never built. A Ui run has nothing else to do;
			# an All run still packages the API and reports the profile as Partial.
			$requireFailure = $requireFailures[$profileName]
			if ($requireFailure -and $Part -eq "Ui") {
				$result.Ui = "Failed"
				$result.Message = $requireFailure
				Write-LogError "[$profileName] $requireFailure"
				continue
			}

			try {
				# The UI build command is picked first, so a profile whose UI is not built
				# (no command for it) is not held to the UI's {Version} either.
				$template = $null
				if ($uiFolder -and -not $requireFailure) {
					$template = Select-PublishUiBuildCommand -Settings $settings -Profile $profileName -UiPath $uiFolder -EnvProfiles $envProfiles
				}

				$layout = Resolve-PublishPackageLayout -Settings $settings -Profile $profileName -Project $projectName -Date $date -Part $Part -PathTokens $pathTokens -Environment $environments[$profileName] -ApiVersion $apiVersion -UiVersion $uiVersion
				$result.Package = $layout.PackageFolder

				$separator = [System.IO.Path]::DirectorySeparatorChar
				foreach ($folder in $protectedFolders) {
					if (($folder + $separator).StartsWith($layout.PackageFolder + $separator, [System.StringComparison]::OrdinalIgnoreCase)) {
						throw "PackageFolder [$($layout.PackageFolder)] is or holds [$folder] - a run would empty it. Give the package a folder of its own."
					}
				}
				if (Test-Path -LiteralPath (Join-Path -Path $layout.PackageFolder -ChildPath ".git")) {
					throw "PackageFolder [$($layout.PackageFolder)] holds a git repository - a run would empty it. Give the package a folder of its own."
				}

				if ($wantsApi -and $layout.Api.Kind -eq "Unknown") {
					throw "ApiName uses {Version}, but [$apiVersionFile] names no <Version>."
				}
				if ($template -and $layout.Ui.Kind -eq "Unknown") {
					throw "UiName uses {Version}, but [$uiVersionFile] names no version."
				}

				$apiSource = $null
				if ($wantsApi) {
					$apiStaging = Join-Path -Path $stagingRoot -ChildPath "$index\api"
					$api = Invoke-PublishApiPart -ApiProject $apiProject -Profile $profileName -Settings $settings -Steps $steps -StagingPath $apiStaging -Project $projectName -Date $date -Environment $environments[$profileName]
					if (-not $api.Success) {
						$result.Api = "Failed"
						$result.Message = $api.Message
						Write-LogError "[$profileName] $($api.Message)"
						continue
					}
					$result.Api = "OK"
					$apiSource = $api.Path
				}

				$uiSource = $null
				if ($uiFolder -and $requireFailure) {
					Write-LogWarning "[$profileName] $requireFailure"
					$result.Ui = "Skipped"
					$result.Message = $requireFailure
				}
				elseif ($uiFolder) {
					if ($template) {
						$ui = Invoke-PublishUiPart -UiPath $uiFolder -Profile $profileName -Command $template -Settings $settings -Steps $steps -Project $projectName -Date $date -Environment $environments[$profileName]
						if (-not $ui.Success) {
							$result.Ui = "Failed"
							$result.Message = $ui.Message
							Write-LogError "[$profileName] $($ui.Message)"
							continue
						}
						$result.Ui = "OK"
						$uiSource = $ui.Path
					}
					else {
						$result.Ui = "Skipped"
					}
				}

				if ($Part -eq "Ui" -and -not $uiSource) {
					$result.Message = "the UI was not built"
					continue
				}

				# An All run rebuilds the package folder, so a UI output left by an earlier run
				# goes when this run built no UI.
				if ($Part -eq "All" -and -not $uiSource -and $layout.Ui.Kind -in @("Zip", "Folder") -and (Test-Path -LiteralPath $layout.Ui.Path)) {
					Write-LogWarning "[$profileName] The existing UI output [$($layout.Ui.Leaf)] is removed - this run built no UI!"
				}

				Save-PublishPackage -Layout $layout -Part $Part -ApiSource $apiSource -UiSource $uiSource -ZipLayout $settings.ZipLayout
				$result.Status = if ($Part -eq "All" -and $result.Ui -ne "OK") { "Partial" } else { "OK" }
			}
			catch {
				$result.Message = $_.Exception.Message
				Write-LogError "[$profileName] $($_.Exception.Message)" -Exception $_
			}
		}
	}
	finally {
		if (Test-Path -LiteralPath $stagingRoot) {
			Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue
		}
	}

	# ---- Summary ----
	Write-LogTitle "Publish Summary" -BlankLineAfter
	foreach ($row in @(Format-PublishSummary -Results $results.ToArray())) {
		Write-LogSegments @(@{ Text = $row.Text; Style = $row.Style }) -NoLeadingNewline
	}

	$failed = @($results | Where-Object { $_.Status -eq "Failed" })
	$written = @($results | Where-Object { $_.Status -ne "Failed" } | ForEach-Object { $_.Package } | Select-Object -Unique)

	if ($written.Count -gt 0 -and $steps.OpenFolder) {
		$folderToOpen = if ($written.Count -eq 1) { $written[0] } else { Split-Path -Path $written[0] -Parent }
		# Type checks, not -eq: "$true -eq 'Ask'" is $true (the string converts to a boolean).
		$open = $steps.OpenFolder -is [bool] -and $steps.OpenFolder
		if ($steps.OpenFolder -is [string] -and $steps.OpenFolder -eq "Ask") {
			$open = (Resolve-Selection -MenuTitle "[Open Output Folder]") -eq "Yes"
		}
		if ($open) {
			Start-Process explorer.exe $folderToOpen
		}
	}

	$global:LASTEXITCODE = if ($failed.Count -gt 0) { 1 } else { 0 }

	if ($PassThru) {
		return $results.ToArray()
	}
}
