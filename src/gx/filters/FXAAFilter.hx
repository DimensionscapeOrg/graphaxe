package gx.filters;

import gx.rendering.FXAAQuality;
import gx.rendering.FXAAQualityTools;

/**
 * Lightweight single-pass fast approximate antialiasing filter.
 *
 * This is intended for final scene presentation when applications want a Graphaxe-owned fast AA
 * option without enabling back-buffer MSAA.
 */
class FXAAFilter extends FragmentFilter
{
	private static inline var FRAGMENT_SHADER_SOURCE:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform vec2 u_texelStep;
uniform float u_edgeThreshold;
uniform float u_edgeThresholdMin;
uniform float u_subpixelBlend;
uniform float u_spanMax;

vec4 sampleLinear(vec2 uv) {
	vec4 color = texture2D(u_texture, uv);
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb, color.rgb / safeAlpha, u_texturePma);
	return color;
}

float luma(vec3 color) {
	return dot(color, vec3(0.299, 0.587, 0.114));
}

void main() {
	vec4 center = sampleLinear(v_texCoord);
	vec3 rgbNW = sampleLinear(v_texCoord + u_texelStep * vec2(-1.0, -1.0)).rgb;
	vec3 rgbNE = sampleLinear(v_texCoord + u_texelStep * vec2(1.0, -1.0)).rgb;
	vec3 rgbSW = sampleLinear(v_texCoord + u_texelStep * vec2(-1.0, 1.0)).rgb;
	vec3 rgbSE = sampleLinear(v_texCoord + u_texelStep * vec2(1.0, 1.0)).rgb;
	vec3 rgbM = center.rgb;

	float lumaNW = luma(rgbNW);
	float lumaNE = luma(rgbNE);
	float lumaSW = luma(rgbSW);
	float lumaSE = luma(rgbSE);
	float lumaM = luma(rgbM);

	float lumaMin = min(lumaM, min(min(lumaNW, lumaNE), min(lumaSW, lumaSE)));
	float lumaMax = max(lumaM, max(max(lumaNW, lumaNE), max(lumaSW, lumaSE)));
	float lumaRange = lumaMax - lumaMin;
	float edgeThreshold = max(u_edgeThresholdMin, lumaMax * u_edgeThreshold);
	if (lumaRange < edgeThreshold) {
		center.rgb *= center.a;
		gl_FragColor = center * v_color;
		return;
	}

	vec2 dir;
	dir.x = -((lumaNW + lumaNE) - (lumaSW + lumaSE));
	dir.y = ((lumaNW + lumaSW) - (lumaNE + lumaSE));

	float dirReduce = max((lumaNW + lumaNE + lumaSW + lumaSE) * (0.25 * (1.0 / 8.0)), 1.0 / 128.0);
	float inverseMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);
	dir = min(vec2(u_spanMax, u_spanMax), max(vec2(-u_spanMax, -u_spanMax), dir * inverseMin)) * u_texelStep;

	vec3 rgbA =
		0.5 * (
			sampleLinear(v_texCoord + dir * (1.0 / 3.0 - 0.5)).rgb +
			sampleLinear(v_texCoord + dir * (2.0 / 3.0 - 0.5)).rgb
		);
	vec3 rgbB = rgbA * 0.5 + 0.25 * (
		sampleLinear(v_texCoord + dir * -0.5).rgb +
		sampleLinear(v_texCoord + dir * 0.5).rgb
	);

	float lumaB = luma(rgbB);
	vec4 result = vec4((lumaB < lumaMin || lumaB > lumaMax) ? rgbA : rgbB, center.a);
	result.rgb = mix(center.rgb, result.rgb, u_subpixelBlend);
	result.rgb *= result.a;
	gl_FragColor = result * v_color;
}";

	public var quality(get, set):FXAAQuality;
	private var _quality:FXAAQuality = FXAAQualityTools.DEFAULT;

	public function new()
	{
		super();
	}

	public override function getProgramKey():String
	{
		return "gx.filters.FXAAFilter";
	}

	public override function getUniforms():Array<FilterUniform>
	{
		var normalized = FXAAQualityTools.normalized(_quality);
		var edgeThreshold = lerp(0.25, 0.063, normalized);
		var edgeThresholdMin = lerp(0.08, 0.015, normalized);
		var subpixelBlend = lerp(0.35, 1.0, normalized);
		var spanMax = lerp(4.0, 12.0, normalized);
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [1.0 / getCacheWidth(), 1.0 / getCacheHeight()]),
			new FilterUniform("u_edgeThreshold", FilterUniformType.FLOAT1, [edgeThreshold]),
			new FilterUniform("u_edgeThresholdMin", FilterUniformType.FLOAT1, [edgeThresholdMin]),
			new FilterUniform("u_subpixelBlend", FilterUniformType.FLOAT1, [subpixelBlend]),
			new FilterUniform("u_spanMax", FilterUniformType.FLOAT1, [spanMax])
		];
	}

	public override function getFragmentShaderSource():String
	{
		return FRAGMENT_SHADER_SOURCE;
	}

	private inline function get_quality():FXAAQuality
	{
		return _quality;
	}

	private function set_quality(value:FXAAQuality):FXAAQuality
	{
		var resolved = FXAAQualityTools.sanitize(value);
		if (FXAAQualityTools.equals(_quality, resolved)) return _quality;
		_quality = resolved;
		setRequiresRedraw();
		return _quality;
	}

	private static inline function lerp(from:Float, to:Float, amount:Float):Float
	{
		return from + (to - from) * amount;
	}
}
