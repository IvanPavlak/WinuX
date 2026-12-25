function Test-WindowExists {
	<#
	.SYNOPSIS
		Tells whether a window handle still belongs to the process it was read from.

	.DESCRIPTION
		True for a hidden window as well, unlike Test-WindowVisible: an app that closes to the tray
		keeps its window, so a lock on it has to hold. The process is compared because Windows can give
		the number of a closed window to a new one.

	.PARAMETER Handle
		The window handle.

	.PARAMETER ProcessId
		The process the window belonged to when its handle was read.

	.OUTPUTS
		[bool] $true while the window exists and belongs to that process.

	.EXAMPLE
		Test-WindowExists -Handle $window.Handle -ProcessId $window.ProcessId
	#>
	[CmdletBinding()]
	[OutputType([bool])]
	param(
		[Parameter(Mandatory = $true)]
		[IntPtr]$Handle,

		[Parameter(Mandatory = $true)]
		[int]$ProcessId
	)

	if ($Handle -eq [IntPtr]::Zero -or -not [WindowModule.Native]::IsWindow($Handle)) {
		return $false
	}

	[uint32]$owner = 0
	[void][WindowModule.Native]::GetWindowThreadProcessId($Handle, [ref]$owner)
	return [int]$owner -eq $ProcessId
}
