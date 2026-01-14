#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms
{
	vec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved
	float u_time;
	float u_intensity;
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
	float wave = sin((v_texCoord.y * 18.0) + u_time * 2.4) * 0.012 * u_intensity;
	float band = 0.92 + sin((v_texCoord.y * 160.0) + u_time * 7.0) * 0.08 * u_intensity;
	vec4 color = graphaxeSamplePrimaryTexture(v_texCoord + vec2(wave, 0.0), 0.0);
	color.rgb *= band;
	vec4 outputColor = color * vertexColor;
	if (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
