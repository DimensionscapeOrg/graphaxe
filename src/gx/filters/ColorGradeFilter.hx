package gx.filters;

import gx.textures.Texture;

/**
 * A colour grade from a lookup table (LUT): every pixel's colour is looked up in a 3D table of `size`³ colours and
 * replaced by what the table holds there, blended with the original by `amount`. Any grade (a film look, a night
 * scene's cooler shadows and warmer lights) is then data, authored offline: grade a neutral LUT image the same way as
 * a screenshot, in any image editor or script, and load it.
 *
 * The table is a strip image `size * size` wide and `size` tall: `size` square slices left to right, one per step of
 * blue (0 at the left); inside a slice red goes left to right and green top to bottom. Its texture must be sampled
 * smoothly (bilinear), which blends within a slice; the two slices either side of a colour's blue are blended here.
 * 32 is the usual size (1024 x 32).
 *
 * ```haxe
 * stage.filter = new ColorGradeFilter(Texture.fromFile("grade.png"), 32);
 * ```
 *
 * A neutral table (each entry its own colour) leaves the picture as it was, to within the table's rounding.
 */
@:graphaxeVulkanFragment("gx/_internal/lime/rendering/vulkan/shaders/filter_color_grade.frag.spv.b64")
class ColorGradeFilter extends FragmentFilter
{
	/** The lookup table: `size` slices of `size` x `size`, side by side. */
	public var lut(default, set):Texture;
	/** How many steps the table has per channel. */
	public var size:Int;
	/** How much of the grade: 0 leaves the colours alone, 1 is the table's colours. */
	public var amount:Float;

	private var inputs:Array<FilterTextureInput>;

	/** A grade from `lut`, a strip of `size` slices of `size` x `size`, at `amount`. */
	public function new(lut:Texture, size:Int = 32, amount:Float = 1.0)
	{
		super();
		this.size = size;
		this.amount = amount;
		this.lut = lut;
	}

	private function set_lut(value:Texture):Texture
	{
		lut = value;
		inputs = value != null ? [new FilterTextureInput("u_lut", value)] : [];
		return value;
	}

	/** @inheritDoc */
	public override function getTextureInputs():Array<FilterTextureInput>
	{
		return inputs;
	}

	/** @inheritDoc */
	public override function getUniforms():Array<FilterUniform>
	{
		return [
			new FilterUniform("u_lutSize", FilterUniformType.FLOAT1, [size]),
			new FilterUniform("u_amount", FilterUniformType.FLOAT1, [lut != null ? amount : 0.0])
		];
	}

	/** @inheritDoc */
	public override function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform sampler2D u_lut;
uniform float u_lutSize;
uniform float u_amount;

// Where colour (r, g) sits inside blue slice `slice`: texel centres, so the smooth sampling blends neighbours only
vec2 lutPoint(vec3 colour, float slice) {
	float n = u_lutSize;
	float x = (slice * n + colour.r * (n - 1.0) + 0.5) / (n * n);
	float y = (colour.g * (n - 1.0) + 0.5) / n;
	return vec2(x, y);
}

void main() {
	vec4 texColor = texture2D(u_texture, v_texCoord);
	// Straight (not premultiplied) colour to look up
	vec3 straight = mix(texColor.rgb, texColor.rgb / max(texColor.a, 0.00001), u_texturePma);
	straight = clamp(straight, 0.0, 1.0);
	float blue = straight.b * (u_lutSize - 1.0);
	float below = floor(blue);
	float above = min(below + 1.0, u_lutSize - 1.0);
	vec3 graded = mix(texture2D(u_lut, lutPoint(straight, below)).rgb, texture2D(u_lut, lutPoint(straight, above)).rgb, blue - below);
	vec3 result = mix(straight, graded, u_amount);
	gl_FragColor = vec4(result * texColor.a, texColor.a) * v_color;
}";
	}
}
