# Expand-CachedWorkspaceTemplates

Expands the workspace templates through a cache file, so a shell start reads the expanded workspaces back instead of expanding them again.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure. It expands the [`WorkspaceActions`](../../configuration-reference.md#workspace-actions) and [`WorkspaceTemplates`](../../configuration-reference.md#workspace-templates) of the configuration it is given; both are configured on the [`Expand-WorkspaceTemplates`](../helper/Expand-WorkspaceTemplates.md) guide.

## Usage

```powershell
Expand-CachedWorkspaceTemplates -Configuration $global:Configuration -CacheFile $cache -SourceFile $base, $local -Quiet
```

## Related

- [`Expand-CachedWorkspaceTemplates` in the Bootstrap module reference](../../../modules/bootstrap.md#expand-cachedworkspacetemplates) - parameters, usage and behaviour
- [Bootstrap configuration guides](README.md) - every guide for this module
