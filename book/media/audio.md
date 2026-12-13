# Audio

`gx.audio.AudioEngine` is the runtime-owned audio service.

In a normal Graphaxe app, you usually do not create it yourself. `GraphaxeRuntime` creates one and
the asset manager uses it automatically.

That means the natural way to think about audio in Graphaxe is:

- the runtime owns the engine
- sounds are assets
- playback produces voices
- mixer groups control categories

## Mental Model

The stack is easiest to understand like this:

- `AudioEngine` loads sounds, owns mixer state, and creates voices
- `Sound` is a reusable loaded asset
- `AudioVoice` is one live playback instance
- `AudioGroup` is a mixer node for routing and category control

That gives you a real structure for music, UI sounds, ambience, and gameplay effects instead of a
pile of isolated play calls.

## What The Engine Owns

The runtime audio engine manages:

- a backend
- an `AudioListener`
- the root `master` group
- default `music` and `soundEffects` groups
- the active voice list

Those defaults are a small thing that becomes very valuable once a project grows.

## Quick Start

For the simplest path:

```haxe
audio.load("assets/audio/click.ogg", function(sound)
{
	audio.playEffect(sound);
});
```

In a real Graphaxe app, you often already have the sound in the asset layer, so the common pattern
becomes:

```haxe
var click = runtime.assets.get(Assets.sound.ui.click);
runtime.audio.playEffect(click);
```

## Long Tracks

`load(...)` decodes the whole file into memory. For music, `stream(...)` decodes a little at a time as it plays:

```haxe
runtime.audio.stream("assets/audio/theme.ogg", function(sound)
{
	music = runtime.audio.playMusic(sound, new PlaybackOptions().withLoops(-1));
});
```

For a sound in the catalog, set the `cacheHint` of its rule to `AssetCacheHint.STREAM`.

In a browser a streamed sound plays through an audio element. It has no pan or position, it loops with a short gap, and
its samples can't be read.

## Mixer Groups

The default groups are:

- `master`
- `music`
- `soundEffects`

You can create your own subgroups with `createGroup(...)`, which is the right move when a project
wants separate control over things like:

- UI clicks
- dialogue
- ambience
- cutscenes

```haxe
var uiGroup = audio.createGroup("ui");
uiGroup.volume = 0.7;
```

## Playback Options

`PlaybackOptions` is where one-off playback becomes an authored decision instead of a follow-up
mutation exercise.

Useful helpers include:

- `withVolume(...)`
- `withPan(...)`
- `withPitch(...)`
- `withLoops(...)`
- `from(seconds)`, to start partway in
- `withRange(start, end)`, to play or loop one part of the sound
- `inGroup(...)`
- `at(...)`

That makes call sites much clearer:

```haxe
var voice = click.playWith(
	new PlaybackOptions()
		.withVolume(0.5)
		.withPitch(1.1)
		.inGroup(uiGroup)
);
```

## A Real Example

The media showcase scene uses runtime audio directly for music playback:

```haxe
var options = new PlaybackOptions().withLoops(-1).withVolume(muted ? 0.0 : 0.86);
musicVoice = runtime.audio.playMusic(trackSound, options);
```

That is a good pattern to copy for long-running score or ambience. Keep the returned `AudioVoice`
when the playback state matters after launch.

The voice dispatches `Event.SOUND_COMPLETE` when the sound reaches its end. You can tween it like anything else:

```haxe
runtime.juggler.tween(musicVoice, 1.5, Ease.QUAD_OUT).animate(VOLUME, 0);
```

## Many Voices At Once

`runtime.audio.pauseAll(?group)`, `resumeAll(?group)` and `stopAll(?group)` act on every voice, or on those of one group
and the groups in it. `getVoices()` returns the voices that are playing or paused.

Two sounds started one after the other can be some milliseconds apart. To start them on the same sample, as a song's
instrumental and vocals need:

```haxe
runtime.audio.startTogether(function()
{
	runtime.audio.playMusic(instrumental);
	runtime.audio.playMusic(vocals);
});
```

## Spatial Audio

Graphaxe also supports positioned playback through listener state and voice properties.

Good patterns:

- `sound.playAt(...)` for a quick positioned sound
- `PlaybackOptions.at(...)` when you want a fluent setup
- keep the returned `AudioVoice` when the sound source moves over time

This is useful even in mostly 2D projects when proximity and space matter to the mix.

## Reading A Sound's Samples

`Sound.readFrames(...)` copies a sound's decoded samples, for a spectrum, a level meter or a waveform:

```haxe
var samples = new haxe.ds.Vector<Float>(1024 * sound.channels);
var frames = sound.readFrames(Std.int(voice.position * sound.sampleRate), 1024, samples);
```

A frame holds one sample for each channel, from -1 to 1. Fewer frames come back near the end of the sound, and none
when its samples can't be read.

On the web, a sound is decoded once, by the browser, and is ready to play as soon as that is done. `readFrames` reads
the samples the browser plays from, so:

- a loaded sound's samples can be read at once, with nothing to wait for
- a sound whose samples are never read costs nothing for it, and one whose samples are read costs no more memory
- the browser decodes every sound to its own sample rate, so use `Sound.sampleRate` rather than the file's
- a sound the browser plays through an audio element has no samples to read

## Sound You Make Yourself

`AudioStream` plays samples your code makes while it runs: a synthesizer, an emulator, voice chat. Samples are signed
16-bit, left then right for stereo.

```haxe
var stream = new AudioStream(32000, 2, runtime.audio.soundEffects);
stream.play();

// each frame:
while (stream.queuedFrames < 1600)
{
	if (stream.push(synth.render(512), 512) < 512) break;
}
```

`push(...)` returns how many frames it took. It takes none when there is no audio device, so leave the loop when it takes
fewer than you gave.

Pass a group of `runtime.audio`. Without one the stream plays through `AudioEngine.shared`, which has a volume of its own.

## When The Audio Device Goes Away

On native targets that support it, Graphaxe opens the audio again when the device is lost, as when headphones are
unplugged, and voices play on. `AudioEngine.autoRecoverOnDeviceLoss = false` turns that off. To do it yourself, call
`AudioEngine.recoverDevice()`: it rebuilds every engine.

An engine you give to `runtime.setAudioEngine(...)` stays yours: dispose it when you are done with it.

## Picking The Right Level

Use `playEffect(...)` and `playMusic(...)` when:

- the default routing already matches the job

Use `PlaybackOptions` when:

- the play site needs authored volume, pan, pitch, looping, or grouping

Keep the returned `AudioVoice` when:

- the sound needs to respond to later game state

Use groups when:

- one slider or mute toggle should affect a whole category of playback

## Tips

- Let `runtime.audio` be the normal audio entry point in app code.
- Create mixer groups early once the project has more than a couple sound categories.
- Keep long-running music or ambience voices around instead of replaying them from scratch.
- Treat audio routing as part of app architecture, not as polish added at the end.
