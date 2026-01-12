package showcase.core;

import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;

class ShowcaseWaveFilter extends FragmentFilter
{
	public var strength:Float = 1.0;
	public var time:Float = 0.0;

	private var strengthUniform:FilterUniform;
	private var timeUniform:FilterUniform;
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		timeUniform = new FilterUniform("u_time", FilterUniformType.FLOAT1, [time]);
		strengthUniform = new FilterUniform("u_strength", FilterUniformType.FLOAT1, [strength]);
		uniforms = [timeUniform, strengthUniform];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		timeUniform.values[0] = time;
		strengthUniform.values[0] = strength;
		return uniforms;
	}

	public override function getPaddingLeft():Float
	{
		return 0.0;
	}

	public override function getPaddingRight():Float
	{
		return 0.0;
	}

	public override function getPaddingTop():Float
	{
		return 0.0;
	}

	public override function getPaddingBottom():Float
	{
		return 0.0;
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
uniform float u_time;
uniform float u_strength;

vec4 sampleScene(vec2 uv) {
	vec4 color = texture2D(u_texture, clamp(uv, 0.001, 0.999));
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb * color.a, color.rgb / safeAlpha, u_texturePma);
	return color;
}

void main() {
	vec2 uv = v_texCoord;
	float surfaceMask = smoothstep(0.12, 0.92, uv.y);
	float swellA = sin(uv.y * 10.0 - u_time * 1.6 + sin(uv.x * 4.2 + u_time * 0.55) * 1.1);
	float swellB = sin(uv.y * 18.0 + u_time * 1.1 + uv.x * 6.8);
	float swellC = sin(uv.x * 8.0 - u_time * 0.8 + sin(uv.y * 7.0 - u_time * 0.45) * 0.9);
	vec2 displacement = vec2(
		(swellA * 0.55 + swellB * 0.3 + swellC * 0.15) * 0.010,
		(swellC * 0.6 + swellB * 0.4) * 0.004
	) * u_strength * surfaceMask;
	vec2 warpedUv = uv + displacement;
	vec4 baseColor = sampleScene(warpedUv);
	float crest = max(0.0, swellA * 0.55 + swellB * 0.45);
	float shimmer = max(0.0, sin(uv.x * 22.0 + u_time * 1.7 + swellC * 2.0));
	baseColor.rgb += vec3(0.04, 0.10, 0.14) * crest * 0.10 * u_strength * surfaceMask;
	baseColor.rgb += vec3(0.10, 0.22, 0.26) * shimmer * 0.05 * u_strength * surfaceMask;
	gl_FragColor = vec4(clamp(baseColor.rgb, 0.0, 1.0), baseColor.a) * v_color;
}";
	}
}
