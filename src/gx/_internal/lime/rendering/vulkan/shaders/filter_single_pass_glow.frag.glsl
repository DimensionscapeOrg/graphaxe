#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, secondaryTexturePma, reserved
	vec4 params1; // texelStep.xy, reserved, reserved
	vec4 params2; // glowColor.rgb, glowAlpha
	vec4 params3; // glowStrength, reserved, reserved, reserved
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleColor(vec2 uv)
{
	vec4 texelColor = texture(u_texture, uv);
	texelColor.rgb = mix(texelColor.rgb * texelColor.a, texelColor.rgb, u_filter.params0.x);
	return texelColor;
}

void main()
{
	// One 1D Gaussian (0.227027, 0.316216, 0.070270) spread over both axes: the side taps get half weight
	// each, so the kernel sums to 1.
	vec2 texel = u_filter.params1.xy;
	vec4 base = sampleColor(v_texCoord);
	float glowAmount = base.a * 0.227027;
	glowAmount += sampleColor(v_texCoord + vec2(texel.x * 1.384615, 0.0)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord - vec2(texel.x * 1.384615, 0.0)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord + vec2(0.0, texel.y * 1.384615)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord - vec2(0.0, texel.y * 1.384615)).a * 0.158108;
	glowAmount += sampleColor(v_texCoord + vec2(texel.x * 3.230769, 0.0)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord - vec2(texel.x * 3.230769, 0.0)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord + vec2(0.0, texel.y * 3.230769)).a * 0.035135;
	glowAmount += sampleColor(v_texCoord - vec2(0.0, texel.y * 3.230769)).a * 0.035135;
	float finalGlowAlpha = clamp(glowAmount * u_filter.params2.w * u_filter.params3.x, 0.0, 1.0);
	finalGlowAlpha *= (1.0 - base.a);
	vec4 glow = vec4(u_filter.params2.rgb * finalGlowAlpha, finalGlowAlpha);
	vec4 outputColor = clamp((base + glow) * v_color, 0.0, 1.0);
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
