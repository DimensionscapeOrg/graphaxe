package showcase.core;

import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;

class ShowcaseShockwaveFilter extends FragmentFilter
{
	public var centerX:Float = 0.5;
	public var centerY:Float = 0.5;
	public var radius:Float = 0.0;
	public var width:Float = 0.12;
	public var strength:Float = 0.0;

	private var centerUniform:FilterUniform;
	private var radiusUniform:FilterUniform;
	private var widthUniform:FilterUniform;
	private var strengthUniform:FilterUniform;
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		centerUniform = new FilterUniform("u_center", FilterUniformType.FLOAT2, [centerX, centerY]);
		radiusUniform = new FilterUniform("u_radius", FilterUniformType.FLOAT1, [radius]);
		widthUniform = new FilterUniform("u_width", FilterUniformType.FLOAT1, [width]);
		strengthUniform = new FilterUniform("u_strength", FilterUniformType.FLOAT1, [strength]);
		uniforms = [centerUniform, radiusUniform, widthUniform, strengthUniform];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		centerUniform.values[0] = centerX;
		centerUniform.values[1] = centerY;
		radiusUniform.values[0] = radius;
		widthUniform.values[0] = width;
		strengthUniform.values[0] = strength;
		return uniforms;
	}

	public override function getPaddingLeft():Float
	{
		return 24.0;
	}

	public override function getPaddingRight():Float
	{
		return 24.0;
	}

	public override function getPaddingTop():Float
	{
		return 24.0;
	}

	public override function getPaddingBottom():Float
	{
		return 24.0;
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
uniform float u_radius;
uniform float u_width;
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
	float halfWidth = max(u_width * 0.5, 0.0001);
	float ring = 1.0 - smoothstep(0.0, halfWidth, abs(distanceToCenter - u_radius));
	float falloff = 1.0 - smoothstep(0.0, 1.0, u_radius + halfWidth);
	float displacement = ring * falloff * u_strength;
	vec2 warpedUv = v_texCoord + direction * displacement;
	vec4 baseColor = sampleScene(warpedUv);
	float highlight = ring * 0.18 * u_strength;
	baseColor.rgb += vec3(0.16, 0.24, 0.28) * highlight;
	gl_FragColor = vec4(clamp(baseColor.rgb, 0.0, 1.0), baseColor.a) * v_color;
}";
	}
}
