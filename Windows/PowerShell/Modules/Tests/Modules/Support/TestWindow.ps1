# A real window of the test's own, for the functions whose native calls cannot be mocked. Dot-source
# it in BeforeAll and Dispose the window in AfterAll. A test never uses a window it did not open: on a
# machine somebody works on, that is one of theirs. Run-Tests keeps these windows off your desktop;
# a file started with Invoke-Pester shows them on it.

function New-TestWindow {
	param([string]$Title = 'Test window')
	Add-Type -AssemblyName System.Windows.Forms, System.Drawing
	$form = New-Object System.Windows.Forms.Form
	$form.Text = $Title
	$form.StartPosition = 'Manual'
	$form.Location = New-Object System.Drawing.Point(100, 100)
	$form.Size = New-Object System.Drawing.Size(400, 300)
	# 4 is SW_SHOWNOACTIVATE. Form.Show() stays hidden in a process that was started hidden, as the
	# test workers are.
	[void][WindowModule.Native]::ShowWindow($form.Handle, 4)
	return $form
}
