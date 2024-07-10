#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FxaaUniforms
{
	vec4 params0; // texelStep.xy, texturePma, maskMode
	vec4 params1; // edgeThreshold, edgeThresholdMin, subpixelBlend, spanMax
} u_fxaa;

layout(location = 0) out vec4 outColor;

vec4 sampleLinear(vec2 uv)
{
	vec4 color = texture(u_texture, uv);
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb, color.rgb / safeAlpha, u_fxaa.params0.z);
	return color;
}

float luma(vec3 color)
{
	return dot(color, vec3(0.299, 0.587, 0.114));
}

void main()
{
	vec2 texelStep = u_fxaa.params0.xy;
	vec4 center = sampleLinear(v_texCoord);
	vec3 rgbNW = sampleLinear(v_texCoord + texelStep * vec2(-1.0, -1.0)).rgb;
	vec3 rgbNE = sampleLinear(v_texCoord + texelStep * vec2(1.0, -1.0)).rgb;
	vec3 rgbSW = sampleLinear(v_texCoord + texelStep * vec2(-1.0, 1.0)).rgb;
	vec3 rgbSE = sampleLinear(v_texCoord + texelStep * vec2(1.0, 1.0)).rgb;
	vec3 rgbM = center.rgb;

	float lumaNW = luma(rgbNW);
	float lumaNE = luma(rgbNE);
	float lumaSW = luma(rgbSW);
	float lumaSE = luma(rgbSE);
	float lumaM = luma(rgbM);

	float lumaMin = min(lumaM, min(min(lumaNW, lumaNE), min(lumaSW, lumaSE)));
	float lumaMax = max(lumaM, max(max(lumaNW, lumaNE), max(lumaSW, lumaSE)));
	float lumaRange = lumaMax - lumaMin;
	float edgeThreshold = max(u_fxaa.params1.y, lumaMax * u_fxaa.params1.x);
	vec4 outputColor = center * v_color;
	if (lumaRange >= edgeThreshold)
	{
		vec2 direction;
		direction.x = -((lumaNW + lumaNE) - (lumaSW + lumaSE));
		direction.y = ((lumaNW + lumaSW) - (lumaNE + lumaSE));

		float directionReduce = max((lumaNW + lumaNE + lumaSW + lumaSE) * 0.03125, 0.0078125);
		float inverseMinimum = 1.0 / (min(abs(direction.x), abs(direction.y)) + directionReduce);
		float spanMax = u_fxaa.params1.w;
		direction = clamp(direction * inverseMinimum, vec2(-spanMax), vec2(spanMax)) * texelStep;

		vec3 rgbA = 0.5 * (
			sampleLinear(v_texCoord + direction * (1.0 / 3.0 - 0.5)).rgb +
			sampleLinear(v_texCoord + direction * (2.0 / 3.0 - 0.5)).rgb
		);
		vec3 rgbB = rgbA * 0.5 + 0.25 * (
			sampleLinear(v_texCoord + direction * -0.5).rgb +
			sampleLinear(v_texCoord + direction * 0.5).rgb
		);

		float lumaB = luma(rgbB);
		vec4 result = vec4((lumaB < lumaMin || lumaB > lumaMax) ? rgbA : rgbB, center.a);
		result.rgb = mix(center.rgb, result.rgb, u_fxaa.params1.z);
		result.rgb = mix(result.rgb, result.rgb * result.a, u_fxaa.params0.z);
		outputColor = result * v_color;
	}

	if (u_fxaa.params0.w > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
