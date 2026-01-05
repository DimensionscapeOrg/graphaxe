package showcase.core;

import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;

class ShowcaseGodRayFilter extends FragmentFilter
{
	public var centerX:Float = 0.5;
	public var centerY:Float = 0.5;
	public var strength:Float = 1.0;
	public var time:Float = 0.0;

	private var centerUniform:FilterUniform;
	private var strengthUniform:FilterUniform;
	private var timeUniform:FilterUniform;
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		centerUniform = new FilterUniform("u_center", FilterUniformType.FLOAT2, [centerX, centerY]);
		timeUniform = new FilterUniform("u_time", FilterUniformType.FLOAT1, [time]);
		strengthUniform = new FilterUniform("u_strength", FilterUniformType.FLOAT1, [strength]);
		uniforms = [centerUniform, timeUniform, strengthUniform];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		centerUniform.values[0] = centerX;
		centerUniform.values[1] = centerY;
		timeUniform.values[0] = time;
		strengthUniform.values[0] = strength;
		return uniforms;
	}

	public override function getPaddingLeft():Float
	{
		return 64.0;
	}

	public override function getPaddingRight():Float
	{
		return 64.0;
	}

	public override function getPaddingTop():Float
	{
		return 64.0;
	}

	public override function getPaddingBottom():Float
	{
		return 64.0;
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
uniform vec2 u_center;
uniform float u_time;
uniform float u_strength;

vec4 sampleScene(vec2 uv) {
	vec4 color = texture2D(u_texture, clamp(uv, 0.0, 1.0));
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb * color.a, color.rgb / safeAlpha, u_texturePma);
	return color;
}

void main() {
	vec4 baseColor = sampleScene(v_texCoord);
	vec2 delta = v_texCoord - u_center;
	float distanceToCenter = length(delta);
	vec2 stepUv = delta * (0.11 * u_strength / 6.0);
	vec2 sampleUv = v_texCoord;
	vec3 rays = vec3(0.0);
	float illumination = 0.95;

	for (int index = 0; index < 6; index++) {
		sampleUv -= stepUv;
		vec4 tap = sampleScene(sampleUv);
		float radialMask = 1.0 - smoothstep(0.05, 0.78, length(sampleUv - u_center));
		rays += tap.rgb * tap.a * illumination * radialMask;
		illumination *= 0.76;
	}

	float shimmer = 0.8 + sin(u_time * 3.1 + distanceToCenter * 22.0) * 0.2;
	vec3 tint = mix(vec3(1.0, 0.62, 0.28), vec3(0.44, 0.94, 1.0), clamp(distanceToCenter * 1.2, 0.0, 1.0));
	rays *= 0.16 * u_strength * shimmer * (1.0 - smoothstep(0.12, 0.86, distanceToCenter));
	vec3 finalColor = baseColor.rgb + rays * tint;
	gl_FragColor = vec4(clamp(finalColor, 0.0, 1.0), baseColor.a) * v_color;
}";
	}
}
