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

An effect is one GLSL function. It is given the texture's color, already sampled, and the vertex's, and
gives back what is drawn:

```haxe
class PulseEffect extends ShaderEffect
{
	public function new()
	{
		super("mygame.PulseEffect");
	}

	public override function getFragmentSource():String
	{
		return "
uniform float u_time;

vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	float glow = 0.75 + 0.25 * sin(u_time * 4.0);
	return vec4(sampledColor.rgb * glow, sampledColor.a) * vertexColor;
}";
	}
}

var material = image.useShaderEffect(new PulseEffect());
material.setUniform1("u_time", time); // also setUniform2, setUniform4, setMatrix4, setTextureInput
```

Declare the uniforms you use, and set them on the material. Both colors have their alpha multiplied in, so
scale `rgb` freely and leave `a` alone unless the effect should fade.

## SDFMaterial

`SDFMaterial` is the signed-distance-field material path for text and art that wants effects like:

- basic edge rendering: `setupBasic()`
- outlines: `setupOutline(width, color, alpha)`
- glow: `setupGlow(blur, color, alpha)`
- shadow: `setupDropShadow(blur, offsetX, offsetY, color, alpha)`

This is often a better choice than a post-process filter when the effect belongs to the glyph or
shape itself rather than to the whole rendered subtree.

One important detail: SDF batching depends on compatible render scale as well as compatible material
state. That is worth remembering if you are mixing SDF content across different effective scales.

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

These come with Graphaxe:

```haxe
title.filter = new GlowFilter(0x5DE2E7, 0.8, 2, 2);                       // color, alpha, blurX, blurY
card.filter = new DropShadowFilter(6, Math.PI / 2, 0x000000, 0.4, 2);     // distance, angle, color, alpha, blur
photo.filter = ColorMatrixFilter.grayscale();
stage.filter = new BloomFilter(0.6, 0.2, 1.2, 6);                         // threshold, knee, intensity, blur
stage.filter = new ColorGradeFilter(Texture.fromFile("grade.png"), 32);   // a strip of 32 slices of 32 x 32
```

There are also [`BlurFilter`](#blurfilter), `CompositeFilter`, and `FXAAFilter` and `SMAAFilter` for the edges
of one object.

### A Filter Of Your Own

Extend `FragmentFilter`, and give it a shader and its uniforms:

```haxe
class FadeToGrey extends FragmentFilter
{
	private var amount = new FilterUniform("u_amount", FilterUniformType.FLOAT1, [0.0]);
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		uniforms = [amount];
	}

	public function setAmount(value:Float):Void
	{
		amount.values[0] = value;
		setRequiresRedraw();
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return uniforms;
	}

	public override function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform float u_amount;
void main() {
	vec4 color = texture2D(u_texture, v_texCoord);
	color.rgb = mix(color.rgb * color.a, color.rgb, u_texturePma);
	float grey = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	gl_FragColor = vec4(mix(color.rgb, vec3(grey), u_amount), color.a) * v_color;
}";
	}
}
```

`u_texture` is what the object drew. `u_texturePma` is 1 where its alpha is already multiplied into its colors,
which is what a filter has to give back, so the `mix` line is the one to copy. Call `setRequiresRedraw()` when a
uniform changes, or the old picture may stay.

On Vulkan the same shader is compiled as the application is built. For that it must be returned as one string, use
only `v_texCoord` and `v_color` as varyings, and only `float`, `vec2`, `vec4`, `mat4` and `sampler2D` uniforms.
Without a compiled program the filter does nothing there.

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

`blurX` and `blurY` are Graphaxe blur units, not pixels. Convert from pixels:

```haxe
var css = BlurFilter.blurForSigma(8);        // CSS blur(8px)
var flash = BlurFilter.blurForOpenFL(8, 2);  // an OpenFL or Flash blur of 8 at quality 2
photo.filter = new BlurFilter(css, css);
```

It blurs across and then down, with more passes the larger the blur. `FilterSettings.useMultiPass = false`
makes the blur of `BlurFilter`, `GlowFilter` and `DropShadowFilter` one cheaper, rougher pass.

## Blend Modes

`blendMode` says how an object's colors go together with what is behind it. The common ones are done by the
graphics card as it draws, and cost no more than [a batch of their own](./batching.md#what-usually-breaks-a-batch):
`NORMAL`, `ADD`, `MULTIPLY`, `SCREEN`, `ERASE`, `MASK`, `BELOW`, `SUBTRACT`, `LIGHTEN`, `DARKEN` and `NONE`.

`OVERLAY`, `HARDLIGHT`, `SOFTLIGHT`, `DIFFERENCE`, `EXCLUSION`, `INVERT`, `COLOR_DODGE` and `COLOR_BURN` have to read
what is behind the object first. Each object with one costs extra passes, as a filter does.
`BlendMode.requiresBackdrop(mode)` tells which kind a mode is.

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
