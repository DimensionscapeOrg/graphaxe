#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 0) out vec4 graphaxeOut;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_backdropTexture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 u_graphaxeCore; // the target's height is the last
	float u_texturePma;
	float u_backdropTexturePma;
	vec4 u_backdropRect;
	vec4 u_backdropUvRect;
	vec4 u_tint;
	vec4 u_shape;
	vec4 u_quadUvRect;
	float flip_u_texture;
	float flip_u_backdropTexture;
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
	vec2 backdropCoord = clamp((graphaxeFragCoord.xy - u_backdropRect.xy) / u_backdropRect.zw, 0.0, 1.0);
	vec4 backdrop = graphaxeTexture(u_backdropTexture, flip_u_backdropTexture, u_backdropUvRect.xy + backdropCoord * u_backdropUvRect.zw);
	backdrop.rgb = mix(backdrop.rgb * backdrop.a, backdrop.rgb, u_backdropTexturePma);
	float grey = dot(backdrop.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 colour = clamp(mix(vec3(grey), backdrop.rgb, u_shape.w), 0.0, backdrop.a);

	vec4 glass = vec4(colour, backdrop.a) * (1.0 - u_tint.a) + vec4(u_tint.rgb, 1.0) * u_tint.a;

	vec2 local = abs((v_texCoord - u_quadUvRect.xy) / u_quadUvRect.zw - 0.5) * u_shape.xy;
	vec2 corner = local - (u_shape.xy * 0.5 - vec2(u_shape.z));
	float outside = length(max(corner, 0.0)) - u_shape.z;
	float coverage = u_shape.z > 0.0 ? clamp(0.5 - outside, 0.0, 1.0) : 1.0;
	graphaxeColor = glass * coverage * v_color;
}

void main()
{
	graphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);
	graphaxeMain();
	graphaxeOut = graphaxeColor;
}
