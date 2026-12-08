# Get-VideoTranscript

Writes the transcript of a video to a Markdown file, or prints it with `-Print`, from the captions the external tool `yt-dlp` fetches. Alias: ``transcript``.

> [!NOTE]
> Every value on this page belongs in `Configuration.local.psd1`, never in the base `Configuration.psd1`. The base file is upstream's, it ships empty-by-default, and it is deep-merged with your local file at load time by `Load-PathConfiguration`. See [Fork Model](../../../contributing/fork-model.md).

## Configuration Keys

| Key | Type | Default (base) | What it controls |
| --- | ---- | -------------- | ---------------- |
| [`Transcript.OutputRoot`](../../configuration-reference.md#video-transcript) | string | `""` (the Desktop) | Where the transcript file lands: an absolute path, or a path relative to the Desktop. Created when it does not exist. Not used with `-Print`. |
| [`Transcript.Language`](../../configuration-reference.md#video-transcript) | string | `"en"` | The caption language code. `-Language` overrides it for one call. |
| [`Transcript.IncludeHeader`](../../configuration-reference.md#video-transcript) | bool | `$true` | Start the transcript with the title, the channel and the link. `-NoHeader` turns it off for one call. |
| [`Transcript.ParagraphGapSeconds`](../../configuration-reference.md#video-transcript) | number | `2` | A pause in speech this long starts a new paragraph. `0` turns the rule off. |
| [`Transcript.ParagraphMaxWords`](../../configuration-reference.md#video-transcript) | int | `120` | A paragraph ends at the first sentence end after this many words, or after one and a half times as many when no sentence end comes. |
| [`Transcript.<Site>`](../../configuration-reference.md#video-transcript) | hashtable | `YouTube = @{}` (empty) | A site block: overrides any of the five keys above for videos of that site only. Named after the site as `yt-dlp` reports it, compared case-insensitively. |

The function reads these through `Get-TranscriptSettings`, which merges and validates them.

## Decisions

1. Where should transcript files land?
    - Options: An absolute path, or a path relative to the Desktop (`"Transcripts"`); the folder is created when it does not exist.
    - Default: The Desktop.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)
2. Which caption language do you want by default?
    - Options: A caption language code (`en`, `de`, ...). A manual track in that language is preferred; the automatic track is used only when it is the video's own language, never one of the site's machine translations.
    - Default: `en`.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)
3. Should a transcript start with the title, the channel and the link?
    - Options: `$true` or `$false`.
    - Default: `$true`.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)
4. How long should the paragraphs be?
    - Options: `ParagraphGapSeconds` from 0 to 3600 (`0` never breaks on a pause) and `ParagraphMaxWords` as a whole number from 1 to 100000.
    - Default: A pause of `2` seconds, or the first sentence end after `120` words.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)
5. Does one site need different settings?
    - Options: A block named after the site as `yt-dlp` reports it, holding any of the five keys.
    - Default: None - the shipped `YouTube` block is empty, so every site uses the top-level values.
    - More detail: [`Transcript`](../../configuration-reference.md#video-transcript)

## Where to Put Values

All of it goes in `Configuration.local.psd1`, at the repository's `Windows/PowerShell/` directory, beside the base `Configuration.psd1`. Create the file if it does not exist yet - a minimal one is a single `@{}` hashtable - or let `Initialize-Configuration` write the skeleton for you.

> [!WARNING]
> The merge is not uniform. **Hashtables deep-merge per key**, so adding one entry to a hashtable leaves every other entry alone. **Arrays and scalars replace wholesale**, so supplying an array key in your local file discards the entire base array. When you want to *add* to a shipped array, copy the whole base array out of `Configuration.psd1` first and add your entry to the copy.

## Steps Overview

1. Install `yt-dlp`
2. Set the top-level keys of `Transcript`
3. Set a site block
4. Reload and confirm the merge landed

## Step 1: Install `yt-dlp`

`Get-VideoTranscript` needs `yt-dlp` on PATH. `yt-dlp` is not part of the base app lists: the first `transcript` call that misses it asks whether to install it now ([Confirm-ExternalTool](../application/Confirm-ExternalTool.md)), installs it on Yes and carries on. To install it up front instead (or where `ExternalTools.Mode` is `"Never"`), run the command below and open a new terminal so PATH is picked up; to have Bootstrap install it, add it to your own app list.

```powershell
winget install yt-dlp.yt-dlp
```

> [!TIP]
> Troubleshooting: if YouTube starts refusing requests although `yt-dlp` is up to date, `yt-dlp` may need a JavaScript runtime such as `deno` on PATH. See [transcript fails with "HTTP Error 429"](../../../reference/troubleshooting.md#transcript-fails-with-http-error-429-or-the-site-refuses-the-captions).

## Step 2: Set the top-level keys of `Transcript`

These hold for every site. `OutputRoot` is an absolute path, or a path relative to the Desktop; empty is the Desktop itself. The file is named `<title>_<yyyyMMdd>_<HHmmss>.md` and an existing file is never overwritten. `Transcript` is a hashtable, so only the keys you change need restating.

```powershell
Transcript = @{
    OutputRoot          = "Transcripts"
    Language            = "en"
    IncludeHeader       = $true
    ParagraphGapSeconds = 2
    ParagraphMaxWords   = 120
}
```

## Step 3: Set a site block

Any other key of `Transcript` that holds a hashtable is a site block. It is named after the site as `yt-dlp` reports it (compared case-insensitively, so `YouTube` matches the reported `Youtube`) and overrides any of the five keys for videos of that site only. A site without a block uses the top-level keys. `yt-dlp --print extractor_key "<link>"` shows the name a link's site goes by.

```powershell
Transcript = @{
    YouTube = @{ ParagraphMaxWords = 80 }
}
```

Only the json3 caption format (YouTube's) is read, so a video of another site works only when that site offers its captions in json3.

## Step 4: Reload and confirm the merge landed

Reload the profile, then read the merged values back. `$global:Configuration` after a reload is the ground truth - if what you set is not there, the local file did not parse or the key is nested one level away from where you put it.

```powershell
Reload-PowerShellProfile
$global:Configuration.Transcript
Get-TranscriptSettings -Site "Youtube"
```

## Verification

Read-only checks. None of these change anything.

```powershell
Get-Command yt-dlp
Get-TranscriptSettings
Get-TranscriptSettings -Site "Youtube"
transcript https://www.youtube.com/watch?v=VIDEO_ID -Print | Select-Object -First 10
```

`Get-TranscriptSettings` throws on an invalid value (a non-boolean `IncludeHeader`, an empty `Language`, a negative `ParagraphGapSeconds`, a `ParagraphMaxWords` below 1), the same error a real run would stop on. With `-Print` the transcript lines are the output and no file is written. When the language has no usable track, the error names the video's own language and the languages that have manual captions: pick one with `-Language`. If a value reads back as empty, the two usual causes are a parse error in `Configuration.local.psd1` (run `Test-ConfigurationSchema`) and a key placed at the wrong nesting level.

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

- [`Get-VideoTranscript` in the Helper module reference](../../../modules/helper.md#get-videotranscript) - parameters, usage and behaviour
- [`Get-TranscriptSettings` configuration guide](Get-TranscriptSettings.md) - how the layers merge
- [Helper configuration guides](README.md) - every guide for this module
- [WinuXConfigurator](../../winux-configurator.md) - have an AI assistant walk these decisions with you
- [Configuration reference](../../configuration-reference.md#video-transcript) - every key, section by section
