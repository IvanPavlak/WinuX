function Initialize-WSLEnvironment {
	<#
	.SYNOPSIS
		Installs and configures fastfetch and oh-my-posh inside the configured WSL distribution.

	.DESCRIPTION
		Installs the fastfetch system info tool inside the `DefaultWSLDistribution` distribution
		via apt (from the fastfetch PPA, as root), then adds `fastfetch` to `.bashrc` so it runs
		automatically on shell startup. It then installs `unzip` (as root) and `oh-my-posh`
		(official install script) and appends an `oh-my-posh init bash` line to `~/.profile`, pointing at
		the theme of the Windows prompt (Resolve-OhMyPoshTheme) under `/mnt/<drive>/`. Each step
		skips what is already installed or configured. Every `wsl` call targets the configured
		distribution explicitly; the function does nothing until `DefaultWSLDistribution` is set.

		An `oh-my-posh init bash` line that is already there stays as it is, with one exception:
		the line WinuX itself wrote for that theme in the themes folder of the old MSI install.
		It is replaced once the theme can be read at its new place.

	.EXAMPLE
		Initialize-WSLEnvironment
		Installs fastfetch and oh-my-posh and adds them to WSL shell initialization.
	#>
	Write-LogTitle "Configuring WSL Environment"

	$distro = Get-ConfigSetting -Path 'DefaultWSLDistribution'
	if (-not (Confirm-ConfigValue $distro "DefaultWSLDistribution not configured - skipping WSL environment setup!")) {
		return
	}

	# Always target the configured distribution explicitly: Docker Desktop and podman
	# machines routinely steal the WSL *default*, and a bare `wsl` would then provision
	# the wrong distro.

	# Check if fastfetch is installed
	$fastfetchInstalled = wsl -d $distro bash -c "command -v fastfetch &> /dev/null && echo 'true' || echo 'false'"
	if ($fastfetchInstalled -ne 'true') {
		Write-LogTitle "Installing fastfetch" -BlankLineAfter
		Invoke-LoggedCommand { wsl -d $distro -u root add-apt-repository ppa:zhangsongcui3371/fastfetch -y 2>&1 }
		Invoke-LoggedCommand { wsl -d $distro -u root apt update 2>&1 }
		Invoke-LoggedCommand { wsl -d $distro -u root apt install fastfetch -y 2>&1 }
		Write-LogSuccess "fastfetch installed!"
	}
	else {
		Write-LogWarning "fastfetch is already installed!"
	}

	# Check if fastfetch is in .bashrc
	$bashrcCheck = wsl -d $distro bash -c "grep -q 'fastfetch' ~/.bashrc && echo 'exists' || echo 'missing'"
	if ($bashrcCheck -eq 'missing') {
		Write-LogTitle "Adding fastfetch to .bashrc"
		Invoke-LoggedCommand { wsl -d $distro bash -c "echo '' >> ~/.bashrc && echo 'fastfetch' >> ~/.bashrc" 2>&1 }
		Write-LogSuccess "fastfetch added to .bashrc!"
	}
	else {
		Write-LogWarning "fastfetch is already configured in .bashrc!"
	}

	# The oh-my-posh installer needs unzip. Installed as root, so no sudo password is asked.
	$unzipInstalled = wsl -d $distro bash -c "command -v unzip &> /dev/null && echo 'true' || echo 'false'"
	if ($unzipInstalled -ne 'true') {
		Write-LogTitle "Installing unzip" -BlankLineAfter
		Invoke-LoggedCommand { wsl -d $distro -u root apt install unzip -y 2>&1 }
	}

	Write-LogTitle "Configuring oh-my-posh"
	$tempScript = "/tmp/setup-ohmyposh.sh"
	$ohmyposhScript = @'
#!/bin/bash

# Check and install oh-my-posh if needed
printf "\n[Installing oh-my-posh]\n\n"
if ! command -v oh-my-posh &> /dev/null; then
    curl -s https://ohmyposh.dev/install.sh | bash -s
    printf "\n=> oh-my-posh installed!\n"
else
    printf "\n oh-my-posh is already installed!"
fi

# Add oh-my-posh to .profile if not already present. The values are read from a quoted
# here-document, so nothing in a path is expanded: the theme, the line that loads it, and the
# two lines WinuX may have written for the old themes folder (unquoted, later quoted).
printf "\n[Adding oh-my-posh to .profile]\n\n"
{
    IFS= read -r THEME
    IFS= read -r NEW_LINE
    IFS= read -r OLD_LINE
    IFS= read -r OLD_QUOTED_LINE
} <<'WINUX_PROMPT'
__THEME__
__NEWLINE__
__OLDLINE__
__OLDQUOTEDLINE__
WINUX_PROMPT
if ! grep -q "oh-my-posh init bash" ~/.profile 2>/dev/null; then
    printf '\n%s\n' "$NEW_LINE" >> ~/.profile
    printf "\n=> oh-my-posh added to .profile!"
elif [ "$NEW_LINE" != "$OLD_QUOTED_LINE" ] &&
    grep -qxF -e "$OLD_LINE" -e "$OLD_QUOTED_LINE" ~/.profile &&
    { [ "${THEME#/}" = "$THEME" ] || test -r "$THEME"; }; then
    UPDATED=$(mktemp) &&
        NEW_LINE="$NEW_LINE" OLD_LINE="$OLD_LINE" OLD_QUOTED_LINE="$OLD_QUOTED_LINE" awk '
            $0 == ENVIRON["OLD_LINE"] || $0 == ENVIRON["OLD_QUOTED_LINE"] { print ENVIRON["NEW_LINE"]; next }
            { print }' ~/.profile > "$UPDATED" &&
        cat "$UPDATED" > ~/.profile &&
        printf "\n=> oh-my-posh in .profile now loads the theme from its new place!"
    rm -f "$UPDATED"
else
    printf "\n oh-my-posh is already configured in .profile"
fi

# Reload profile
source ~/.profile 2>/dev/null || true
'@

	$theme = Resolve-OhMyPoshTheme
	if (-not $theme) { $theme = Join-Path $env:USERPROFILE ".config\oh-my-posh\WinuX.omp.json" }
	$themeName = [System.IO.Path]::GetFileName($theme)
	# C:\x becomes /mnt/c/x; a theme name or a URL stays as it is.
	$wslTheme, $oldTheme = foreach ($path in $theme, (Join-Path $env:LOCALAPPDATA "Programs\oh-my-posh\themes\$themeName")) {
		if ($path -match '^([A-Za-z]):[\\/](.*)$') { "/mnt/$($Matches[1].ToLowerInvariant())/$($Matches[2].Replace('\', '/'))" } else { $path }
	}
	$newLine, $oldQuotedLine = foreach ($path in $wslTheme, $oldTheme) {
		'eval "$(oh-my-posh init bash --config ''{0}'')"' -f $path.Replace("'", "'\''")
	}
	$oldLine = 'eval "$(oh-my-posh init bash --config /mnt/c/Users/{0}/AppData/Local/Programs/oh-my-posh/themes/{1})"' -f $env:USERNAME, $themeName
	$ohmyposhScript = $ohmyposhScript.Replace('__THEME__', $wslTheme).Replace('__NEWLINE__', $newLine).Replace('__OLDLINE__', $oldLine).Replace('__OLDQUOTEDLINE__', $oldQuotedLine)

	Invoke-LoggedCommand { $ohmyposhScript | wsl -d $distro bash -c "tr -d '\r' | tee $tempScript > /dev/null" 2>&1 }
	Invoke-LoggedCommand { wsl -d $distro chmod +x $tempScript 2>&1 }
	wsl -d $distro bash $tempScript
	Invoke-LoggedCommand { wsl -d $distro rm -f $tempScript 2>&1 }

	Write-LogSuccess "WSL environment initialization complete!"
}
