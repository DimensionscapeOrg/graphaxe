#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms
{
	vec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved
	float u_time;
	float u_level;
	float u_bass;
	float u_kick;
	float u_onset;
	float u_high;
	float u_rhythm;
	float u_variant;
	float u_aspect;
	vec4 u_colorA;
	vec4 u_colorB;
	vec4 u_colorC;
};

layout(location = 0) out vec4 outColor;

vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex)
{
	vec4 texColor = texture(u_texture, uv);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_graphaxeCore.x);
	return texColor;
}

float atmosphereWaveDistance(vec2 uv, float baseY, float amplitude, float frequency, float speed, float phase)
{
	float wave = sin(uv.x * frequency + u_time * speed + phase);
	wave += sin(uv.x * (frequency * 0.53) - u_time * (speed * 0.61) + phase * 1.7) * 0.55;
	wave += sin(uv.x * (frequency * 1.91) + u_time * (speed * 0.37) - phase * 0.8) * (0.10 + u_high * 0.12);
	float center = baseY + wave * amplitude;
	return abs(uv.y - center);
}

float atmosphereBand(float distanceToLine, float coreRadius, float featherRadius)
{
	return max(0.0, 1.0 - smoothstep(coreRadius, coreRadius + featherRadius, distanceToLine));
}

vec3 atmosphereColor(float xMix, float yMix, float energy, float crest)
{
	vec3 base = mix(u_colorA.rgb, u_colorB.rgb, clamp(xMix, 0.0, 1.0));
	vec3 accent = mix(u_colorB.rgb, u_colorC.rgb, clamp(yMix, 0.0, 1.0));
	vec3 color = mix(base, accent, 0.44 + energy * 0.18);
	color = mix(color, vec3(1.0), crest * (0.12 + u_onset * 0.10));
	return color;
}

void main()
{
	vec4 sampledColor = graphaxeSamplePrimaryTexture(v_texCoord, 0.0);
	vec4 vertexColor = v_color;
	vertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_graphaxeCore.y);
	vec2 uv = v_texCoord;
	vec2 centered = uv - vec2(0.5, 0.60 - u_variant * 0.05);
	centered.x *= u_aspect;

	float vignette = 1.0 - smoothstep(0.30, 0.96, length(centered));
	float lowerMask = 1.0 - smoothstep(0.0, 0.88, abs(uv.y - (0.68 - u_variant * 0.04)));
	float amplitude = 0.015 + u_level * 0.06 + u_bass * 0.05 + u_rhythm * 0.08 + u_variant * 0.012;
	float baseY = 0.72 - u_variant * 0.07 - u_bass * 0.02 - u_rhythm * 0.03;

	float distanceA = atmosphereWaveDistance(uv, baseY, amplitude, 13.0 + u_variant * 3.5, 1.4 + u_variant * 0.6, u_variant * 1.9);
	float distanceB = atmosphereWaveDistance(uv, baseY - 0.09 - u_level * 0.02, amplitude * (0.58 + u_high * 0.18), 21.0 + u_variant * 2.8, 2.2 + u_variant * 0.5, 1.2 + u_variant * 2.3);
	float distanceC = atmosphereWaveDistance(uv, baseY - 0.16 - u_level * 0.03, amplitude * (0.36 + u_onset * 0.22), 33.0, 3.1 + u_variant * 0.4, 2.8 + u_variant * 1.6);

	float ribbon = max(
		atmosphereBand(distanceA, 0.010 + u_level * 0.004, 0.090 + u_rhythm * 0.040),
		atmosphereBand(distanceB, 0.008 + u_high * 0.003, 0.060 + u_level * 0.030)
	);
	float core = max(
		atmosphereBand(distanceA, 0.0035 + u_onset * 0.0025, 0.018 + u_high * 0.010),
		atmosphereBand(distanceC, 0.0025 + u_onset * 0.0035, 0.016 + u_kick * 0.012)
	);
	float haze = max(0.0, 1.0 - smoothstep(0.0, 0.26 + u_variant * 0.04, min(distanceA, distanceB)));

	float filaments = max(0.0, sin(uv.x * (26.0 + u_variant * 4.0) + u_time * (1.8 + u_variant * 0.5) + sin(uv.y * 17.0 - u_time * 1.3) * 2.5));
	filaments *= ribbon * (0.08 + u_high * 0.12 + u_onset * 0.10);

	float arc = 1.0 - smoothstep(0.02, 0.09, abs(length(centered - vec2(0.0, -0.08 + u_variant * 0.04)) - (0.28 + u_kick * 0.10 + u_variant * 0.06)));
	arc *= u_kick * (0.24 + u_variant * 0.10);

	float verticalGlow = max(0.0, 1.0 - smoothstep(0.0, 0.54, abs(uv.x - 0.5)));
	float energy = clamp(ribbon * 0.72 + core * 0.86 + haze * 0.32 + filaments + arc * 0.48, 0.0, 1.85);
	float crest = clamp(core * (0.72 + u_onset * 0.24) + arc * 0.70, 0.0, 1.0);

	vec3 color = atmosphereColor(uv.x + u_variant * 0.08, 0.18 + uv.y * 0.82 + energy * 0.10, energy, crest);
	color += u_colorC.rgb * filaments * 0.18;
	color += mix(u_colorB.rgb, vec3(1.0), 0.28) * arc * 0.24;
	color *= 0.46 + verticalGlow * 0.54;

	float alpha = (energy * (0.20 + u_level * 0.14 + u_rhythm * 0.18) + arc * 0.18) * vignette * lowerMask;
	vec4 outputColor = vec4(color * alpha, alpha) * sampledColor * vertexColor;
	if (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
