function Configure-WSLSSH {
	<#
    .SYNOPSIS
        Copies the Windows .ssh directory into WSL with the permissions SSH asks for.

    .DESCRIPTION
        Copies the .ssh directory of the Windows profile into the WSL user's home directory and
        sets ownership and permissions:
        - Directories: 700 (rwx------)
        - Public keys (*.pub): 644 (rw-r--r--)
        - Everything else (config, private keys, known_hosts): 600 (rw-------)

        The copy is made beside the existing `.ssh` and takes its place only once it is complete,
        so a copy that fails leaves the existing one as it was. When the existing `.ssh` holds a
        file that Windows does not have, or another version of one, it is kept in the WSL home as
        `.ssh.backup-<yyyy-MM-dd_HH-mm-ss>` instead of deleted. It stays inside WSL because it can
        hold private keys, and WinuX never deletes it.

        The WSL username and home directory are derived from inside WSL - they routinely
        differ from the Windows username (Linux is case-sensitive and WSL accounts are
        lowercase by convention, e.g. Windows `Alice` vs WSL `alice`).

        Every `wsl` call targets `DefaultWSLDistribution` explicitly (`wsl -d`); the function
        does nothing until that key is configured, and skips when Windows has no .ssh directory
        or the WSL user cannot be determined.

    .EXAMPLE
        Configure-WSLSSH
    #>

	Write-LogTitle "Configuring WSL SSH"

	$distro = Get-ConfigSetting -Path 'DefaultWSLDistribution'
	if (-not (Confirm-ConfigValue $distro "DefaultWSLDistribution not configured - skipping WSL SSH setup!")) {
		return
	}

	$windowsSshDir = Join-Path $env:USERPROFILE ".ssh"
	if (-not (Test-Path -LiteralPath $windowsSshDir -PathType Container)) {
		Write-LogWarning "No .ssh directory on Windows - skipping WSL SSH setup => [$windowsSshDir]"
		return
	}

	# Always target the configured distribution explicitly: Docker Desktop and podman
	# machines routinely steal the WSL *default*, and a bare `wsl` would then run all
	# of this inside the wrong distro (e.g. podman's `user` account).

	# Never assume $env:USERNAME maps to the WSL account: `Alice` on Windows is not
	# `alice` in Linux, and a wrong name silently builds a root-owned /home/<Wrong>
	# that SSH never reads. Ask WSL itself for the default user and their home.
	$wslUser = "$(wsl -d $distro -e sh -c 'id -un')".Trim()
	$wslHome = "$(wsl -d $distro -e sh -c 'echo $HOME')".Trim()
	if (-not $wslUser -or -not $wslHome) {
		Write-LogError "Could not determine the WSL user - is the distribution initialized? Skipping WSL SSH setup!"
		return
	}

	# One script, so nothing can stop between its steps. The paths arrive as arguments ($1 to $4),
	# never as part of its text: a name with a space, a quote or an & stays one path.
	# Exit code 0: replaced, 10: replaced and the old one kept, anything else: nothing changed.
	$script = @'
home=$2; user=$3; stamp=$4
# Translated here, not read back by PowerShell, which could garble a non-English letter.
source=$(wslpath -a "$1") && [ -n "$source" ] || exit 1
current=$home/.ssh; new=$home/.ssh.new; old=$home/.ssh.backup-$stamp

fail() { rm -rf "$new"; exit 1; }

rm -rf "$new"
(umask 077; mkdir "$new") || exit 1
# -L copies what a link points to; a dangling link makes it fail, and the link itself is copied.
cp -rL "$source/." "$new/" 2>/dev/null || cp -r "$source/." "$new/" || fail
find "$new" -type d -exec chmod 700 {} + || fail
find "$new" -type f ! -name '*.pub' -exec chmod 600 {} + || fail
find "$new" -type f -name '*.pub' -exec chmod 644 {} + || fail
chown -R "$user:" "$new" || fail

if [ ! -e "$current" ] && [ ! -L "$current" ]; then
	mv "$new" "$current" || fail
	exit 0
fi

# Sockets of open connections are neither files nor links, so they do not count.
differs=$(cd "$current" && find . \( -type f -o -type l \) -exec sh -c '
	new=$1; shift
	for file; do cmp -s "$file" "$new/$file" || printf "%s\n" "$file"; done
' sh "$new" {} +) || fail

[ ! -e "$old" ] || fail
mv "$current" "$old" || fail
mv "$new" "$current" || { mv "$old" "$current"; fail; }
[ -n "$differs" ] || { rm -rf "$old"; exit 0; }
printf 'Only in WSL, or another version there:\n%s\n' "$differs"
exit 10
'@ -replace "`r"

	$sshDir = "$wslHome/.ssh"
	$stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'

	Write-LogStep "Copying [$windowsSshDir] => [$sshDir]"
	Invoke-LoggedCommand { wsl -d $distro -u root -e sh -c $script sh $windowsSshDir $wslHome $wslUser $stamp 2>&1 }
	$exitCode = $LASTEXITCODE

	if ($exitCode -notin 0, 10) {
		Write-LogError "SSH setup failed - the existing .ssh was left as it was => [$sshDir]"
		return
	}
	if ($exitCode -eq 10) {
		Write-LogWarning "Kept the previous .ssh => [$sshDir.backup-$stamp]"
	}
	Write-LogSuccess "SSH configured successfully!"
}
