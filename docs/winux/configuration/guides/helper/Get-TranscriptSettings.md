# Get-TranscriptSettings

Returns the merged `Get-VideoTranscript` settings for one site: the built-in defaults, then the top-level keys of `Transcript`, then the site block of `Transcript` that matches the site, later wins key by key.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`Transcript`](../../configuration-reference.md#video-transcript) (top-level keys) | hashtable | `OutputRoot = ""`, `Language = "en"`, `IncludeHeader = $true`, `ParagraphGapSeconds = 2`, `ParagraphMaxWords = 120` | The second layer, over the built-in defaults (which are the same values). A key left out, or set to `$null`, keeps the built-in value. |
| [`Transcript.<Site>`](../../configuration-reference.md#video-transcript) | hashtable | `YouTube = @{}` (empty) | The third layer, for one site: any of the five keys. Every hashtable-valued key of `Transcript` is a site block, matched case-insensitively against the site name `yt-dlp` reports. |

## Decisions

1. Which settings hold for every site?
    - Options: Any of the five keys: `OutputRoot` (a path, absolute or relative to the Desktop), `Language` (a caption language code), `IncludeHeader` (`$true` or `$false`), `ParagraphGapSeconds` (a number from 0 to 3600), `ParagraphMaxWords` (a whole number of 1 or more).
    - Default: The shipped values (the Desktop, `en`, header on, `2`, `120`).
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)
2. Which settings differ for one site?
    - Options: The same five keys in a block named after the site as `yt-dlp` reports it (`YouTube`, compared case-insensitively).
    - Default: None - a site without a block, and an empty block, take the top-level values.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Set the top-level keys of `Transcript`
2. Set a site block
3. Reload and confirm the merge landed

## Step 1: Set the top-level keys of `Transcript`

`IncludeHeader` must be a boolean, `Language` must not be empty, `ParagraphGapSeconds` must be a number from 0 to 3600 and `ParagraphMaxWords` a whole number from 1 to 100000 - anything else throws. `Transcript` is a hashtable, so only the keys you change need restating.

```powershell
Transcript = @{
    OutputRoot = "Transcripts"
    Language   = "en"
}
```

## Step 2: Set a site block

A site block holds any of the five keys and overrides them for videos of that site only. A key that is not one of the five is ignored, and so is a key left `$null` or empty: the top-level value stays.

```powershell
Transcript = @{
    YouTube = @{ ParagraphMaxWords = 80 }
}
```

## Step 3: Reload and confirm the merge landed

```powershell
Reload-PowerShellProfile
Get-TranscriptSettings -Site "Youtube"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-TranscriptSettings
Get-TranscriptSettings -Site "Youtube" | Format-Table -AutoSize
$global:Configuration.Transcript
```

`Get-TranscriptSettings` without `-Site` shows the top-level values alone, and with `-Site` the values a video of that site gets; it throws on an invalid value, the same error a real run would stop on. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

## Complete Example

A `Configuration.local.psd1` that configures everything on this page. Values are illustrative - substitute your own.

```powershell
# Configuration.local.psd1
@{
    Transcript = @{
        OutputRoot          = "Transcripts"
        Language            = "en"
        IncludeHeader       = $true
        ParagraphGapSeconds = 2
        ParagraphMaxWords   = 120
        YouTube             = @{ ParagraphMaxWords = 80 }
    }
}
```

## Related

- [`Get-TranscriptSettings` in the Helper module reference](../../../modules/helper.md#get-transcriptsettings) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - what each key does in a run
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#video-transcript) - every key, section by section
