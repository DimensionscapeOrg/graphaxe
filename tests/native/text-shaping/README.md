# Native text-shaping regression

These standalone tests use real Lime/HarfBuzz bindings, without a renderer,
application host, embedded test font, or server. Pass a local TrueType font path.
Use the same font on both targets when comparing results.

`Main` checks ASCII, compact Latin-1, mixed scripts, combining marks, supplementary
characters, embedded nulls, Arabic and Hebrew in automatic/LTR/RTL directions.
The reference buffer receives explicit codepoints with UTF-16 cluster indices,
independent of the production string-input path. It compares glyph IDs, clusters,
advances, offsets, source lengths and cached runs. Alignment enum coverage also
exercises the format-construction path.

From the Graphaxe repository root, on Windows:

```powershell
# The source root is absolute for native build-include resolution.
$gxSource = Join-Path $PWD 'src'
haxe tests/native/text-shaping/common.hxml -cp $gxSource -main Main -hl bin/test/text-shaping.hl
haxe tests/native/text-shaping/common.hxml -cp $gxSource -main VideoDisplaySmoke -hl bin/test/video-display-smoke.hl

# Use a HashLink runtime with matching Lime and dependency libraries on its search path.
hl bin/test/text-shaping.hl C:/Windows/Fonts/arial.ttf
hl bin/test/video-display-smoke.hl
# Optional: also decode RGBA frames, pause, seek, resume and stop a supplied video.
hl bin/test/video-display-smoke.hl path/to/video.mp4

haxe tests/native/text-shaping/common.hxml -cp $gxSource -main Main -cpp bin/test/text-shaping-cpp -D HXCPP_M64 -D HXCPP_CONSOLE -D no-compilation
Push-Location bin/test/text-shaping-cpp
haxelib run hxcpp Build.xml -DHXCPP_M64 -Dwindows -Drelease -DHXCPP_CONSOLE
# Place the matching Lime native library beside Main.exe before running.
./Main.exe C:/Windows/Fonts/arial.ttf
Pop-Location
```

The common defines include native audio types required by Lime's HashLink ABI;
omitting them changes object layouts even in a program that does not play audio.
Neither test installs or rebuilds native dependencies. Use the exact dependencies
of the selected Lime checkout when preparing its native library.

Byte-frame playback does not validate GPU presentation, listening/A-V sync,
device loss, or Vulkan. `VideoDisplaySmoke` creates and disposes a full GX video
display object, but does not claim an initialized-window rendering test.
