#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, secondaryTexturePma, reserved
	vec4 params1; // texelStep.xy, edgeThreshold, localContrastFactor
	vec4 params2;
	vec4 params3;
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleScene(vec2 uv)
{
	vec4 color = texture(u_texture, uv);
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb, color.rgb / safeAlpha, u_filter.params0.x);
	return color;
}

float luma(vec3 color)
{
	return dot(color, vec3(0.299, 0.587, 0.114));
}

void main()
{
	vec2 texelStep = u_filter.params1.xy;
	float edgeThreshold = u_filter.params1.z;
	float localContrastFactor = u_filter.params1.w;
	float center = luma(sampleScene(v_texCoord).rgb);
	float left = luma(sampleScene(v_texCoord - vec2(texelStep.x, 0.0)).rgb);
	float right = luma(sampleScene(v_texCoord + vec2(texelStep.x, 0.0)).rgb);
	float top = luma(sampleScene(v_texCoord - vec2(0.0, texelStep.y)).rgb);
	float bottom = luma(sampleScene(v_texCoord + vec2(0.0, texelStep.y)).rgb);

	float diffLeft = abs(center - left);
	float diffRight = abs(center - right);
	float diffTop = abs(center - top);
	float diffBottom = abs(center - bottom);

	float verticalContrast = max(diffLeft, diffRight);
	float horizontalContrast = max(diffTop, diffBottom);

	float verticalEdge = verticalContrast >= edgeThreshold ? smoothstep(edgeThreshold, edgeThreshold * 3.0, verticalContrast) : 0.0;
	float horizontalEdge = horizontalContrast >= edgeThreshold ? smoothstep(edgeThreshold, edgeThreshold * 3.0, horizontalContrast) : 0.0;

	if (verticalEdge > 0.0 && verticalContrast * localContrastFactor < horizontalContrast)
	{
		verticalEdge = 0.0;
	}
	if (horizontalEdge > 0.0 && horizontalContrast * localContrastFactor < verticalContrast)
	{
		horizontalEdge = 0.0;
	}

	float verticalDirection = diffLeft >= diffRight ? 0.0 : 1.0;
	float horizontalDirection = diffTop >= diffBottom ? 0.0 : 1.0;
	if (verticalEdge <= 0.0) verticalDirection = 0.0;
	if (horizontalEdge <= 0.0) horizontalDirection = 0.0;

	vec4 outputColor = vec4(verticalEdge, horizontalEdge, verticalDirection, horizontalDirection) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
