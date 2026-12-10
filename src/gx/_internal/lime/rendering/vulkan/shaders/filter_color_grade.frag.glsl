#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 0) out vec4 graphaxeOut;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_lut;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 u_graphaxeCore; // the target's height is the last
	float u_texturePma;
	float u_lutSize;
	float u_amount;
	float flip_u_texture;
	float flip_u_lut;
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
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
#endif

vec2 lutPoint(vec3 colour, float slice) {
	float n = u_lutSize;
	float x = (slice * n + colour.r * (n - 1.0) + 0.5) / (n * n);
	float y = (colour.g * (n - 1.0) + 0.5) / n;
	return vec2(x, y);
}

void graphaxeMain() {
	vec4 texColor = graphaxeTexture(u_texture, flip_u_texture, v_texCoord);

	vec3 straight = mix(texColor.rgb, texColor.rgb / max(texColor.a, 0.00001), u_texturePma);
	straight = clamp(straight, 0.0, 1.0);
	float blue = straight.b * (u_lutSize - 1.0);
	float below = floor(blue);
	float above = min(below + 1.0, u_lutSize - 1.0);
	vec3 graded = mix(graphaxeTexture(u_lut, flip_u_lut, lutPoint(straight, below)).rgb, graphaxeTexture(u_lut, flip_u_lut, lutPoint(straight, above)).rgb, blue - below);
	vec3 result = mix(straight, graded, u_amount);
	graphaxeColor = vec4(result * texColor.a, texColor.a) * v_color;
}

void main()
{
	graphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);
	graphaxeMain();
	graphaxeOut = graphaxeColor;
}
