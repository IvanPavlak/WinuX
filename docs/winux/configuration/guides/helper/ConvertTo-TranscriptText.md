# ConvertTo-TranscriptText

Turns the events of a json3 caption file into the Markdown lines of a transcript: paragraphs, with a heading where a chapter starts. Its paragraph settings come from the caller (`Get-TranscriptSettings`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
ConvertTo-TranscriptText -Events $captions.events -Chapters $info.chapters
ConvertTo-TranscriptText -Events $captions.events -ParagraphGapSeconds 0 -ParagraphMaxWords 80
```

## Related

- [`ConvertTo-TranscriptText` in the Helper module reference](../../../modules/helper.md#convertto-transcripttext) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
