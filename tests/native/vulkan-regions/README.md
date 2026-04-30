# Native Vulkan regional-upload oracle

This isolated, opt-in program exercises Graphaxe on an actual Vulkan device. It closes its own window
after writing `result.json` and an in-application `review.png` capture. It requires the compile
flag `graphaxe_vulkan_region_tests` and an explicit `GRAPHAXE_VULKAN_TEST_OUTPUT` directory.

Coverage:

- Raw 2D regional writes, transparent replacement and unchanged neighboring GPU pixels.
- Sparse array layers, several dirty layers in one staging payload, stable image/view/samplers.
- Updates during an active offscreen pass: earlier draws survive, later draws see new pixels,
  scissor state is restored and staging survives recorded commands.
- Full replacement, expired journal history, changed membership and resized 2D storage.
- Disposal of the last member and clearing a live family release cached images safely.
- Nested/asymmetric external-draw viewports, conversion from bottom-left Y, intersected parent
  scissors, projection/dynamic-state restoration, and unchanged bottom-right HUD pixels after
  an empty callback. This regression is independent of the callback's 3D rendering support.

The portable `TextureRegionalUploadTest` separately injects command-recording failures and
checks exact layer/offset/barrier arguments. The native test is a correctness/readback oracle,
not a benchmark, validation-layer certification, mip-chain test or compressed-array test.

## Build and run on Windows

Use local Graphaxe and Lime haxelib registrations. Generate/build `samples/minimal` first if its
`.graphaxe/generated`, `bin/windows/haxe` host files or native `lime.ndll` are absent:

```powershell
# From samples/minimal:
haxe -cp ../../src --run gx.tools.Run build --cwd . windows

# From tests/native/vulkan-regions:
haxe build.hxml
Push-Location obj
haxelib run hxcpp Build.xml -DHXCPP_M64 -Dwindows -Drelease
Pop-Location

$vulkanOutput = Join-Path $PWD ('output/' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $vulkanOutput -Force | Out-Null
$env:GRAPHAXE_VULKAN_TEST_OUTPUT = $vulkanOutput
$vulkanProbe = Start-Process -FilePath "$PWD/obj/ApplicationMain.exe" `
    -WorkingDirectory "$PWD/../../../samples/minimal/bin/windows/bin" `
    -WindowStyle Hidden -PassThru
if (!$vulkanProbe.WaitForExit(15000)) { throw 'Vulkan probe did not finish' }
$vulkanResult = Get-Content "$vulkanOutput/result.json" -Raw | ConvertFrom-Json
if (!$vulkanResult.passed) { throw ($vulkanResult | ConvertTo-Json -Depth 8) }
$vulkanResult
```

The HXML reuses the minimal sample's generated host/catalog, then overrides its `Main` through
the final classpath. It does not modify the sample or change another application's backend.
The compile flag and forced Vulkan backend are confined to this helper. Review the JSON's
`passed` field: process exit alone does not prove success. A missing capture/result or timeout
must not be reported as a passing run.
