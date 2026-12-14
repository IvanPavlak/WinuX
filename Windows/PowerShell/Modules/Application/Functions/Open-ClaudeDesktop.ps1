function Open-ClaudeDesktop {
	<#
	.SYNOPSIS
		Opens Claude Desktop.

	.DESCRIPTION
		Starts Claude Desktop using Start-Application by activating its MSIX package ("AnthropicPBC.Claude")
		through its AppUserModelID. Does nothing if Claude Desktop is already running.

		Claude Desktop installs as an MSIX package under the ACL-locked WindowsApps folder, so its
		executable cannot be started directly; the AppxPackage start method resolves the
		AppUserModelID from the package manifest and lets the shell activate it. The earlier
		Squirrel install under %LOCALAPPDATA%\AnthropicClaude is gone once the app moves to MSIX.

		The running check is scoped to the package's install folder (*\WindowsApps\AnthropicPBC.Claude_*) so it
		is not tripped by the Claude Code CLI, which also runs as a process named "claude" from the
		user profile. It also requires a visible main window (-RequireMainWindow): Claude Desktop
		keeps its Electron processes alive in the background after its window is closed, so without
		it a closed app counted as running. Activating the package while those background processes
		run brings the window back.

	.EXAMPLE
		Open-ClaudeDesktop
		Opens Claude Desktop.
	#>
	Start-Application `
		-AppName "Claude" `
		-ProcessName "claude" `
		-ProcessPathFilter "*\WindowsApps\AnthropicPBC.Claude_*" `
		-StartMethod AppxPackage `
		-PackageName "Claude" `
		-RequireMainWindow
}
