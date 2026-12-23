# Step-MenuState

Applies one key press to the state of a menu and returns the new state.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$state = Step-MenuState -State $state -Key ([Console]::ReadKey($true)) -PageSize 10
```

## Related

- [`Step-MenuState` in the Helper module reference](../../../modules/helper.md#step-menustate) - parameters, usage and behaviour
- [Helper configuration guides](README.md) - every guide for this module
