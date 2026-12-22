function Initialize-WSLEnvironment {
	<#
	.SYNOPSIS
		Installs and configures fastfetch and oh-my-posh inside the configured WSL distribution.

	.DESCRIPTION
		Installs the fastfetch system info tool inside the `DefaultWSLDistribution` distribution
		via apt (from the fastfetch PPA, as root), then adds `fastfetch` to `.bashrc` so it runs
		automatically on shell startup. It then installs `unzip` and `oh-my-posh` (official
		install script) and appends an `oh-my-posh init bash` line to `~/.profile`, pointing at
		the theme FILE NAME of `Universal.OhMyPoshThemeFile` (default WinuX.omp.json) inside
		`/mnt/c/Users/<Windows user>/AppData/Local/Programs/oh-my-posh/themes/`. Each step
		skips what is already installed or configured. Every `wsl` call targets the configured
		distribution explicitly; the function does nothing until `DefaultWSLDistribution` is set.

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

	Write-LogTitle "Configuring oh-my-posh"
	$tempScript = "/tmp/setup-ohmyposh.sh"
	$ohmyposhScript = @'
#!/bin/bash

# Check and install unzip if needed
printf "\n[Installing unzip]\n"
if ! dpkg -l | grep -q "^ii  unzip"; then
    sudo apt install unzip -y
    printf "\n=> unzip installed!"
else
    printf "\n unzip is already installed!\n"
fi

# Check and install oh-my-posh if needed
printf "\n[Installing oh-my-posh]\n\n"
if ! command -v oh-my-posh &> /dev/null; then
    curl -s https://ohmyposh.dev/install.sh | bash -s
    printf "\n=> oh-my-posh installed!\n"
else
    printf "\n oh-my-posh is already installed!"
fi

# Add oh-my-posh to .profile if not already present
printf "\n[Adding oh-my-posh to .profile]\n\n"
OHMYPOSH_LINE='eval "$(oh-my-posh init bash --config /mnt/c/Users/__WINUSER__/AppData/Local/Programs/oh-my-posh/themes/__OMPTHEME__)"'
if ! grep -q "oh-my-posh init bash" ~/.profile 2>/dev/null; then
    echo -e "\n$OHMYPOSH_LINE" >> ~/.profile
    printf "\n=> oh-my-posh added to .profile!"
else
    printf "\n oh-my-posh is already configured in .profile"
fi

# Reload profile
source ~/.profile 2>/dev/null || true
'@

	# Inject the current Windows username and the configured oh-my-posh theme filename into the
	# mounted-drive (/mnt/c/Users/...) path. Theme is config-driven (Universal.OhMyPoshThemeFile).
	$ohMyPoshThemeFile = Get-ConfigSetting -Path 'Universal.OhMyPoshThemeFile'
	$ompTheme = if ($ohMyPoshThemeFile) { Split-Path -Leaf $ohMyPoshThemeFile } else { "WinuX.omp.json" }
	$ohmyposhScript = $ohmyposhScript.Replace('__WINUSER__', $env:USERNAME).Replace('__OMPTHEME__', $ompTheme)

	Invoke-LoggedCommand { $ohmyposhScript | wsl -d $distro bash -c "tr -d '\r' | tee $tempScript > /dev/null" 2>&1 }
	Invoke-LoggedCommand { wsl -d $distro chmod +x $tempScript 2>&1 }
	# Called directly: installing unzip can ask for the sudo password at the terminal.
	wsl -d $distro bash $tempScript
	Invoke-LoggedCommand { wsl -d $distro rm -f $tempScript 2>&1 }

	Write-LogSuccess "WSL environment initialization complete!"
}
