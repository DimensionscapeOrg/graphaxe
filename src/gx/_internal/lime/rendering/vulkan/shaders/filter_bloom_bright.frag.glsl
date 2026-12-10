#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 0) out vec4 graphaxeOut;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 u_graphaxeCore; // the target's height is the last
	float u_texturePma;
	vec2 u_threshold;
	float flip_u_texture;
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
	vec4 texColor = graphaxeTexture(u_texture, flip_u_texture, v_texCoord);
	vec3 premultiplied = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);

	float level = max(premultiplied.r, max(premultiplied.g, premultiplied.b));
	float weight = smoothstep(u_threshold.x - u_threshold.y, u_threshold.x + u_threshold.y, level);
	graphaxeColor = vec4(premultiplied * weight, texColor.a * weight) * v_color;
}

void main()
{
	graphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);
	graphaxeMain();
	graphaxeOut = graphaxeColor;
}
