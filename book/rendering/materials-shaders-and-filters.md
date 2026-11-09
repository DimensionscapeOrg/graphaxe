# Materials, Shaders, And Filters

Graphaxe render customization starts with materials.

That matters because materials are not just a visual choice. They are also part of the batching
contract. The renderer needs to know whether two drawables can safely share the same batch, and the
material is a big part of that answer.

## Material Is The Base Contract

`gx.rendering.Material` owns the core texture and sampling state:

- `texture`
- `samplerState`
- `textureRepeat`
- `textureSmoothing`

It also exposes the compatibility checks the renderer cares about, such as:

- `canBatchWith(...)`
- `canShareBatchMaterialWith(...)`
- `supportsAutomaticTextureBatching()`
- `getReservedTextureSlotCount()`

That is why a material is more than "a place to store uniforms." It is a rendering policy object.

## Mesh Is Where Materials Attach

`Mesh` is the display type that owns geometry plus a material.

For a lot of projects, this means:

- plain `Image` and sprite work stays on the simpler display path
- `Mesh` is where you go when geometry or material control becomes explicit

The useful convenience methods are:

- `useShaderEffect(...)`
- `clearShaderEffect()`

Those make it easy to move a mesh onto the shader path without rebuilding all of its render state by
hand.

## ShaderMaterial

`ShaderMaterial` extends `Material` with:

- `effect`
- `uniforms`
- `textureInputs`

This is the right tool when you need programmable behavior on the material itself.

A key Graphaxe detail: compatible shader materials can still batch.

That means custom shading does not automatically equal one draw per mesh. Batching survives when
state stays compatible, especially:

- the same `programKey`
- the same sampler state
- the same uniform values
- the same extra texture inputs

## ShaderEffect

`ShaderEffect` is the source descriptor for a shader program.

Graphaxe treats GLSL as the single shader authoring language. The same `ShaderEffect` source is
used directly by GL/WebGL, while Vulkan receives a build-time SPIR-V artifact generated from that
same source when a GLSL-to-SPIR-V compiler is available.

For most projects, this means developers write one shader effect and let Graphaxe handle the active
renderer. Advanced Vulkan users can still provide precompiled SPIR-V explicitly with
`@:graphaxeVulkanFragment(...)`, `@:graphaxeVulkanVertex(...)`, `getVulkanShaderArtifact()`, or
`VulkanShaderRegistry`.

When Graphaxe needs to compile Vulkan shader artifacts during a build, it looks for
`@webgpu/glslang`, `GRAPHAXE_SHADER_COMPILER`, `GRAPHAXE_GLSLANG_VALIDATOR`,
`GRAPHAXE_GLSLC`, provisioned Graphaxe shader tools, Vulkan SDK tools, or a system
`glslangValidator`/`glslc`. Runtime users do not need those tools when the game ships with
generated or precompiled artifacts.

Use `haxelib run graphaxe setup vulkan` to provision Graphaxe's local Vulkan shader compiler for a
checkout.

Release/CI builds can require this step with `-Dgraphaxe_require_vulkan_shaders` or
`GRAPHAXE_REQUIRE_VULKAN_SHADERS=1`, which turns a missing compiler or failed generated artifact
into a compile-time error.

The most important property is:

- `programKey`

Keep `programKey` stable for one logical shader. Vary behavior through uniforms whenever possible.

That helps with:

- compiled-program reuse
- batch compatibility
- clearer reasoning about shader identity

## SDFMaterial

`SDFMaterial` is the signed-distance-field material path for text and art that wants effects like:

- basic edge rendering
- outlines
- glow
- shadow

This is often a better choice than a post-process filter when the effect belongs to the glyph or
shape itself rather than to the whole rendered subtree.

One especially important detail from the current implementation: SDF batching depends on compatible
render scale as well as compatible material state. That is worth remembering if you are mixing SDF
content across different effective scales.

## Filters Live On Display Objects

Filters are attached through `DisplayObject.filter`.

The base type is `FragmentFilter`, and this is the right tool when the effect belongs to the
rendered result of a display object or subtree rather than to the underlying geometry.

Good filter cases:

- blur
- glow
- color adjustment
- composite-style post effects

Filters use offscreen work. That does not mean "do not use them." It just means treat them as a
real rendering cost, not a cosmetic freebie.

### Texture Coordinates In A Filter Shader

A filter shader sees a top-left texture origin, as OpenFL's filters do. `v_texCoord` is `(0, 0)` at
the top-left of the filtered content and `(1, 1)` at its bottom-right, and
`texture2D(u_texture, v_texCoord)` reads the pixel under the fragment. A coordinate worked out from
`v_texCoord` therefore points the way it does on screen: a positive y offset reads further down, and
a world position computed as `topLeft + v_texCoord * size` matches the view. Write the shader as you
would for an image; do not flip `y`.

This holds on the direct path, for every pass of a `FilterChain` or a multi-pass filter, and for
texture inputs that are images or another filter's output. Graphaxe draws the content into the
filter's capture upside down so the texture holds it top row first, and each pass writes its output
in the row order of its input. The runtime's own antialiasing over the whole scene is the one place
that starts from a texture stored bottom row first; its passes keep that order among themselves.

## Backdrop Filters: Frosted Glass

`DisplayObject.backdropFilter` filters what lies behind an object, as CSS `backdrop-filter` does. Before the object
draws, the part of the target already drawn under its bounds is copied (never more than the target), run through the
filter and drawn back under the object's own content, inside its mask and clip rectangle. `BackdropBlurFilter` makes
frosted glass:

```haxe
var drawer = new Sprite();
drawer.backdropFilter = new BackdropBlurFilter(24, 0xFFFFFF, 0.15, 1.2, 16); // blur px, tint, tint alpha, saturation, corner radius
```

- `blur` is the blur's standard deviation in pixels, as CSS `blur()` takes it. It runs at `resolution` of the target's
  size, half by default, which glass hides.
- `tint`, `tintAlpha`, `saturation` and `cornerRadius` are applied as the result is drawn and cost no extra pass. The
  tint shows even where nothing was drawn behind, as a background colour would; for another shape than a rounded
  rectangle, give the object a `mask`.
- Any `FragmentFilter` works as a backdrop filter, at full resolution.
- Inside a filtered or source-cached ancestor, the backdrop is what that ancestor has drawn so far, much as a CSS
  backdrop root. A source cache keeps the glass it drew until something in it changes.
- Unset, it costs nothing. Set, it is a copy, a downscale, the blur's passes and one draw, on textures kept from frame
  to frame: a 480x720 panel over a 1280x720 scene adds 11 draws and about 0.13 ms on a desktop GPU.

## FilterChain

`FilterChain` lets you run several filters in sequence.

Use it when the effect genuinely needs multiple passes and multiple stages.

Do not reach for a chain just because it sounds flexible. If one filter or one material can do the
job, that simpler route will usually be easier to maintain and easier to batch around.

## BlurFilter

`BlurFilter` is a good example of Graphaxe being honest about cost. The implementation can use a
direct pass in simpler cases and fall back to heavier multi-pass work when the blur mode needs it.

That is a healthy design principle to keep in mind for your own features too: prefer the simplest
path that achieves the look.

## Practical Strategy

Keep a plain `Material` when:

- you only need ordinary textured rendering
- you want the simplest, most batch-friendly path

Use `ShaderMaterial` when:

- the effect belongs to the material or geometry itself
- you need custom uniforms or extra texture inputs

Use `SDFMaterial` when:

- the content is SDF text or art
- the look belongs to the source, not to the whole subtree

Use filters when:

- the effect belongs to the rendered display result
- post-style processing is the clearest mental model

## Tips

- Start with a plain material and move up only when the visual requirement is real.
- Keep shader state stable when you want batching to survive.
- Prefer one-pass solutions before reaching for filter chains.
- Remember that filters affect offscreen pass count, not just visual style.
- If a screen owns a filter instance outright, dispose it explicitly when the screen dies because
  disposing the display object only detaches the filter.
