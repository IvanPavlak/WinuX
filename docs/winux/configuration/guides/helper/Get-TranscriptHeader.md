# Get-TranscriptHeader

Builds the header lines of a transcript from the video metadata: the title as a heading, then the channel, the link, the video id and the upload date, each only when the metadata has it. Whether a transcript gets a header at all is decided by the caller (`Get-VideoTranscript`, from `Transcript.IncludeHeader` and `-NoHeader`), not here.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-TranscriptHeader -Info $info -Url $Url
```

## Related

- [`Get-TranscriptHeader` in the Helper module reference](../../../modules/helper.md#get-transcriptheader) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
