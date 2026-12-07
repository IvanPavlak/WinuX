# Find-NpmBuildCandidates

Finds the npm projects under a folder whose `package.json` holds a given build script - the UI discovery of `Publish-Project`.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Find-NpmBuildCandidates -Root "C:\Repos\MyProject"
Find-NpmBuildCandidates -Root "C:\Repos\MyProject" -ScriptPattern "build" -Exclude e2e, docs
```

## Related

- [`Find-NpmBuildCandidates` in the Helper module reference](../../../modules/helper.md#find-npmbuildcandidates) - parameters, usage and behaviour
- [`Publish-Project` configuration guide](Publish-Project.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
