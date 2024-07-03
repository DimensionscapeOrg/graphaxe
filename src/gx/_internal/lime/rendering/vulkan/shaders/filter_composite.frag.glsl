#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_layer1Texture;
layout(set = 0, binding = 3) uniform sampler2D u_layer2Texture;
layout(set = 0, binding = 4) uniform sampler2D u_layer3Texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, layer1TexturePma, layer2TexturePma
	vec4 params1; // layer3TexturePma, reserved, reserved, reserved
	vec4 baseUvRect;
	vec4 layer0Data; // offset.xy, mode, active
	vec4 layer0Color;
	vec4 layer0UvRect;
	vec4 layer0Flags; // replaceColor, invertAlpha, reserved, reserved
	vec4 layer1Data;
	vec4 layer1Color;
	vec4 layer1UvRect;
	vec4 layer1Flags;
	vec4 layer2Data;
	vec4 layer2Color;
	vec4 layer2UvRect;
	vec4 layer2Flags;
	vec4 layer3Data;
	vec4 layer3Color;
	vec4 layer3UvRect;
	vec4 layer3Flags;
	vec4 reserved0;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleColor(sampler2D image, vec2 uv, float texturePma)
{
	vec4 texelColor = texture(image, uv);
	texelColor.rgb = mix(texelColor.rgb * texelColor.a, texelColor.rgb, texturePma);
	return texelColor;
}

vec2 remapCompositeUv(vec2 baseUv, vec4 baseRect, vec4 layerRect)
{
	vec2 localUv = (baseUv - baseRect.xy) / baseRect.zw;
	return layerRect.xy + localUv * layerRect.zw;
}

vec4 applyLayerStyle(vec4 layer, vec4 color, vec4 flags)
{
	if (flags.x > 0.5)
	{
		float alphaSource = flags.y > 0.5 ? (1.0 - layer.a) : layer.a;
		float layerAlpha = clamp(alphaSource * color.a, 0.0, 1.0);
		return vec4(color.rgb * layerAlpha, layerAlpha);
	}
	return layer * vec4(color.rgb * color.a, color.a);
}

vec4 compositeLayer(vec4 result, vec4 layer, float mode)
{
	int compositeMode = int(mode + 0.5);
	if (compositeMode == 1)
	{
		return layer * result.a + result * (1.0 - layer.a);
	}
	if (compositeMode == 2)
	{
		return layer * result.a;
	}
	if (compositeMode == 3)
	{
		return result + layer * (1.0 - result.a);
	}
	if (compositeMode == 4)
	{
		return layer * (1.0 - result.a);
	}
	return layer + result * (1.0 - layer.a);
}

void main()
{
	vec4 result = sampleColor(u_texture, v_texCoord - u_filter.layer0Data.xy, u_filter.params0.x);
	result = applyLayerStyle(result, u_filter.layer0Color, u_filter.layer0Flags);

	if (u_filter.layer1Data.w > 0.5)
	{
		vec2 layerUv = remapCompositeUv(v_texCoord, u_filter.baseUvRect, u_filter.layer1UvRect) - u_filter.layer1Data.xy;
		vec4 layer = sampleColor(u_layer1Texture, layerUv, u_filter.params0.z);
		layer = applyLayerStyle(layer, u_filter.layer1Color, u_filter.layer1Flags);
		result = compositeLayer(result, layer, u_filter.layer1Data.z);
	}

	if (u_filter.layer2Data.w > 0.5)
	{
		vec2 layerUv = remapCompositeUv(v_texCoord, u_filter.baseUvRect, u_filter.layer2UvRect) - u_filter.layer2Data.xy;
		vec4 layer = sampleColor(u_layer2Texture, layerUv, u_filter.params0.w);
		layer = applyLayerStyle(layer, u_filter.layer2Color, u_filter.layer2Flags);
		result = compositeLayer(result, layer, u_filter.layer2Data.z);
	}

	if (u_filter.layer3Data.w > 0.5)
	{
		vec2 layerUv = remapCompositeUv(v_texCoord, u_filter.baseUvRect, u_filter.layer3UvRect) - u_filter.layer3Data.xy;
		vec4 layer = sampleColor(u_layer3Texture, layerUv, u_filter.params1.x);
		layer = applyLayerStyle(layer, u_filter.layer3Color, u_filter.layer3Flags);
		result = compositeLayer(result, layer, u_filter.layer3Data.z);
	}

	vec4 outputColor = clamp(result * v_color, 0.0, 1.0);
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
