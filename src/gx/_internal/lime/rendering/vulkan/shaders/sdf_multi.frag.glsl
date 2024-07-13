#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in int v_textureIndex;

layout(set = 0, binding = 0) uniform sampler2D u_texture0;
layout(set = 0, binding = 1) uniform sampler2D u_texture1;
layout(set = 0, binding = 2) uniform sampler2D u_texture2;
layout(set = 0, binding = 3) uniform sampler2D u_texture3;
layout(set = 0, binding = 4) uniform sampler2D u_texture4;
layout(set = 0, binding = 5) uniform sampler2D u_texture5;
layout(set = 0, binding = 6) uniform sampler2D u_texture6;
layout(set = 0, binding = 7) uniform sampler2D u_texture7;
layout(set = 0, binding = 8) uniform sampler2D u_texture8;
layout(set = 0, binding = 9) uniform sampler2D u_texture9;
layout(set = 0, binding = 10) uniform sampler2D u_texture10;
layout(set = 0, binding = 11) uniform sampler2D u_texture11;
layout(set = 0, binding = 12) uniform sampler2D u_texture12;
layout(set = 0, binding = 13) uniform sampler2D u_texture13;
layout(set = 0, binding = 14) uniform sampler2D u_texture14;
layout(set = 0, binding = 15) uniform sampler2D u_texture15;

layout(set = 0, binding = 16, std140) uniform SdfMultiUniforms
{
	vec4 params0; // threshold, softness, scale, alpha
	vec4 params1; // outerThreshold, outerAlphaStart, outerAlphaEnd, reserved
	vec4 params2; // outerColor.rgb, shadowOffsetU
	vec4 params3; // shadowOffsetV, mode, multiChannel, maskMode
	vec4 pma0;    // texture PMA for slots 0..3
	vec4 pma1;    // texture PMA for slots 4..7
	vec4 pma2;    // texture PMA for slots 8..11
	vec4 pma3;    // texture PMA for slots 12..15
} u_sdf;

layout(location = 0) out vec4 outColor;

float median3(vec3 value)
{
	return max(min(value.r, value.g), min(max(value.r, value.g), value.b));
}

float texturePmaForIndex(int index)
{
	if (index == 0) return u_sdf.pma0.x;
	if (index == 1) return u_sdf.pma0.y;
	if (index == 2) return u_sdf.pma0.z;
	if (index == 3) return u_sdf.pma0.w;
	if (index == 4) return u_sdf.pma1.x;
	if (index == 5) return u_sdf.pma1.y;
	if (index == 6) return u_sdf.pma1.z;
	if (index == 7) return u_sdf.pma1.w;
	if (index == 8) return u_sdf.pma2.x;
	if (index == 9) return u_sdf.pma2.y;
	if (index == 10) return u_sdf.pma2.z;
	if (index == 11) return u_sdf.pma2.w;
	if (index == 12) return u_sdf.pma3.x;
	if (index == 13) return u_sdf.pma3.y;
	if (index == 14) return u_sdf.pma3.z;
	return u_sdf.pma3.w;
}

vec4 sampleTexture(int index, vec2 uv)
{
	if (index == 0) return texture(u_texture0, uv);
	if (index == 1) return texture(u_texture1, uv);
	if (index == 2) return texture(u_texture2, uv);
	if (index == 3) return texture(u_texture3, uv);
	if (index == 4) return texture(u_texture4, uv);
	if (index == 5) return texture(u_texture5, uv);
	if (index == 6) return texture(u_texture6, uv);
	if (index == 7) return texture(u_texture7, uv);
	if (index == 8) return texture(u_texture8, uv);
	if (index == 9) return texture(u_texture9, uv);
	if (index == 10) return texture(u_texture10, uv);
	if (index == 11) return texture(u_texture11, uv);
	if (index == 12) return texture(u_texture12, uv);
	if (index == 13) return texture(u_texture13, uv);
	if (index == 14) return texture(u_texture14, uv);
	return texture(u_texture15, uv);
}

float decodeDistance(vec4 texColor)
{
	return u_sdf.params3.z > 0.5 ? median3(texColor.rgb) : texColor.r;
}

float sampleDistance(vec2 uv)
{
	int textureIndex = clamp(v_textureIndex, 0, 15);
	vec4 texColor = sampleTexture(textureIndex, uv);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, texturePmaForIndex(textureIndex));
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
