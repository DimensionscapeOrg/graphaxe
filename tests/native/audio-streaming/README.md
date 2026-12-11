# Native streamed-audio validation

A standalone Lime application that plays streamed sounds through real OpenAL, in real time, and checks what Lime
queues and when it starts each source. Nothing is listened to: Lime's opt-in test hooks (`-D lime_audio_test_hooks`,
compiled out otherwise) report every buffer a stream queues and every way a source is started (`play`, `together`,
`starved`), and each queued buffer is located in a full decode of the same file. A repeated, skipped or misplaced
stretch, a source started twice, or a reported time that steps backwards fails a check. Every frame it also compares
OpenAL's own count of each stream's queued buffers with Lime's: a buffer Lime failed to unqueue stays in OpenAL's queue,
OpenAL then keeps its old audio when Lime refills it, and the same stretch replays however right the refills look.

It writes its own fixture: a 44.1 kHz stereo WAV whose frames encode their own index, which SDL_sound streams
through the same path as Ogg Vorbis. Set `GRAPHAXE_AUDIO_TEST_OGG` to a real Ogg file to run the stream scenarios on
it as well (located with a small tolerance, as the reference and the stream may use different decoders).

| Scenario | Checks |
|---|---|
| `play_through` | Contiguous from frame 0 to the end, one start, one completion, reported time never steps back. |
| `seek_playing` | Continues from the seek target, the seek starts the source once, time never steps back after. |
| `pause_resume` | OpenAL plays on from the very place in the file where it paused, whether Lime kept the queue or filled it anew; nothing repeated or skipped across the pause, one start, time never steps back after. |
| `play_together` | Three fresh sources from one position: each started once inside the batch, still together. |
| `resume_together` | Three sources that played and paused, started together again (a song's resume): each from where it paused, with nothing repeated or skipped. |
| `stall` | A 1.5 s main-thread block, longer than the queued audio: lime's feeding thread keeps the stream playing, with no starved restart and nothing repeated across it. |
| `menu_music` | A pause menu's music: the music group, the whole sound as the loop range, started part way in, its volume rising every frame. |
| `inline_loops` | Lime's finite stream loops wrap to frame 0 twice, then complete once. |
| `read_streamed` (Ogg only) | `Sound.readFrames` on a stream while it plays: windows stepping at 60 fps, overlapping at 240 fps, after a jump ahead and a jump back, each matching the full decode; reads stop at the end. |
| `voice_loop_start` / `voice_loop_range` | Graphaxe's infinite loop from a start position restarts there; with the whole sound as its range, at 0. |

From the Graphaxe repository root, on Windows, with the current Lime sources (`haxelib path lime`):

```powershell
$limeRoot = 'C:/path/to/current/lime'
$env:GRAPHAXE_AUDIO_TEST_OUTPUT = Join-Path $PWD 'bin/test/audio-streaming-out'
New-Item -ItemType Directory -Path $env:GRAPHAXE_AUDIO_TEST_OUTPUT -Force | Out-Null
# Optional: $env:GRAPHAXE_AUDIO_TEST_OGG = 'C:/path/to/a/song.ogg'
# Optional: $env:GRAPHAXE_AUDIO_TEST_ONLY = 'seek_playing,stall'

haxe tests/native/audio-streaming/build.hxml
$env:PATH = "$limeRoot/ndll/Windows64;$env:PATH"
& "$limeRoot/templates/bin/hl/Windows64/hl.exe" bin/test/audio-streaming.hl
```

It prints a PASS/FAIL line per scenario, exits 1 on any failure and writes `result.json`. The whole run takes about
two minutes with an Ogg song, as every scenario plays in real time (muted).
