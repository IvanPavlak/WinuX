# New-WSLSymbolicLink

Creates a single symlink inside a WSL distribution (`ln -s`) at `Path` pointing to `Target`, backing up whatever it replaces.

A real file already sitting at `Path` is copied out to `<Repo>\Backups\Windows\SymbolicLinks\<DisplayName>\<timestamp>\` on the Windows side (the timestamped folder created by [`Backup-RepositoryItem`](../helper/Backup-RepositoryItem.md), the copy done in-distro with `cp -a`) before it is removed, which matters most for files that only ever existed inside the distro (a shell profile) and so have no Windows copy to fall back on. That folder is gitignored, so the copies are easy to find and never committed. If the backup cannot be written the link is skipped and the existing item is left untouched. An existing symlink is replaced without a backup. `-BackupRoot` takes a Windows path and is translated into the distribution with `wslpath`. Each program in the distribution runs without a shell, so a path with a quote, `&`, `;` or `$` in it works.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
New-WSLSymbolicLink -Path "/home/user/.config/lazygit/config.yml" -Target "/mnt/c/Repo/LazyGit/config.yml" -Distribution "Ubuntu"
```

## Related

- [`New-WSLSymbolicLink` in the System module reference](../../../modules/system.md#new-wslsymboliclink) - parameters, usage and behaviour
- [System configuration guides](README.md) - every guide for this module
