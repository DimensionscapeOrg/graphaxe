package gx.filters;

import gx.filters._internal.GlslFloat;
import gx.rendering.RenderContext;
import gx.rendering.SMAAQuality;
import gx.rendering.SMAAQualityTools;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Multi-pass SMAA-style post-process antialiasing filter.
 *
 * This implementation keeps the standard edge-detect / weight / neighborhood blend flow while
 * using Graphaxe-owned search heuristics instead of bundled lookup textures.
 */
class SMAAFilter extends FragmentFilter
{
	public var quality(get, set):SMAAQuality;

	private var _quality:SMAAQuality = SMAAQualityTools.DEFAULT;
	private var blendWeightPass:SMAABlendWeightPassFilter;
	private var edgePass:SMAAEdgePassFilter;
	private var neighborhoodPass:SMAANeighborhoodBlendPassFilter;

	public function new()
	{
		super();
		edgePass = new SMAAEdgePassFilter();
		blendWeightPass = new SMAABlendWeightPassFilter();
		neighborhoodPass = new SMAANeighborhoodBlendPassFilter();
	}

	public override function dispose():Void
	{
		edgePass.dispose();
		blendWeightPass.dispose();
		neighborhoodPass.dispose();
		super.dispose();
	}

	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		edgePass.quality = SMAAQualityTools.sanitize(_quality);
		blendWeightPass.quality = edgePass.quality;
		return [gx.rendering.UiShaderVariant.filterPass(edgePass), gx.rendering.UiShaderVariant.filterPass(blendWeightPass),
			gx.rendering.UiShaderVariant.filterPass(neighborhoodPass, 2)];
	}

	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		if (runtime == null || input == null || width <= 0 || height <= 0)
		{
			return input;
		}

		var resolvedQuality = SMAAQualityTools.sanitize(_quality);
		edgePass.quality = resolvedQuality;
		blendWeightPass.quality = resolvedQuality;

		var edgeTexture = getCacheTexture(runtime, width, height);
		runPass(context, edgeTexture, input, width, height, edgePass);

		var blendTexture = getCacheTexture(runtime, width, height);
		runPass(context, blendTexture, edgeTexture, width, height, blendWeightPass);

		neighborhoodPass.blendTexture = blendTexture;
		var output = getCacheTexture(runtime, width, height);
		runPass(context, output, input, width, height, neighborhoodPass);
		neighborhoodPass.blendTexture = null;

		releaseCacheTexture(edgeTexture);
		releaseCacheTexture(blendTexture);
		return output;
	}

	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		return null;
	}

	private inline function get_quality():SMAAQuality
	{
		return _quality;
	}

	private function set_quality(value:SMAAQuality):SMAAQuality
	{
		var resolved = SMAAQualityTools.sanitize(value);
		if (SMAAQualityTools.equals(_quality, resolved)) return _quality;
		_quality = resolved;
		setRequiresRedraw();
		return _quality;
	}
}

private class SMAAEdgePassFilter extends FragmentFilter
{
	public var quality:SMAAQuality = SMAAQualityTools.DEFAULT;

	public function new()
	{
		super();
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [1.0 / getCacheWidth(), 1.0 / getCacheHeight()]),
			new FilterUniform("u_edgeThreshold", FilterUniformType.FLOAT1, [SMAAQualityTools.getEdgeThreshold(quality)]),
			new FilterUniform("u_localContrastFactor", FilterUniformType.FLOAT1, [SMAAQualityTools.LOCAL_CONTRAST_ADAPTATION_FACTOR])
		];
	}

	public override function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform vec2 u_texelStep;
uniform float u_edgeThreshold;
uniform float u_localContrastFactor;

vec4 sampleScene(vec2 uv) {
	vec4 color = texture2D(u_texture, uv);
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb, color.rgb / safeAlpha, u_texturePma);
	return color;
}

float luma(vec3 color) {
	return dot(color, vec3(0.299, 0.587, 0.114));
}

void main() {
	float center = luma(sampleScene(v_texCoord).rgb);
	float left = luma(sampleScene(v_texCoord - vec2(u_texelStep.x, 0.0)).rgb);
	float right = luma(sampleScene(v_texCoord + vec2(u_texelStep.x, 0.0)).rgb);
	float top = luma(sampleScene(v_texCoord - vec2(0.0, u_texelStep.y)).rgb);
	float bottom = luma(sampleScene(v_texCoord + vec2(0.0, u_texelStep.y)).rgb);

	float diffLeft = abs(center - left);
	float diffRight = abs(center - right);
	float diffTop = abs(center - top);
	float diffBottom = abs(center - bottom);

	float verticalContrast = max(diffLeft, diffRight);
	float horizontalContrast = max(diffTop, diffBottom);

	float verticalEdge = verticalContrast >= u_edgeThreshold ? smoothstep(u_edgeThreshold, u_edgeThreshold * 3.0, verticalContrast) : 0.0;
	float horizontalEdge = horizontalContrast >= u_edgeThreshold ? smoothstep(u_edgeThreshold, u_edgeThreshold * 3.0, horizontalContrast) : 0.0;

	if (verticalEdge > 0.0 && verticalContrast * u_localContrastFactor < horizontalContrast) {
		verticalEdge = 0.0;
	}
	if (horizontalEdge > 0.0 && horizontalContrast * u_localContrastFactor < verticalContrast) {
		horizontalEdge = 0.0;
	}

	float verticalDirection = diffLeft >= diffRight ? 0.0 : 1.0;
	float horizontalDirection = diffTop >= diffBottom ? 0.0 : 1.0;
	if (verticalEdge <= 0.0) verticalDirection = 0.0;
	if (horizontalEdge <= 0.0) horizontalDirection = 0.0;

	gl_FragColor = vec4(verticalEdge, horizontalEdge, verticalDirection, horizontalDirection) * v_color;
}";
	}
}

private class SMAABlendWeightPassFilter extends FragmentFilter
{
	public var quality:SMAAQuality = SMAAQualityTools.DEFAULT;

	public function new()
	{
		super();
	}

	public override function getProgramKey():String
	{
		return super.getProgramKey() + ":" + SMAAQualityTools.getMaxSearchSteps(quality);
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [1.0 / getCacheWidth(), 1.0 / getCacheHeight()]),
			new FilterUniform("u_searchThreshold", FilterUniformType.FLOAT1, [SMAAQualityTools.getSearchThreshold(quality)]),
			new FilterUniform("u_spanScale", FilterUniformType.FLOAT1, [SMAAQualityTools.getSpanScale(quality)]),
			new FilterUniform("u_maxSearchSteps", FilterUniformType.FLOAT1, [SMAAQualityTools.getMaxSearchSteps(quality)])
		];
	}

	public override function getFragmentShaderSource():String
	{
		var maxSearchSteps = SMAAQualityTools.getMaxSearchSteps(quality);
		var totalSearchSpan = GlslFloat.format((maxSearchSteps * 2) + 1);
		return "
#ifdef GL_ES
precision mediump float;
precision mediump int;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform vec2 u_texelStep;
uniform float u_searchThreshold;
uniform float u_spanScale;

float sampleVertical(vec2 uv) {
	return texture2D(u_texture, uv).r;
}

float sampleHorizontal(vec2 uv) {
	return texture2D(u_texture, uv).g;
}

float searchVertical(vec2 uv, float direction) {
	float distance = 0.0;
	for (int i = 0; i < " + maxSearchSteps + "; ++i) {
		uv.y += direction * u_texelStep.y;
		if (sampleVertical(uv) < u_searchThreshold) break;
		distance += 1.0;
	}
	return distance;
}

float searchHorizontal(vec2 uv, float direction) {
	float distance = 0.0;
	for (int i = 0; i < " + maxSearchSteps + "; ++i) {
		uv.x += direction * u_texelStep.x;
		if (sampleHorizontal(uv) < u_searchThreshold) break;
		distance += 1.0;
	}
	return distance;
}

void main() {
	vec4 edge = texture2D(u_texture, v_texCoord);
	float leftWeight = 0.0;
	float topWeight = 0.0;
	float rightWeight = 0.0;
	float bottomWeight = 0.0;

	if (edge.r >= u_searchThreshold) {
		float upSpan = searchVertical(v_texCoord, -1.0);
		float downSpan = searchVertical(v_texCoord, 1.0);
		float spanWeight = clamp((upSpan + downSpan + 1.0) / " + totalSearchSpan + ", 0.0, 1.0);
		float blend = clamp(edge.r * mix(0.35, u_spanScale, spanWeight), 0.0, 0.9);
		if (edge.b < 0.5) leftWeight = blend;
		else rightWeight = blend;
	}

	if (edge.g >= u_searchThreshold) {
		float leftSpan = searchHorizontal(v_texCoord, -1.0);
		float rightSpan = searchHorizontal(v_texCoord, 1.0);
		float spanWeight = clamp((leftSpan + rightSpan + 1.0) / " + totalSearchSpan + ", 0.0, 1.0);
		float blend = clamp(edge.g * mix(0.35, u_spanScale, spanWeight), 0.0, 0.9);
		if (edge.a < 0.5) topWeight = blend;
		else bottomWeight = blend;
	}

	float total = leftWeight + topWeight + rightWeight + bottomWeight;
	if (total > 1.0) {
		leftWeight /= total;
		topWeight /= total;
		rightWeight /= total;
		bottomWeight /= total;
	}

	gl_FragColor = vec4(leftWeight, topWeight, rightWeight, bottomWeight) * v_color;
}";
	}
}

private class SMAANeighborhoodBlendPassFilter extends FragmentFilter
{
	public var blendTexture:Texture;

	private var blendTextureInput:FilterTextureInput;
	private var textureInputs:Array<FilterTextureInput>;

	public function new()
	{
		super();
		blendTextureInput = new FilterTextureInput("u_blendTexture", Texture.sharedWhitePixel());
		textureInputs = [blendTextureInput];
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return [
			new FilterUniform("u_texelStep", FilterUniformType.FLOAT2, [1.0 / getCacheWidth(), 1.0 / getCacheHeight()])
		];
	}

	public override function getTextureInputs():Array<FilterTextureInput>
	{
		if (blendTexture == null)
		{
			return [];
		}

		blendTextureInput.setTexture(blendTexture);
		return textureInputs;
	}

	public override function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform sampler2D u_blendTexture;
uniform vec2 u_texelStep;

vec4 sampleScene(vec2 uv) {
	vec4 color = texture2D(u_texture, uv);
	// Blend coverage and color together in PMA space, including transparent edges.
	color.rgb = mix(color.rgb * color.a, color.rgb, u_texturePma);
	return color;
}

void main() {
	vec4 center = sampleScene(v_texCoord);
	vec4 weights = texture2D(u_blendTexture, v_texCoord);
	float total = weights.r + weights.g + weights.b + weights.a;
	if (total <= 0.0001) {
		gl_FragColor = center * v_color;
		return;
	}

	vec4 accum = center;
	if (weights.r > 0.0) accum += sampleScene(v_texCoord - vec2(u_texelStep.x, 0.0)) * weights.r;
	if (weights.g > 0.0) accum += sampleScene(v_texCoord - vec2(0.0, u_texelStep.y)) * weights.g;
	if (weights.b > 0.0) accum += sampleScene(v_texCoord + vec2(u_texelStep.x, 0.0)) * weights.b;
	if (weights.a > 0.0) accum += sampleScene(v_texCoord + vec2(0.0, u_texelStep.y)) * weights.a;

	gl_FragColor = (accum / (1.0 + total)) * v_color;
}";
	}
}
