# Resolve-TranscriptTrack

Picks the caption track of a video for one language: a manual track first, the automatic track only in the video's own language. The language comes from the caller (`Get-VideoTranscript`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
$track = Resolve-TranscriptTrack -Info $info -Language "en"
if ($null -eq $track) { "no English captions" }
```

## Related

- [`Resolve-TranscriptTrack` in the Helper module reference](../../../modules/helper.md#resolve-transcripttrack) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
