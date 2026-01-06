package showcase.core;

import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;

class ShowcaseGravityWellFilter extends FragmentFilter
{
	public var centerX:Float = 0.5;
	public var centerY:Float = 0.5;
	public var radius:Float = 0.38;
	public var strength:Float = 1.0;
	public var time:Float = 0.0;

	private var centerUniform:FilterUniform;
	private var radiusUniform:FilterUniform;
	private var strengthUniform:FilterUniform;
	private var timeUniform:FilterUniform;
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		centerUniform = new FilterUniform("u_center", FilterUniformType.FLOAT2, [centerX, centerY]);
		timeUniform = new FilterUniform("u_time", FilterUniformType.FLOAT1, [time]);
		radiusUniform = new FilterUniform("u_radius", FilterUniformType.FLOAT1, [radius]);
		strengthUniform = new FilterUniform("u_strength", FilterUniformType.FLOAT1, [strength]);
		uniforms = [centerUniform, timeUniform, radiusUniform, strengthUniform];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		centerUniform.values[0] = centerX;
		centerUniform.values[1] = centerY;
		timeUniform.values[0] = time;
		radiusUniform.values[0] = radius;
		strengthUniform.values[0] = strength;
		return uniforms;
	}

	public override function getPaddingLeft():Float
	{
		return 18.0;
	}

	public override function getPaddingRight():Float
	{
		return 18.0;
	}

	public override function getPaddingTop():Float
	{
		return 18.0;
	}

	public override function getPaddingBottom():Float
	{
		return 18.0;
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
uniform float u_radius;
uniform float u_strength;

vec4 sampleScene(vec2 uv) {
	vec4 color = texture2D(u_texture, clamp(uv, 0.0, 1.0));
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb * color.a, color.rgb / safeAlpha, u_texturePma);
	return color;
}

void main() {
	vec2 delta = v_texCoord - u_center;
	float distanceToCenter = length(delta);
	vec2 direction = distanceToCenter > 0.0001 ? delta / distanceToCenter : vec2(0.0, 0.0);
	float outerMask = 1.0 - smoothstep(u_radius * 0.28, u_radius, distanceToCenter);
	float innerMask = 1.0 - smoothstep(0.0, u_radius * 0.2, distanceToCenter);
	float ringMask = smoothstep(u_radius * 0.16, u_radius * 0.42, distanceToCenter) * (1.0 - smoothstep(u_radius * 0.42, u_radius * 0.88, distanceToCenter));
	float swirl = sin(distanceToCenter * 52.0 - u_time * 3.1) * 0.0018 * u_strength * ringMask;
	float lens = outerMask * outerMask * (0.016 + ringMask * 0.01) * u_strength;
	vec2 tangential = vec2(-direction.y, direction.x) * swirl;
	vec2 warpedUv = v_texCoord - direction * lens + tangential;
	float chroma = 0.0018 * outerMask * u_strength;
	vec4 baseColor = sampleScene(warpedUv);
	vec3 displaced;
	displaced.r = sampleScene(warpedUv - direction * chroma).r;
	displaced.g = baseColor.g;
	displaced.b = sampleScene(warpedUv + direction * chroma).b;
	float halo = ringMask * (0.08 + 0.04 * sin(u_time * 2.1 - distanceToCenter * 26.0));
	vec3 finalColor = displaced + vec3(0.08, 0.16, 0.24) * halo * u_strength;
	finalColor *= 1.0 - innerMask * 0.92;
	gl_FragColor = vec4(clamp(finalColor, 0.0, 1.0), baseColor.a) * v_color;
}";
	}
}
