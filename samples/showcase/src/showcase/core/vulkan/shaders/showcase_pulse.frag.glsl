#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms
{
	vec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved
	float u_time;
	float u_glow;
	float u_surge;
};

layout(location = 0) out vec4 outColor;

vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex)
{
	vec4 texColor = texture(u_texture, uv);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_graphaxeCore.x);
	return texColor;
}

void main()
{
	vec4 sampledColor = graphaxeSamplePrimaryTexture(v_texCoord, 0.0);
	vec4 vertexColor = v_color;
	vertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_graphaxeCore.y);
	vec2 delta = v_texCoord - vec2(0.5, 0.5);
	float centerDistance = length(delta);
	vec2 direction = centerDistance > 0.0001 ? delta / centerDistance : vec2(0.0, 0.0);
	float angle = atan(delta.y, delta.x);
	float bodyMask = 1.0 - smoothstep(0.08, 0.74, centerDistance);
	float innerMask = 1.0 - smoothstep(0.0, 0.42, centerDistance);
	float rimMask = smoothstep(0.12, 0.84, 1.0 - centerDistance);
	float swirl = sin(angle * 6.0 + u_time * 3.6 - centerDistance * 18.0) * 0.018 * (0.7 + u_surge);
	float pulse = sin(centerDistance * 22.0 - u_time * 5.4) * 0.014 * u_glow;
	vec2 warpedUv = v_texCoord + vec2(-direction.y, direction.x) * swirl * bodyMask + direction * pulse * bodyMask;
	float uvMask = step(0.0, warpedUv.x) * step(0.0, warpedUv.y) * step(warpedUv.x, 1.0) * step(warpedUv.y, 1.0);
	vec2 safeUv = clamp(warpedUv, vec2(0.001, 0.001), vec2(0.999, 0.999));
	vec4 color = graphaxeSamplePrimaryTexture(safeUv, 0.0);
	vec3 straightColor = color.a > 0.0001 ? color.rgb / color.a : vec3(0.0);
	float filament = max(0.0, sin(angle * 8.0 - u_time * 8.0 + centerDistance * 28.0));
	float crackle = max(0.0, sin(angle * 16.0 + u_time * 14.0 - centerDistance * 46.0));
	float containment = 0.38 + bodyMask * 0.62;
	straightColor *= containment;
	straightColor *= 0.86 + filament * 0.18 * bodyMask + innerMask * 0.16 * u_glow;
	straightColor += vec3(0.08, 0.22, 0.34) * innerMask * (0.16 + u_surge * 0.18);
	straightColor += vec3(0.30, 0.12, 0.02) * rimMask * u_glow * 0.72;
	straightColor += vec3(0.10, 0.28, 0.38) * crackle * bodyMask * 0.1 * (1.0 + u_surge);
	float alpha = color.a * sampledColor.a * uvMask * (0.82 + bodyMask * 0.18);
	vec4 outputColor = vec4(straightColor * alpha, alpha) * vertexColor;
	if (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
