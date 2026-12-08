# Get-TranscriptToolError

Picks the caption tool's own `ERROR:` line out of its captured output, or returns the caller's default when there is none. `Get-VideoTranscript` uses it to say why `yt-dlp` failed.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$toolOutput = & yt-dlp --skip-download --write-info-json -o $base $Url 2>&1
Get-TranscriptToolError -Output $toolOutput -Default "yt-dlp exited $LASTEXITCODE"
```

## Related

- [`Get-TranscriptToolError` in the Helper module reference](../../../modules/helper.md#get-transcripttoolerror) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
