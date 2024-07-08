#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, secondaryTexturePma, reserved
	vec4 params1; // texelStep.xy, searchThreshold, spanScale
	vec4 params2; // maxSearchSteps, reserved, reserved, reserved
	vec4 params3;
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

float sampleVertical(vec2 uv)
{
	return texture(u_texture, uv).r;
}

float sampleHorizontal(vec2 uv)
{
	return texture(u_texture, uv).g;
}

float searchVertical(vec2 uv, float direction)
{
	float distance = 0.0;
	for (int i = 0; i < 24; ++i)
	{
		if (float(i) >= u_filter.params2.x) break;
		uv.y += direction * u_filter.params1.y;
		if (sampleVertical(uv) < u_filter.params1.z) break;
		distance += 1.0;
	}
	return distance;
}

float searchHorizontal(vec2 uv, float direction)
{
	float distance = 0.0;
	for (int i = 0; i < 24; ++i)
	{
		if (float(i) >= u_filter.params2.x) break;
		uv.x += direction * u_filter.params1.x;
		if (sampleHorizontal(uv) < u_filter.params1.z) break;
		distance += 1.0;
	}
	return distance;
}

void main()
{
	float searchThreshold = u_filter.params1.z;
	float spanScale = u_filter.params1.w;
	float totalSearchSpan = max(u_filter.params2.x * 2.0 + 1.0, 1.0);
	vec4 edge = texture(u_texture, v_texCoord);
	float leftWeight = 0.0;
	float topWeight = 0.0;
	float rightWeight = 0.0;
	float bottomWeight = 0.0;

	if (edge.r >= searchThreshold)
	{
		float upSpan = searchVertical(v_texCoord, -1.0);
		float downSpan = searchVertical(v_texCoord, 1.0);
		float spanWeight = clamp((upSpan + downSpan + 1.0) / totalSearchSpan, 0.0, 1.0);
		float blend = clamp(edge.r * mix(0.35, spanScale, spanWeight), 0.0, 0.9);
		if (edge.b < 0.5) leftWeight = blend;
		else rightWeight = blend;
	}

	if (edge.g >= searchThreshold)
	{
		float leftSpan = searchHorizontal(v_texCoord, -1.0);
		float rightSpan = searchHorizontal(v_texCoord, 1.0);
		float spanWeight = clamp((leftSpan + rightSpan + 1.0) / totalSearchSpan, 0.0, 1.0);
		float blend = clamp(edge.g * mix(0.35, spanScale, spanWeight), 0.0, 0.9);
		if (edge.a < 0.5) topWeight = blend;
		else bottomWeight = blend;
	}

	float total = leftWeight + topWeight + rightWeight + bottomWeight;
	if (total > 1.0)
	{
		leftWeight /= total;
		topWeight /= total;
		rightWeight /= total;
		bottomWeight /= total;
	}

	vec4 outputColor = vec4(leftWeight, topWeight, rightWeight, bottomWeight) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
