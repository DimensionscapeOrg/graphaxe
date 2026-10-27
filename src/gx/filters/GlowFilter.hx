package gx.filters;
import gx.display.BlendMode;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Outer glow filter built from blur and composite passes.
 */
class GlowFilter extends FragmentFilter
{
	/** Glow alpha multiplier. */
	public var alpha:Float;
	/** Horizontal blur strength. */
	public var blurX:Float;
	/** Vertical blur strength. */
	public var blurY:Float;
	/** Glow color. */
	public var color:Int;
	/** Quality divisor used by the blur stage. */
	public var quality:Float;
	/** Additional glow intensity multiplier. */
	public var strength:Float;

	private var blurFilter:BlurFilter;
	private var compositePass:GlowCompositePassFilter;
	private var singlePass:SinglePassGlowFilter;

	/**
	 * Creates a new glow filter.
	 */
	public function new(color:Int = 0x5DE2E7, alpha:Float = 0.8, blurX:Float = 2.0, blurY:Float = 2.0, strength:Float = 1.0)
	{
		super();
		this.color = color;
		this.alpha = alpha;
		this.blurX = blurX;
		this.blurY = blurY;
		this.quality = 1.0;
		this.strength = strength;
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
			return singlePass.process(context, runtime, input, width, height);
		}

		blurFilter.blurX = blurX;
		blurFilter.blurY = blurY;
		blurFilter.quality = quality;

		compositePass.baseTexture = input;
		compositePass.color = color;
		compositePass.alpha = alpha;
		compositePass.strength = strength;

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
			new FilterUniform("u_glowStrength", FilterUniformType.FLOAT1, [strength])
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
	float finalGlowAlpha = clamp(glowAmount * u_glowColor.a * u_glowStrength, 0.0, 1.0);
	finalGlowAlpha *= (1.0 - base.a);
	vec4 glow = vec4(u_glowColor.rgb * finalGlowAlpha, finalGlowAlpha);
	gl_FragColor = clamp((base + glow) * v_color, 0.0, 1.0);
}";
	}
}

private class GlowCompositePassFilter extends FragmentFilter
{
	public var alpha:Float = 1.0;
	public var baseTexture:Texture;
	public var color:Int = 0xFFFFFF;
	public var strength:Float = 1.0;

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
			new FilterUniform("u_glowStrength", FilterUniformType.FLOAT1, [strength])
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

vec4 sampleColor(sampler2D sampler, vec2 uv, float texturePma) {
	vec4 sample = texture2D(sampler, uv);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, texturePma);
	return sample;
}

void main() {
	vec4 glowSample = sampleColor(u_texture, v_texCoord, u_texturePma);
	vec4 baseSample = sampleColor(u_baseTexture, v_texCoord, u_baseTexturePma);
	float glowAlphaValue = clamp(glowSample.a * u_glowColor.a * u_glowStrength, 0.0, 1.0);
	vec4 glow = vec4(u_glowColor.rgb * glowAlphaValue, glowAlphaValue);
	gl_FragColor = clamp((baseSample + glow * (1.0 - baseSample.a)) * v_color, 0.0, 1.0);
}";
	}
}
