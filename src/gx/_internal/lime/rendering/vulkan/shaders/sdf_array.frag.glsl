#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in int v_textureLayer;

layout(set = 0, binding = 0) uniform sampler2DArray u_textureArray;

layout(set = 0, binding = 1, std140) uniform SdfArrayUniforms
{
	vec4 params0; // threshold, softness, scale, alpha
	vec4 params1; // outerThreshold, outerAlphaStart, outerAlphaEnd, texturePma
	vec4 params2; // outerColor.rgb, shadowOffsetU
	vec4 params3; // shadowOffsetV, mode, multiChannel, maskMode
	vec4 params4; // layerCount, reserved, reserved, reserved
} u_sdf;

layout(location = 0) out vec4 outColor;

float median3(vec3 value)
{
	return max(min(value.r, value.g), min(max(value.r, value.g), value.b));
}

float decodeDistance(vec4 texColor)
{
	return u_sdf.params3.z > 0.5 ? median3(texColor.rgb) : texColor.r;
}

float sampleDistance(vec2 uv)
{
	int layerCount = max(int(u_sdf.params4.x + 0.5), 1);
	int layer = clamp(v_textureLayer, 0, layerCount - 1);
	vec4 texColor = texture(u_textureArray, vec3(uv, float(layer)));
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_sdf.params1.w);
	return decodeDistance(texColor);
}

void main()
{
	float threshold = u_sdf.params0.x;
	float softness = max(u_sdf.params0.y / max(u_sdf.params0.z, 0.0001), 0.0001);
	float thresholdMin = clamp(threshold - softness, 0.0, 1.0);
	float thresholdMax = clamp(threshold + softness, 0.0, 1.0);
	float distanceValue = sampleDistance(v_texCoord);
	float innerMask = smoothstep(thresholdMin, thresholdMax, distanceValue);
	vec4 outputColor = v_color * (innerMask * u_sdf.params0.w);
	int mode = int(u_sdf.params3.y + 0.5);

	if (mode != 0)
	{
		float outerThreshold = u_sdf.params1.x;
		float outerThresholdMin = clamp(outerThreshold - softness, 0.0, 1.0);
		float outerThresholdMax = clamp(outerThreshold + softness, 0.0, 1.0);
		vec2 shadowOffset = vec2(u_sdf.params2.w, u_sdf.params3.x);
		float outerDistance = mode == 3 ? sampleDistance(v_texCoord - shadowOffset) : distanceValue;
		float outerMask = clamp(smoothstep(outerThresholdMin, outerThresholdMax, outerDistance) - innerMask, 0.0, 1.0);
		float outerGradientEnd = mode == 3 ? clamp(threshold + (threshold - outerThreshold), 0.0, 1.0) : thresholdMin;
		float outerRampMax = max(outerGradientEnd, outerThresholdMin + 0.0001);
		float outerGradient = smoothstep(outerThresholdMin, outerRampMax, outerDistance);
		float outerAlpha = mix(u_sdf.params1.z, u_sdf.params1.y, outerGradient) * outerMask * v_color.a;
		outputColor += vec4(u_sdf.params2.rgb * outerAlpha, outerAlpha);
	}

	if (u_sdf.params3.w > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}

	outColor = outputColor;
}
