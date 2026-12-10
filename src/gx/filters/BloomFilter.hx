package gx.filters;

import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Bloom: the bright parts of the picture bleed soft light into what's around them, as neon, lamps and stage lights do
 * in a camera at night. Three passes: the parts brighter than `threshold` are picked out (fading in over `knee`, so
 * there's no hard edge), at `1 / downsample` of the size; they're blurred by `blur` (Graphaxe blur units, see
 * `BlurFilter`, measured at that smaller size, so the glow spreads `downsample` times as far for the same work); and
 * the glow is added over the original, times `intensity`.
 *
 * Over a whole scene (a stage's root) it runs every frame, as anything that moves under it must; over content that
 * rarely changes, put it in a container with `cacheMode = CacheMode.SOURCE` and it runs once.
 *
 * ```haxe
 * stage.filter = new BloomFilter(0.6, 0.2, 1.2, 6);
 * ```
 */
class BloomFilter extends FragmentFilter
{
	/** How bright (0 to 1, by luminance) a pixel must be to glow. */
	public var threshold:Float;
	/** How far either side of `threshold` the glow fades in. */
	public var knee:Float;
	/** How strongly the glow is added. */
	public var intensity:Float;
	/** How far the glow spreads, in Graphaxe blur units at the downsampled size. */
	public var blur:Float;
	/** The glow's resolution divisor: 2 picks out and blurs the bright parts at half size each way. */
	public var downsample:Int;

	private var brightPass:BloomBrightPass;
	private var blurFilter:BlurFilter;
	private var compositePass:BloomCompositePass;

	/** A bloom of what's brighter than `threshold`, fading in over `knee`, added at `intensity`, spread by `blur`. */
	public function new(threshold:Float = 0.7, knee:Float = 0.2, intensity:Float = 1.0, blur:Float = 4.0, downsample:Int = 2)
	{
		super();
		this.threshold = threshold;
		this.knee = knee;
		this.intensity = intensity;
		this.blur = blur;
		this.downsample = downsample;
		brightPass = new BloomBrightPass();
		blurFilter = new BlurFilter(blur, blur);
		compositePass = new BloomCompositePass();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		brightPass.dispose();
		blurFilter.dispose();
		compositePass.dispose();
		super.dispose();
	}

	/** @inheritDoc */
	public override function getPaddingLeftForScale(scaleFactor:Float):Float
	{
		return blur > 0.0 ? ((blur * scaleFactor) * 3.0 + 2.0) * Math.max(1, downsample) : 0.0;
	}

	/** @inheritDoc */
	public override function getPaddingLeft():Float
	{
		return getPaddingLeftForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingRight():Float
	{
		return getPaddingLeft();
	}

	/** @inheritDoc */
	public override function getPaddingTop():Float
	{
		return getPaddingLeft();
	}

	/** @inheritDoc */
	public override function getPaddingTopForScale(scaleFactor:Float):Float
	{
		return getPaddingLeftForScale(scaleFactor);
	}

	/** @inheritDoc */
	public override function getPaddingBottom():Float
	{
		return getPaddingLeft();
	}

	/** @inheritDoc */
	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		blurFilter.blurX = blurFilter.blurY = blur;
		return [gx.rendering.UiShaderVariant.filterPass(brightPass, 1)].concat(blurFilter.getShaderVariants())
			.concat([gx.rendering.UiShaderVariant.filterPass(compositePass, 2)]);
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		if (intensity <= 0.0)
		{
			return input;
		}
		var divisor = downsample < 1 ? 1 : downsample;
		var smallWidth = Std.int(Math.max(1, Math.ceil(width / divisor)));
		var smallHeight = Std.int(Math.max(1, Math.ceil(height / divisor)));

		// The bright parts, at the smaller size (the pass samples the input smoothly as it shrinks it)
		brightPass.threshold = threshold;
		brightPass.knee = knee;
		var bright = brightPass.process(context, runtime, input, smallWidth, smallHeight);

		blurFilter.blurX = blurFilter.blurY = blur;
		var glow = blurFilter.processWithMode(context, runtime, bright, smallWidth, smallHeight, true);
		if (glow != bright)
		{
			brightPass.releaseCacheTexture(bright);
		}

		compositePass.baseTexture = input;
		compositePass.intensity = intensity;
		var result = compositePass.process(context, runtime, glow, width, height);
		if (glow != bright)
		{
			blurFilter.releaseCacheTexture(glow);
		}
		else
		{
			brightPass.releaseCacheTexture(bright);
		}
		return result;
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		// Three passes at two sizes: never one direct pass
		return null;
	}

	/** @inheritDoc */
	public override function releaseCacheTexture(?texture:Texture):Void
	{
		super.releaseCacheTexture(texture);
		brightPass.releaseCacheTexture(texture);
		blurFilter.releaseCacheTexture(texture);
		compositePass.releaseCacheTexture(texture);
	}
}

/** The parts brighter than the threshold, premultiplied, fading in over the knee. */
@:graphaxeVulkanFragment("gx/_internal/lime/rendering/vulkan/shaders/filter_bloom_bright.frag.spv.b64")
private class BloomBrightPass extends FragmentFilter
{
	public var threshold:Float = 0.7;
	public var knee:Float = 0.2;

	public function new()
	{
		super();
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return [new FilterUniform("u_threshold", FilterUniformType.FLOAT2, [threshold, Math.max(0.0001, knee)])];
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
uniform vec2 u_threshold;
void main() {
	vec4 texColor = texture2D(u_texture, v_texCoord);
	vec3 premultiplied = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
	// By the brightest channel, so saturated neon (pure pink, pure cyan) glows as white light does
	float level = max(premultiplied.r, max(premultiplied.g, premultiplied.b));
	float weight = smoothstep(u_threshold.x - u_threshold.y, u_threshold.x + u_threshold.y, level);
	gl_FragColor = vec4(premultiplied * weight, texColor.a * weight) * v_color;
}";
	}
}

/** The original with the blurred glow added over it. */
@:graphaxeVulkanFragment("gx/_internal/lime/rendering/vulkan/shaders/filter_bloom_composite.frag.spv.b64")
private class BloomCompositePass extends FragmentFilter
{
	public var baseTexture:Texture;
	public var intensity:Float = 1.0;

	public function new()
	{
		super();
	}

	public override function getTextureInputs():Array<FilterTextureInput>
	{
		return baseTexture != null ? [new FilterTextureInput("u_baseTexture", baseTexture, "u_baseTexturePma")] : [];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return [new FilterUniform("u_intensity", FilterUniformType.FLOAT1, [intensity])];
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
uniform sampler2D u_baseTexture;
uniform float u_baseTexturePma;
uniform float u_intensity;
void main() {
	vec4 glow = texture2D(u_texture, v_texCoord);
	glow.rgb = mix(glow.rgb * glow.a, glow.rgb, u_texturePma);
	vec4 base = texture2D(u_baseTexture, v_texCoord);
	base.rgb = mix(base.rgb * base.a, base.rgb, u_baseTexturePma);
	// Light adds: over the picture, and where the picture is clear, the glow alone (its own coverage)
	vec3 rgb = base.rgb + glow.rgb * u_intensity;
	float alpha = clamp(base.a + glow.a * u_intensity * (1.0 - base.a), 0.0, 1.0);
	gl_FragColor = clamp(vec4(rgb, alpha), 0.0, 1.0) * v_color;
}";
	}
}
