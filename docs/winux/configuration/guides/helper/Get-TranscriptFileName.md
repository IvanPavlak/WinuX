# Get-TranscriptFileName

Names the transcript file of a video: the title made safe for a file name, stamped with the time of the call, and numbered when the folder already holds that name. The folder comes from the caller (`Get-VideoTranscript`), not from the configuration directly.

## Configuration Keys

This function reads no `Configuration.psd1` keys. There is nothing to configure.

## Usage

```powershell
Get-TranscriptFileName -Title "My Video: Part 1/2?" -Id "VIDEO_ID" -Folder $outputFolder
```

## Related

- [`Get-TranscriptFileName` in the Helper module reference](../../../modules/helper.md#get-transcriptfilename) - parameters, usage and behaviour
- [`Get-VideoTranscript` configuration guide](Get-VideoTranscript.md) - the keys that drive it
- [Helper configuration guides](README.md) - every guide for this module
