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
	float u_mode;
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

vec4 sampleTexture(sampler2D gx_sampler, float flip_sampler, vec2 uv, float texturePma) {
	vec4 gx_sample = graphaxeTexture(gx_sampler, flip_sampler, uv);
	gx_sample.rgb = mix(gx_sample.rgb * gx_sample.a, gx_sample.rgb, texturePma);
	return gx_sample;
}

vec3 unpremultiply(vec4 color) {
	return color.a > 0.00001 ? color.rgb / color.a : vec3(0.0);
}

float softLightCurve(float value) {
	return value <= 0.25 ? ((16.0 * value - 12.0) * value + 4.0) * value : sqrt(value);
}

vec3 blendOverlay(vec3 backdrop, vec3 source) {
	return mix(2.0 * backdrop * source, 1.0 - 2.0 * (1.0 - backdrop) * (1.0 - source), step(vec3(0.5), backdrop));
}

vec3 blendHardLight(vec3 backdrop, vec3 source) {
	return mix(2.0 * backdrop * source, 1.0 - 2.0 * (1.0 - backdrop) * (1.0 - source), step(vec3(0.5), source));
}

vec3 blendExclusion(vec3 backdrop, vec3 source) {
	return backdrop + source - 2.0 * backdrop * source;
}

vec3 blendSoftLight(vec3 backdrop, vec3 source) {
	vec3 first = backdrop - (1.0 - 2.0 * source) * backdrop * (1.0 - backdrop);
	vec3 curve = vec3(softLightCurve(backdrop.r), softLightCurve(backdrop.g), softLightCurve(backdrop.b));
	vec3 second = backdrop + (2.0 * source - 1.0) * (curve - backdrop);
	return mix(first, second, step(vec3(0.5), source));
}

vec3 blendColorDodge(vec3 backdrop, vec3 source) {
	vec3 denom = max(vec3(0.00001), 1.0 - source);
	return clamp(backdrop / denom, 0.0, 1.0);
}

vec3 blendColorBurn(vec3 backdrop, vec3 source) {
	vec3 denom = max(vec3(0.00001), source);
	return 1.0 - clamp((1.0 - backdrop) / denom, 0.0, 1.0);
}

vec3 applyBlend(vec3 backdrop, vec3 source) {
	if (u_mode < 0.5) return blendOverlay(backdrop, source);
	if (u_mode < 1.5) return blendHardLight(backdrop, source);
	if (u_mode < 2.5) return abs(backdrop - source);
	if (u_mode < 3.5) return 1.0 - backdrop;
	if (u_mode < 4.5) return blendExclusion(backdrop, source);
	if (u_mode < 5.5) return blendSoftLight(backdrop, source);
	if (u_mode < 6.5) return blendColorDodge(backdrop, source);
	if (u_mode < 7.5) return blendColorBurn(backdrop, source);
	return source;
}

void graphaxeMain() {
	vec4 sourceColor = sampleTexture(u_texture, flip_u_texture, v_texCoord, u_texturePma) * v_color;
	vec2 backdropCoord = clamp((graphaxeFragCoord.xy - u_backdropRect.xy) / u_backdropRect.zw, 0.0, 1.0);
	vec2 backdropUv = u_backdropUvRect.xy + backdropCoord * u_backdropUvRect.zw;
	vec4 backdropColor = sampleTexture(u_backdropTexture, flip_u_backdropTexture, backdropUv, u_backdropTexturePma);
	float sourceAlpha = clamp(sourceColor.a, 0.0, 1.0);
	float backdropAlpha = clamp(backdropColor.a, 0.0, 1.0);
	vec3 sourceStraight = unpremultiply(sourceColor);
	vec3 backdropStraight = unpremultiply(backdropColor);
	vec3 blended = clamp(applyBlend(backdropStraight, sourceStraight), 0.0, 1.0);
	float outAlpha = sourceAlpha + backdropAlpha * (1.0 - sourceAlpha);
	vec3 outRgb = (1.0 - sourceAlpha) * backdropColor.rgb
		+ (1.0 - backdropAlpha) * sourceColor.rgb
		+ sourceAlpha * backdropAlpha * blended;
	graphaxeColor = vec4(clamp(outRgb, 0.0, outAlpha), outAlpha);
}

void main()
{
	graphaxeFragCoord = vec4(gl_FragCoord.x, u_graphaxeCore.w - gl_FragCoord.y, gl_FragCoord.zw);
	graphaxeMain();
	graphaxeOut = graphaxeColor;
}
