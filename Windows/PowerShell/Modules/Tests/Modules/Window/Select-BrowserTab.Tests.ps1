#Requires -Modules Pester

BeforeAll {
	$ModuleRoot = (Get-RepositoryPath).Modules
	Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

	. "$ModuleRoot\Window\Functions\Select-BrowserTab.ps1"

	# A stand-in for a UI Automation tab element: TryGetCurrentPattern hands out a fake
	# SelectionItemPattern whose Select() sets IsSelected when $SelectTakesEffect is set.
	function New-TestTabElement {
		param([bool]$HasPattern = $true, [bool]$SelectTakesEffect = $true)
		$pattern = [PSCustomObject]@{ Current = [PSCustomObject]@{ IsSelected = $false }; TakesEffect = $SelectTakesEffect; SelectCalls = 0 }
		$pattern | Add-Member -MemberType ScriptMethod -Name Select -Value {
			$this.SelectCalls++
			if ($this.TakesEffect) { $this.Current.IsSelected = $true }
		}
		$element = [PSCustomObject]@{ Pattern = $pattern; HasPattern = $HasPattern }
		$element | Add-Member -MemberType ScriptMethod -Name TryGetCurrentPattern -Value {
			param($patternId, [ref]$patternOut)
			if (-not $this.HasPattern) { return $false }
			$patternOut.Value = $this.Pattern
			return $true
		}
		$element
	}
}

Describe "Select-BrowserTab" {
	BeforeEach {
		Mock Start-Sleep { }
		Mock Write-LogDebug { }
	}

	It "selects the tab and confirms it took effect" {
		$element = New-TestTabElement

		Select-BrowserTab -Tab ([PSCustomObject]@{ Name = 'MyRepo'; Element = $element }) | Should -BeTrue
		$element.Pattern.SelectCalls | Should -Be 1
	}

	It "returns false when the selection never takes effect" {
		$element = New-TestTabElement -SelectTakesEffect $false

		Select-BrowserTab -Tab ([PSCustomObject]@{ Name = 'MyRepo'; Element = $element }) -TimeoutMilliseconds 0 | Should -BeFalse
	}

	It "returns false for a tab without the selection pattern" {
		Select-BrowserTab -Tab ([PSCustomObject]@{ Name = 'MyRepo'; Element = (New-TestTabElement -HasPattern $false) }) | Should -BeFalse
	}

	It "returns false for a tab without an element" {
		Select-BrowserTab -Tab ([PSCustomObject]@{ Name = 'MyRepo'; Element = $null }) | Should -BeFalse
	}

	It "returns false when the element is gone" {
		$element = [PSCustomObject]@{}
		$element | Add-Member -MemberType ScriptMethod -Name TryGetCurrentPattern -Value { throw 'The element is not available' }

		Select-BrowserTab -Tab ([PSCustomObject]@{ Name = 'MyRepo'; Element = $element }) | Should -BeFalse
	}
}
