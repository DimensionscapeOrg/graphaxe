package gx.filters;

import gx.filters._internal.GlslFloat;

/**
 * Filter that applies a 4x4 color matrix plus offset to sampled pixels.
 */
class ColorMatrixFilter extends FragmentFilter
{
	/** Matrix rows applied to RGBA input values. */
	public var matrix(default, null):Array<Float>;
	/** Per-channel offset added after matrix multiplication. */
	public var offset(default, null):Array<Float>;

	private var fragmentShaderSource:String;
	private var programKey:String;

	/**
	 * Creates a new color-matrix filter.
	 */
	public function new(?matrix:Array<Float>, ?offset:Array<Float>)
	{
		super();
		this.matrix = matrix != null ? matrix.copy() : [
			1.0, 0.0, 0.0, 0.0,
			0.0, 1.0, 0.0, 0.0,
			0.0, 0.0, 1.0, 0.0,
			0.0, 0.0, 0.0, 1.0
		];
		this.offset = offset != null ? offset.copy() : [0.0, 0.0, 0.0, 0.0];
		programKey = super.getProgramKey() + ":" + this.matrix.join(",") + ":" + this.offset.join(",");
		fragmentShaderSource = buildFragmentShaderSource();
	}

	/** Creates a grayscale filter for the specified amount. */
	public static function grayscale(amount:Float = 1.0):ColorMatrixFilter
	{
		var inv = 1.0 - amount;
		var r = 0.299 * amount;
		var g = 0.587 * amount;
		var b = 0.114 * amount;
		return new ColorMatrixFilter([
			inv + r, g, b, 0.0,
			r, inv + g, b, 0.0,
			r, g, inv + b, 0.0,
			0.0, 0.0, 0.0, 1.0
		]);
	}

	/** @inheritDoc */
	public override function getProgramKey():String
	{
		return programKey;
	}

	/** @inheritDoc */
	public override function getFragmentShaderSource():String
	{
		return fragmentShaderSource;
	}

	private function buildFragmentShaderSource():String
	{
		var row0 = vec4Literal(matrix, 0);
		var row1 = vec4Literal(matrix, 4);
		var row2 = vec4Literal(matrix, 8);
		var row3 = vec4Literal(matrix, 12);
		var offsetLiteral = vec4Literal(offset, 0);
		return "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
void main() {
	vec4 texColor = texture2D(u_texture, v_texCoord);
	float safeAlpha = max(texColor.a, 0.0001);
	texColor.rgb = mix(texColor.rgb, texColor.rgb / safeAlpha, u_texturePma);
	vec4 color = texColor;
	vec4 result = clamp(vec4(
		dot(color, " + row0 + "),
		dot(color, " + row1 + "),
		dot(color, " + row2 + "),
		dot(color, " + row3 + ")
	) + " + offsetLiteral + ", 0.0, 1.0);
	result.rgb = mix(result.rgb, result.rgb * result.a, u_texturePma);
	gl_FragColor = result * v_color;
}";
	}

	private function vec4Literal(values:Array<Float>, start:Int):String
	{
		return "vec4(" + GlslFloat.format(values[start]) + ", " + GlslFloat.format(values[start + 1]) + ", " + GlslFloat.format(values[start + 2]) + ", "
			+ GlslFloat.format(values[start + 3]) + ")";
	}
}
