#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 0) out vec4 graphaxeOut;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_baseTexture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 u_graphaxeCore; // the target's height is the last
	float u_texturePma;
	float u_baseTexturePma;
	float u_intensity;
	float flip_u_texture;
	float flip_u_baseTexture;
};

vec4 graphaxeColor = vec4(0.0);
vec4 graphaxeFragCoord;

vec4 graphaxeTexture(sampler2D source, float flip, vec2 uv)
{
	return texture(source, vec2(uv.x, mix(uv.y, 1.0 - uv.y, flip)));
}

vec4 graphaxeTexture(sampler2D source, float flip, vec2 uv, float bias)
{
	return texture(source, vec2(uv.x, mix(uv.y, 1.0 - uv.y, flip)), bias);
}

#ifdef GL_ES
precision mediump float;
#endif

void graphaxeMain() {
	vec4 glow = graphaxeTexture(u_texture, flip_u_texture, v_texCoord);
	glow.rgb = mix(glow.rgb * glow.a, glow.rgb, u_texturePma);
	vec4 base = graphaxeTexture(u_baseTexture, flip_u_baseTexture, v_texCoord);
	base.rgb = mix(base.rgb * base.a, base.rgb, u_baseTexturePma);

	vec3 rgb = base.rgb + glow.rgb * u_intensity;
	float alpha = clamp(base.a + glow.a * u_intensity * (1.0 - base.a), 0.0, 1.0);
	graphaxeColor = clamp(vec4(rgb, alpha), 0.0, 1.0) * v_color;
}

void main()
{
	graphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);
	graphaxeMain();
	graphaxeOut = graphaxeColor;
}
