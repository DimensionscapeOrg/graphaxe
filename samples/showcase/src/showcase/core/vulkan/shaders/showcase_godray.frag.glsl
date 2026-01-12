#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 2) in vec3 v_settings;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms
{
	vec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved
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
	float v = v_settings.x;
	float u = v_texCoord.x / max(0.02, 1.0 + v_texCoord.y * v_settings.y);
	float intensity = graphaxeSamplePrimaryTexture(vec2(u, v), 0.0).r;
	intensity = max(0.0, (1.0 - v_settings.z) + intensity * v_settings.z);
	vec4 vertexColor = v_color;
	vertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_graphaxeCore.y);
	vec3 tint = vertexColor.a > 0.0001 ? vertexColor.rgb / vertexColor.a : vec3(0.0);
	float alpha = intensity * vertexColor.a;
	vec3 rgb = tint * intensity;
	rgb *= alpha;
	vec4 outputColor = vec4(rgb, alpha);
	if (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
