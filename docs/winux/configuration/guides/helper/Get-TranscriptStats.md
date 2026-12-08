# Get-TranscriptStats

Sums a transcript up as its word count and the length of the video (`2394 words, 13:05`), for the line `Get-VideoTranscript` reports the saved file with. The lines and the length come from the caller, not from the configuration.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-TranscriptStats -Lines $body -DurationSeconds 785
```

## Related

- [`Get-TranscriptStats` in the Helper module reference](../../../modules/helper.md#get-transcriptstats) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
