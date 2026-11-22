# Android

Graphaxe builds and runs on Android. `samples/minimal` and `samples/showcase` were proven on an
emulator at API 30 (x86_64, OpenGL ES 3.1), built with NDK 28.2 and JDK 17: they draw, take touch,
survive being paused and resumed, and follow the screen turning.

Not proven yet:

- API 34: no emulator image for it booted on the machine these were tested on.
- A phone. The APK carries arm64 code, but nothing has run on one.
- The soft keyboard and text entry.
- Losing the OpenGL context. The emulator kept it across pause and resume, so `Event.CONTEXT_LOST`
  and the restore that follows have not been seen on Android.

## Before the first build

1. Install the Android SDK, an NDK and JDK 17, and point Lime at them with `lime setup android`.
2. Have Lime's Android libraries built from the Lime you use. Lime warns when they are older than its
   sources, and then an app can stop at start with an error such as
   `lime_file_watcher_create does not have signature o`. `lime rebuild android` builds them again.
3. Give the project an application id in `Graphaxe.hx`. Android takes nothing else, and a build for
   Android or iOS stops early without one:

```haxe
public static final project:ProjectSpec = Project
	.named("Main")
	.identity("my-game", "My Game")
	.packageName("com.example.mygame")
```

## Build and run

From the project folder, for an emulator:

```bash
graphaxe build android -emulator
adb install -r bin/android/bin/app/build/outputs/apk/debug/my-game-debug.apk
adb shell monkey -p com.example.mygame -c android.intent.category.LAUNCHER 1
adb logcat --pid=$(adb shell pidof com.example.mygame)
```

Without `-emulator` the APK has arm64 and armv7 code, for phones. With it, it has x86_64 and arm64 as
well as armv7.

If the build ends at `'gradlew' is not recognized`, the shell has
`NoDefaultCurrentDirectoryInExePath` set, which keeps Windows from running Lime's Gradle script from
the project's folder. Clear it for the build: `unset NoDefaultCurrentDirectoryInExePath` in bash, or
`Remove-Item Env:NoDefaultCurrentDirectoryInExePath` in PowerShell.

## What is different on Android

- **OpenGL ES.** A device with OpenGL ES 3 has texture arrays, particle instancing and the shaders
  they need; one with only ES 2 falls back to drawing without them. An emulator may offer only ES 2
  until it is started with `-feature GLESDynamicVersion`.
- **Assets come out of the APK.** Packed textures, sounds, text and data are read whole, as a file in
  the package has nothing to seek on.
- **Compressed textures are ASTC**, where the device has `GL_KHR_texture_compression_astc_ldr`, and the
  PNG where it does not. `graphaxe provision-texture-tools` installs the encoder, once.
