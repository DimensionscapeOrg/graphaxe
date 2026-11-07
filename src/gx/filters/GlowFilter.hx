package gx.filters;
import gx.display.BlendMode;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Glow filter built from blur and composite passes: an outer glow by default, or an inner one, optionally knocking
 * the object itself out, as OpenFL's (and Flash's) `GlowFilter` does.
 *
 * The glow's opacity at a pixel is the blurred coverage of the object times `strength`, clamped to 1, times
 * `alpha`: a large `strength` turns the soft glow into a solid outline as wide as the blur, and `alpha` caps it.
 * `blurX` and `blurY` are in Graphaxe's blur units (see `BlurFilter`); `BlurFilter.blurForOpenFL` converts OpenFL's
 * pixel sizes. To port `new openfl.filters.GlowFilter(color, alpha, blurX, blurY, strength, quality, inner, knockout)`:
 *
 * ```haxe
 * new GlowFilter(color, alpha, BlurFilter.blurForOpenFL(blurX, quality), BlurFilter.blurForOpenFL(blurY, quality), strength, inner, knockout);
 * ```
 *
 * OpenFL applies `strength` only on the GPU: a `TextField` drawn into a bitmap (as `FlxText` does on native) gets its
 * glow on the CPU, which ignores it, so pass `strength` 1 to match those.
 *
 * Every setting is a uniform, so animating one compiles nothing. A glow over content that rarely changes (a label)
 * can be kept from running every frame by putting it in a container with `cacheMode = CacheMode.SOURCE`.
 */
class GlowFilter extends FragmentFilter
{
	/** The glow's opacity at full coverage: it never exceeds this, whatever `strength` is. */
	public var alpha:Float;
	/** Horizontal blur strength. */
	public var blurX:Float;
	/** Vertical blur strength. */
	public var blurY:Float;
	/** Glow color. */
	public var color:Int;
	/** Quality divisor used by the blur stage. */
	public var quality:Float;
	/** Multiplies the blurred coverage before it is clamped to 1: above 1 the glow grows more solid. */
	public var strength:Float;
	/** Glows inward from the object's edges, over the object, instead of outward behind it. */
	public var inner:Bool;
	/** Draws only the glow: the object itself is left out. */
	public var knockout:Bool;

	private var blurFilter:BlurFilter;
	private var compositePass:GlowCompositePassFilter;
	private var singlePass:SinglePassGlowFilter;

	/**
	 * Creates a new glow filter.
	 */
	public function new(color:Int = 0x5DE2E7, alpha:Float = 0.8, blurX:Float = 2.0, blurY:Float = 2.0, strength:Float = 1.0, inner:Bool = false,
			knockout:Bool = false)
	{
		super();
		this.color = color;
		this.alpha = alpha;
		this.blurX = blurX;
		this.blurY = blurY;
		this.quality = 1.0;
		this.strength = strength;
		this.inner = inner;
		this.knockout = knockout;
		blurFilter = new BlurFilter(blurX, blurY);
		compositePass = new GlowCompositePassFilter();
		singlePass = new SinglePassGlowFilter();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		blurFilter.dispose();
		compositePass.dispose();
		singlePass.dispose();
		super.dispose();
	}

	/** @inheritDoc */
	public override function getPaddingLeft():Float
	{
		return getPaddingLeftForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingLeftForScale(scaleFactor:Float):Float
	{
		return blurX > 0.0 ? ((blurX * scaleFactor) * 3.0 + 2.0) / quality : 0.0;
	}

	/** @inheritDoc */
	public override function getPaddingRight():Float
	{
		return getPaddingLeft();
	}

	/** @inheritDoc */
	public override function getPaddingTop():Float
	{
		return getPaddingTopForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingTopForScale(scaleFactor:Float):Float
	{
		return blurY > 0.0 ? ((blurY * scaleFactor) * 3.0 + 2.0) / quality : 0.0;
	}

	/** @inheritDoc */
	public override function getPaddingBottom():Float
	{
		return getPaddingTop();
	}

	/** @inheritDoc */
	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		if (!FilterSettings.useMultiPass) return singlePass.getShaderVariants();
		blurFilter.blurX = blurX;
		blurFilter.blurY = blurY;
		return blurFilter.getShaderVariants().concat([gx.rendering.UiShaderVariant.filterPass(compositePass, 2)]);
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		var scaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		if (!FilterSettings.useMultiPass)
		{
			singlePass.color = color;
			singlePass.alpha = alpha;
			singlePass.blurX = blurX;
			singlePass.blurY = blurY;
			singlePass.quality = quality;
			singlePass.scaleFactor = scaleFactor;
			singlePass.strength = strength;
			singlePass.inner = inner;
			singlePass.knockout = knockout;
			return singlePass.process(context, runtime, input, width, height);
		}

		blurFilter.blurX = blurX;
		blurFilter.blurY = blurY;
		blurFilter.quality = quality;

		compositePass.baseTexture = input;
		compositePass.color = color;
		compositePass.alpha = alpha;
		compositePass.strength = strength;
		compositePass.inner = inner;
		compositePass.knockout = knockout;

		var blurred = blurFilter.process(context, runtime, input, width, height);
		var result = compositePass.process(context, runtime, blurred, width, height);

		if (blurred != input)
		{
			blurFilter.releaseCacheTexture(blurred);
		}

		return result;
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		if (FilterSettings.useMultiPass)
		{
			return null;
		}

		var scaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		singlePass.color = color;
		singlePass.alpha = alpha;
		singlePass.blurX = blurX;
		singlePass.blurY = blurY;
		singlePass.quality = quality;
		singlePass.scaleFactor = scaleFactor;
		singlePass.strength = strength;
		singlePass.inner = inner;
		singlePass.knockout = knockout;
		singlePass.setPassSize(width, height);
		return singlePass;
	}

	/** @inheritDoc */
	public override function releaseCacheTexture(?texture:Texture):Void
	{
		super.releaseCacheTexture(texture);
		blurFilter.releaseCacheTexture(texture);
		compositePass.releaseCacheTexture(texture);
		singlePass.releaseCacheTexture(texture);
	}
}

private class SinglePassGlowFilter extends FragmentFilter
{
	public var alpha:Float = 1.0;
	public var blurX:Float = 0.0;
	public var blurY:Float = 0.0;
	public var color:Int = 0xFFFFFF;
	public var quality:Float = 1.0;
	public var scaleFactor:Float = 1.0;
	public var strength:Float = 1.0;
	public var inner:Bool = false;
	public var knockout:Bool = false;

	public function new()
	{
		super();
	}

	// Every setting arrives as a uniform, so one program serves every glow; animating one does not compile another.
	public override function getUniforms():Array<FilterUniform>
	{
		var divisor = quality > 0.0 ? quality : 1.0;
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [
				(blurX * scaleFactor) / (getCacheWidth() * divisor),
				(blurY * scaleFactor) / (getCacheHeight() * divisor)
			]),
			new FilterUniform("u_glowColor", FilterUniformType.FLOAT4, [
				((color >> 16) & 0xFF) / 255.0,
				((color >> 8) & 0xFF) / 255.0,
				(color & 0xFF) / 255.0,
				alpha
			]),
			new FilterUniform("u_glowStrength", FilterUniformType.FLOAT1, [strength]),
			new FilterUniform("u_glowMode", FilterUniformType.FLOAT2, [inner ? 1.0 : 0.0, knockout ? 1.0 : 0.0])
		];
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
uniform vec2 u_texelStep;
uniform vec4 u_glowColor;
uniform float u_glowStrength;
uniform vec2 u_glowMode;
" + GlowShaderChunks.COMBINE + "

vec4 sampleColor(vec2 uv) {
	vec4 sample = texture2D(u_texture, uv);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, u_texturePma);
	return sample;
}

void main() {
	vec2 texel = u_texelStep;
	vec4 base = sampleColor(v_texCoord);
	// One 1D Gaussian (0.227027, 0.316216, 0.070270) spread over both axes: the side taps get half weight each,
	// so the kernel sums to 1.
	float glowAmount = base.a * 0.227027;
	glowAmount += sampleColor(v_texCoord + vec2(texel.x * 1.384615, 0.0)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord - vec2(texel.x * 1.384615, 0.0)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord + vec2(0.0, texel.y * 1.384615)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord - vec2(0.0, texel.y * 1.384615)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord + vec2(texel.x * 3.230769, 0.0)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord - vec2(texel.x * 3.230769, 0.0)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord + vec2(0.0, texel.y * 3.230769)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord - vec2(0.0, texel.y * 3.230769)).a * 0.035135;
	gl_FragColor = clamp(combineGlow(base, glowAmount) * v_color, 0.0, 1.0);
}";
	}
}

private class GlowCompositePassFilter extends FragmentFilter
{
	public var alpha:Float = 1.0;
	public var baseTexture:Texture;
	public var color:Int = 0xFFFFFF;
	public var strength:Float = 1.0;
	public var inner:Bool = false;
	public var knockout:Bool = false;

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
		return [
			new FilterUniform("u_glowColor", FilterUniformType.FLOAT4, [
				((color >> 16) & 0xFF) / 255.0,
				((color >> 8) & 0xFF) / 255.0,
				(color & 0xFF) / 255.0,
				alpha
			]),
			new FilterUniform("u_glowStrength", FilterUniformType.FLOAT1, [strength]),
			new FilterUniform("u_glowMode", FilterUniformType.FLOAT2, [inner ? 1.0 : 0.0, knockout ? 1.0 : 0.0])
		];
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
uniform vec4 u_glowColor;
uniform float u_glowStrength;
uniform vec2 u_glowMode;
" + GlowShaderChunks.COMBINE + "

vec4 sampleColor(sampler2D sampler, vec2 uv, float texturePma) {
	vec4 sample = texture2D(sampler, uv);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, texturePma);
	return sample;
}

void main() {
	vec4 glowSample = sampleColor(u_texture, v_texCoord, u_texturePma);
	vec4 baseSample = sampleColor(u_baseTexture, v_texCoord, u_baseTexturePma);
	gl_FragColor = clamp(combineGlow(baseSample, glowSample.a) * v_color, 0.0, 1.0);
}";
	}
}

/** The glow from the blurred coverage, behind or over the (premultiplied) object, as OpenFL's combine shaders do. */
private class GlowShaderChunks
{
	public static inline var COMBINE:String = "
vec4 combineGlow(vec4 base, float coverage) {
	// An inner glow spreads inward from outside the object: the blur of the uncovered area
	float spread = mix(coverage, 1.0 - coverage, u_glowMode.x);
	float glowAlpha = clamp(spread * u_glowStrength, 0.0, 1.0) * u_glowColor.a;
	vec4 glow = vec4(u_glowColor.rgb * glowAlpha, glowAlpha);
	vec4 outer = mix(base + glow * (1.0 - base.a), glow * (1.0 - base.a), u_glowMode.y);
	vec4 inner = mix(vec4(base.rgb * (1.0 - glowAlpha) + glow.rgb * base.a, base.a), glow * base.a, u_glowMode.y);
	return mix(outer, inner, u_glowMode.x);
}
";
}
