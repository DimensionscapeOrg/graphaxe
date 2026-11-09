package gx.filters;
import gx.filters._internal.BlurPassParameters;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import gx.textures.Texture;

/**
 * Gaussian-style blur filter with optional single-pass and multi-pass paths.
 *
 * `blurX` and `blurY` are Graphaxe blur units, not pixels: up to 1 a unit is a Gaussian of 2 px standard deviation per
 * unit, and larger values add passes that each spread about half as far as the one before. OpenFL's and Flash's
 * filters take a blur size in pixels and a quality instead; `blurForOpenFL` converts one to the other.
 */
class BlurFilter extends FragmentFilter
{
	/** Horizontal blur strength. */
	public var blurX:Float;
	/** Vertical blur strength. */
	public var blurY:Float;
	/** Quality divisor used to spread the blur samples. */
	public var quality:Float;

	private var horizontalPass:BlurPassFilter;
	private var singlePass:SinglePassBlurFilter;
	private var verticalPass:BlurPassFilter;

	/**
	 * Creates a new blur filter.
	 */
	public function new(blurX:Float = 2.0, blurY:Float = 2.0)
	{
		super();
		this.blurX = blurX < 0.0 ? -blurX : blurX;
		this.blurY = blurY < 0.0 ? -blurY : blurY;
		this.quality = 1.0;
		horizontalPass = new BlurPassFilter(true);
		singlePass = new SinglePassBlurFilter();
		verticalPass = new BlurPassFilter(false);
	}

	/**
	 * The Graphaxe blur amount that spreads as far as OpenFL's (and Flash's) `blurX` or `blurY` of `pixels` at
	 * `quality` (1 low, 2 medium, 3 high) does where OpenFL draws filters on the CPU, which is how a `TextField` drawn
	 * into a bitmap gets them: `quality` rounds of a stack blur of radius `round(pixels) / 2`. Matched by variance;
	 * at 5 px, medium quality, the edge of a glow is within a few hundredths of OpenFL's at every pixel.
	 */
	public static function blurForOpenFL(pixels:Float, quality:Int = 1):Float
	{
		var radius = Std.int(Math.round(Math.abs(pixels))) >> 1;
		var rounds = quality < 1 ? 1 : (quality > 3 ? 3 : quality);
		// A stack blur of radius r is a tent of variance r(r + 2) / 6; each round adds one
		return blurForVariance(rounds * radius * (radius + 2) / 6.0);
	}

	/**
	 * The Graphaxe blur amount whose spread has a standard deviation of `pixels`, as CSS's `blur(<pixels>px)` and
	 * `backdrop-filter` have.
	 */
	public static function blurForSigma(pixels:Float):Float
	{
		return blurForVariance(pixels * pixels);
	}

	private static function blurForVariance(target:Float):Float
	{
		if (target <= 0.0) return 0.0;
		var low = 0.0, high = 64.0;
		for (_ in 0...48)
		{
			var middle = (low + high) * 0.5;
			if (passVariance(middle) < target) low = middle;
			else high = middle;
		}
		return (low + high) * 0.5;
	}

	/** The variance, in square pixels, of the passes `processDirection` runs for `amount`: one per halving above 1, then a Gaussian of 2 px per unit. */
	private static function passVariance(amount:Float):Float
	{
		// Above 1 a pass has fixed weights at offsets 1.3 and 2.3 times its strength (see `computeParameters`)
		if (amount <= 1.0) return 4.0 * amount * amount;
		return 2.0 * (0.23529 * 1.69 + 0.11765 * 5.29) * amount * amount + passVariance(amount * 0.5);
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		horizontalPass.dispose();
		singlePass.dispose();
		verticalPass.dispose();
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
		// Both axes share identical sources. Repeated passes need no extra programs.
		return blurX > 0.0 || blurY > 0.0 ? horizontalPass.getShaderVariants() : [];
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		return processWithMode(context, runtime, input, width, height, FilterSettings.useMultiPass);
	}

	/**
	 * Processes the filter using either the single-pass or multi-pass implementation explicitly.
	 */
	public function processWithMode(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int, useMultiPass:Bool):Texture
	{
		var scaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		if (!useMultiPass)
		{
			singlePass.blurX = blurX;
			singlePass.blurY = blurY;
			singlePass.quality = quality;
			singlePass.scaleFactor = scaleFactor;
			return singlePass.process(context, runtime, input, width, height);
		}

		if (blurX <= 0.0 && blurY <= 0.0)
		{
			return input;
		}

		var current:Texture = input;
		if (blurX > 0.0)
		{
			current = processDirection(context, runtime, current, width, height, horizontalPass, blurX * scaleFactor, input);
		}

		if (blurY > 0.0)
		{
			current = processDirection(context, runtime, current, width, height, verticalPass, blurY * scaleFactor, input);
		}

		return current;
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		if (FilterSettings.useMultiPass)
		{
			return null;
		}

		var scaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		singlePass.blurX = blurX;
		singlePass.blurY = blurY;
		singlePass.quality = quality;
		singlePass.scaleFactor = scaleFactor;
		singlePass.setPassSize(width, height);
		return singlePass;
	}

	/** @inheritDoc */
	public override function releaseCacheTexture(?texture:Texture):Void
	{
		super.releaseCacheTexture(texture);
		singlePass.releaseCacheTexture(texture);
	}

	private function processDirection(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int, pass:BlurPassFilter, amount:Float,
			originalInput:Texture):Texture
	{
		var current = input;
		var strength = amount;

		while (strength > 0.0)
		{
			pass.strength = strength;
			pass.quality = quality;
			var output = getCacheTexture(runtime, width, height);
			runPass(context, output, current, width, height, pass);

			if (current != originalInput)
			{
				releaseCacheTexture(current);
			}

			current = output;
			if (strength <= 1.0) break;
			strength *= 0.5;
		}

		return current;
	}
}

private class SinglePassBlurFilter extends FragmentFilter
{
	public var blurX:Float = 0.0;
	public var blurY:Float = 0.0;
	public var quality:Float = 1.0;
	public var scaleFactor:Float = 1.0;

	public function new()
	{
		super();
	}

	// The blur step arrives as a uniform, so one program serves every blur size.
	public override function getUniforms():Array<FilterUniform>
	{
		var divisor = quality > 0.0 ? quality : 1.0;
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [
				(blurX * scaleFactor) / (getCacheWidth() * divisor),
				(blurY * scaleFactor) / (getCacheHeight() * divisor)
			])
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

vec4 sampleColor(vec2 uv) {
	vec4 sample = texture2D(u_texture, uv);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, u_texturePma);
	return sample;
}

void main() {
	vec2 texel = u_texelStep;
	// One 1D Gaussian (0.227027, 0.316216, 0.070270) spread over both axes: the side taps get half weight each,
	// so the kernel sums to 1.
	vec4 color = sampleColor(v_texCoord) * 0.227027;
	color += sampleColor(v_texCoord + vec2(texel.x * 1.384615, 0.0)) * 0.158108;
	color += sampleColor(v_texCoord - vec2(texel.x * 1.384615, 0.0)) * 0.158108;
	color += sampleColor(v_texCoord + vec2(0.0, texel.y * 1.384615)) * 0.158108;
	color += sampleColor(v_texCoord - vec2(0.0, texel.y * 1.384615)) * 0.158108;
	color += sampleColor(v_texCoord + vec2(texel.x * 3.230769, 0.0)) * 0.035135;
	color += sampleColor(v_texCoord - vec2(texel.x * 3.230769, 0.0)) * 0.035135;
	color += sampleColor(v_texCoord + vec2(0.0, texel.y * 3.230769)) * 0.035135;
	color += sampleColor(v_texCoord - vec2(0.0, texel.y * 3.230769)) * 0.035135;
	gl_FragColor = clamp(color * v_color, 0.0, 1.0);
}";
	}
}

private class BlurPassFilter extends FragmentFilter
{
	public var horizontal:Bool;
	public var quality:Float = 1.0;
	public var strength:Float = 1.0;

	private var parameters:BlurPassParameters;

	public function new(horizontal:Bool)
	{
		super();
		this.horizontal = horizontal;
		parameters = new BlurPassParameters();
	}

	public override function getUniforms():Array<FilterUniform>
	{
		var parameters = computeParameters();
		return [
			new FilterUniform("u_offset1", FilterUniformType.FLOAT2, [parameters.offset1X, parameters.offset1Y]),
			new FilterUniform("u_offset2", FilterUniformType.FLOAT2, [parameters.offset2X, parameters.offset2Y]),
			new FilterUniform("u_weights", FilterUniformType.FLOAT4, [parameters.weight0, parameters.weight1, parameters.weight2, 0.0])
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
uniform vec2 u_offset1;
uniform vec2 u_offset2;
uniform vec4 u_weights;

vec4 sampleColor(vec2 uv) {
	vec4 sample = texture2D(u_texture, uv);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, u_texturePma);
	return sample;
}

void main() {
	vec4 color = sampleColor(v_texCoord) * u_weights.x;
	color += sampleColor(v_texCoord + u_offset1) * u_weights.y;
	color += sampleColor(v_texCoord - u_offset1) * u_weights.y;
	color += sampleColor(v_texCoord + u_offset2) * u_weights.z;
	color += sampleColor(v_texCoord - u_offset2) * u_weights.z;
	gl_FragColor = clamp(color * v_color, 0.0, 1.0);
}";
	}

	private function computeParameters():BlurPassParameters
	{
		var offset1:Float;
		var offset2:Float;
		var weight0:Float;
		var weight1:Float;
		var weight2:Float;
		var safeQuality = quality > 0.0 ? quality : 1.0;

		if (strength <= 1.0)
		{
			var sigma = strength * 2.0;
			var twoSigmaSq = 2.0 * sigma * sigma;
			var multiplier = 1.0 / Math.sqrt(twoSigmaSq * Math.PI);
			var tmp0 = multiplier;
			var tmp1 = multiplier * Math.exp(-1.0 / twoSigmaSq);
			var tmp2 = multiplier * Math.exp(-4.0 / twoSigmaSq);
			var tmp3 = multiplier * Math.exp(-9.0 / twoSigmaSq);
			var tmp4 = multiplier * Math.exp(-16.0 / twoSigmaSq);

			weight0 = tmp0;
			weight1 = tmp1 + tmp2;
			weight2 = tmp3 + tmp4;

			var weightSum = weight0 + 2.0 * weight1 + 2.0 * weight2;
			var invWeightSum = 1.0 / weightSum;
			weight0 *= invWeightSum;
			weight1 *= invWeightSum;
			weight2 *= invWeightSum;

			offset1 = (tmp1 + 2.0 * tmp2) / weight1;
			offset2 = (3.0 * tmp3 + 4.0 * tmp4) / weight2;
		}
		else
		{
			weight0 = 0.29412;
			weight1 = 0.23529;
			weight2 = 0.11765;
			offset1 = strength * 1.3;
			offset2 = strength * 2.3;
		}

		var pixelSize = horizontal ? 1.0 / getCacheWidth() : 1.0 / getCacheHeight();
		var scaledOffset1 = offset1 * pixelSize / safeQuality;
		var scaledOffset2 = offset2 * pixelSize / safeQuality;

		return parameters.setTo(
			horizontal ? scaledOffset1 : 0.0,
			horizontal ? 0.0 : scaledOffset1,
			horizontal ? scaledOffset2 : 0.0,
			horizontal ? 0.0 : scaledOffset2,
			weight0,
			weight1,
			weight2
		);
	}
}
