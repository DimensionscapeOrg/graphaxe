package gx.display._internal;

import haxe.ds.StringMap;
import gx.display.BlendMode;
import gx.errors.ArgumentError;
import gx.filters.FilterTextureInput;
import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;
import gx.math.Rectangle;
#if lime_vulkan
import gx.rendering.ShaderUniform;
import gx.rendering.ShaderUniformType;
import gx.rendering.VulkanShaderArtifact;
#end
import gx.textures.Texture;

@:dox(hide)
class BackdropCompositeFilter extends FragmentFilter
{
	private static var fragmentShaderCache:StringMap<String> = new StringMap();
	private static var programKeyCache:StringMap<String> = new StringMap();

	private var backdropRect:Rectangle = new Rectangle();
	private var backdropRectUniform:FilterUniform;
	private var backdropTextureInput:FilterTextureInput;
	private var backdropUvRectUniform:FilterUniform;
	private var backdropTexture:Texture = null;
	private var textureInputs:Array<FilterTextureInput>;
	private var mode:BlendMode = BlendMode.NORMAL;
	private var programKey:String;
	private var uniforms:Array<FilterUniform>;

	public function new()
	{
		super();
		backdropRectUniform = new FilterUniform("u_backdropRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]);
		backdropUvRectUniform = new FilterUniform("u_backdropUvRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]);
		backdropTextureInput = new FilterTextureInput("u_backdropTexture", null, "u_backdropTexturePma");
		uniforms = [backdropRectUniform, backdropUvRectUniform];
		textureInputs = [];
		programKey = resolveProgramKey(BlendMode.NORMAL);
	}

	public function configure(mode:BlendMode, backdropTexture:Texture, backdropRect:Rectangle):Void
	{
		if (mode == null) mode = BlendMode.NORMAL;
		if (!BlendMode.isValid(mode))
		{
			throw new ArgumentError("Invalid blend mode: " + mode);
		}
		if (!BlendMode.requiresBackdrop(mode))
		{
			throw new ArgumentError("Backdrop composite filter requires an advanced blend mode: " + mode);
		}

		this.mode = mode;
		this.backdropTexture = backdropTexture;
		programKey = resolveProgramKey(mode);
		if (backdropRect != null) this.backdropRect.copyFrom(backdropRect);
		else this.backdropRect.setTo(0.0, 0.0, 1.0, 1.0);
	}

	public function clearBackdrop():Void
	{
		backdropTexture = null;
		backdropRect.setTo(0.0, 0.0, 1.0, 1.0);
		mode = BlendMode.NORMAL;
		programKey = resolveProgramKey(BlendMode.NORMAL);
	}

	public override function getProgramKey():String
	{
		return programKey;
	}

	private function resolveProgramKey(mode:BlendMode):String
	{
		var key = cast mode;
		var resolved = programKeyCache.get(key);
		if (resolved == null)
		{
			resolved = super.getProgramKey() + ":" + mode;
			programKeyCache.set(key, resolved);
		}
		return resolved;
	}

	public override function getUniforms():Array<FilterUniform>
	{
		var rectValues = backdropRectUniform.values;
		rectValues[0] = backdropRect.x;
		rectValues[1] = backdropRect.y;
		rectValues[2] = backdropRect.width > 0.0 ? backdropRect.width : 1.0;
		rectValues[3] = backdropRect.height > 0.0 ? backdropRect.height : 1.0;

		var uvValues = backdropUvRectUniform.values;
		if (backdropTexture != null)
		{
			// Rows of a copy lie in memory as the fragments they came from are numbered, and v runs the other way
			uvValues[0] = backdropTexture.u1;
			uvValues[1] = backdropTexture.v2;
			uvValues[2] = backdropTexture.u2 - backdropTexture.u1;
			uvValues[3] = backdropTexture.v1 - backdropTexture.v2;
		}
		else
		{
			uvValues[0] = 0.0;
			uvValues[1] = 0.0;
			uvValues[2] = 1.0;
			uvValues[3] = 1.0;
		}

		return uniforms;
	}

	public override function getTextureInputs():Array<FilterTextureInput>
	{
		if (backdropTexture == null)
		{
			textureInputs.resize(0);
			return textureInputs;
		}

		backdropTextureInput.setTexture(backdropTexture);
		if (textureInputs.length == 0) textureInputs.push(backdropTextureInput);
		return textureInputs;
	}

	public override function getFragmentShaderSource():String
	{
		var key = cast mode;
		var shader = fragmentShaderCache.get(key);
		if (shader == null)
		{
			shader = buildFragmentShader(mode);
			fragmentShaderCache.set(key, shader);
		}
		return shader;
	}

	#if lime_vulkan
	private static var vulkanArtifacts:StringMap<VulkanShaderArtifact> = new StringMap();
	private static var vulkanProgram:haxe.io.Bytes;

	/** One program for all of them, which finds the mode in a uniform. */
	public override function getVulkanShaderArtifact():VulkanShaderArtifact
	{
		var artifact = vulkanArtifacts.get(cast mode);
		if (artifact == null)
		{
			if (vulkanProgram == null)
			{
				vulkanProgram = VulkanShaderArtifact.embedBase64("gx/_internal/lime/rendering/vulkan/shaders/filter_backdrop_composite.frag.spv.b64");
			}
			var one = ShaderUniformType.FLOAT1, four = ShaderUniformType.FLOAT4;
			artifact = new VulkanShaderArtifact(vulkanProgram, [
				new ShaderUniform("u_texturePma", one, [0.0]), new ShaderUniform("u_backdropTexturePma", one, [0.0]),
				new ShaderUniform("u_backdropRect", four, [0.0, 0.0, 1.0, 1.0]), new ShaderUniform("u_backdropUvRect", four, [0.0, 0.0, 1.0, 1.0]),
				new ShaderUniform("u_mode", one, [MODES.indexOf(mode)]), new ShaderUniform("flip_u_texture", one, [0.0]),
				new ShaderUniform("flip_u_backdropTexture", one, [0.0])
			], ["u_backdropTexture"]);
			vulkanArtifacts.set(cast mode, artifact);
		}
		return artifact;
	}
	#end

	/** In the order `u_mode` counts them. */
	private static final MODES:Array<BlendMode> = [
		BlendMode.OVERLAY, BlendMode.HARDLIGHT, BlendMode.DIFFERENCE, BlendMode.INVERT, BlendMode.EXCLUSION, BlendMode.SOFTLIGHT, BlendMode.COLOR_DODGE,
		BlendMode.COLOR_BURN
	];

	/** Without a mode it is one for all of them, which takes the mode from `u_mode`. */
	private static function buildFragmentShader(mode:Null<BlendMode>):String
	{
		var lines = [
			"#ifdef GL_ES",
			"precision mediump float;",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"uniform sampler2D u_texture;",
			"uniform float u_texturePma;",
			"uniform sampler2D u_backdropTexture;",
			"uniform float u_backdropTexturePma;",
			"uniform vec4 u_backdropRect;",
			"uniform vec4 u_backdropUvRect;",
			mode == null ? "uniform float u_mode;" : "",
			"",
			"vec4 sampleTexture(sampler2D sampler, vec2 uv, float texturePma) {",
			"	vec4 sample = texture2D(sampler, uv);",
			"	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, texturePma);",
			"	return sample;",
			"}",
			"",
			"vec3 unpremultiply(vec4 color) {",
			"	return color.a > 0.00001 ? color.rgb / color.a : vec3(0.0);",
			"}",
			"",
			"float softLightCurve(float value) {",
			"	return value <= 0.25 ? ((16.0 * value - 12.0) * value + 4.0) * value : sqrt(value);",
			"}",
			"",
			"vec3 blendOverlay(vec3 backdrop, vec3 source) {",
			"	return mix(2.0 * backdrop * source, 1.0 - 2.0 * (1.0 - backdrop) * (1.0 - source), step(vec3(0.5), backdrop));",
			"}",
			"",
			"vec3 blendHardLight(vec3 backdrop, vec3 source) {",
			"	return mix(2.0 * backdrop * source, 1.0 - 2.0 * (1.0 - backdrop) * (1.0 - source), step(vec3(0.5), source));",
			"}",
			"",
			"vec3 blendExclusion(vec3 backdrop, vec3 source) {",
			"	return backdrop + source - 2.0 * backdrop * source;",
			"}",
			"",
			"vec3 blendSoftLight(vec3 backdrop, vec3 source) {",
			"	vec3 first = backdrop - (1.0 - 2.0 * source) * backdrop * (1.0 - backdrop);",
			"	vec3 curve = vec3(softLightCurve(backdrop.r), softLightCurve(backdrop.g), softLightCurve(backdrop.b));",
			"	vec3 second = backdrop + (2.0 * source - 1.0) * (curve - backdrop);",
			"	return mix(first, second, step(vec3(0.5), source));",
			"}",
			"",
			"vec3 blendColorDodge(vec3 backdrop, vec3 source) {",
			"	vec3 denom = max(vec3(0.00001), 1.0 - source);",
			"	return clamp(backdrop / denom, 0.0, 1.0);",
			"}",
			"",
			"vec3 blendColorBurn(vec3 backdrop, vec3 source) {",
			"	vec3 denom = max(vec3(0.00001), source);",
			"	return 1.0 - clamp((1.0 - backdrop) / denom, 0.0, 1.0);",
			"}",
			"",
			"vec3 applyBlend(vec3 backdrop, vec3 source) {",
			mode != null ? "	return " + buildBlendExpression(mode) + ";" : [for (index in 0...MODES.length) "	if (u_mode < " + index + ".5) return "
				+ buildBlendExpression(MODES[index]) + ";"].join("\n") + "\n	return source;",
			"}",
			"",
			"void main() {",
			"	vec4 sourceColor = sampleTexture(u_texture, v_texCoord, u_texturePma) * v_color;",
			"	vec2 backdropCoord = clamp((gl_FragCoord.xy - u_backdropRect.xy) / u_backdropRect.zw, 0.0, 1.0);",
			"	vec2 backdropUv = u_backdropUvRect.xy + backdropCoord * u_backdropUvRect.zw;",
			"	vec4 backdropColor = sampleTexture(u_backdropTexture, backdropUv, u_backdropTexturePma);",
			"	float sourceAlpha = clamp(sourceColor.a, 0.0, 1.0);",
			"	float backdropAlpha = clamp(backdropColor.a, 0.0, 1.0);",
			"	vec3 sourceStraight = unpremultiply(sourceColor);",
			"	vec3 backdropStraight = unpremultiply(backdropColor);",
			"	vec3 blended = clamp(applyBlend(backdropStraight, sourceStraight), 0.0, 1.0);",
			"	float outAlpha = sourceAlpha + backdropAlpha * (1.0 - sourceAlpha);",
			"	vec3 outRgb = (1.0 - sourceAlpha) * backdropColor.rgb",
			"		+ (1.0 - backdropAlpha) * sourceColor.rgb",
			"		+ sourceAlpha * backdropAlpha * blended;",
			"	gl_FragColor = vec4(clamp(outRgb, 0.0, outAlpha), outAlpha);",
			"}"
		];

		return lines.join("\n");
	}

	private static function buildBlendExpression(mode:BlendMode):String
	{
		return switch (mode)
		{
			case BlendMode.OVERLAY:
				"blendOverlay(backdrop, source)";
			case BlendMode.HARDLIGHT:
				"blendHardLight(backdrop, source)";
			case BlendMode.DIFFERENCE:
				"abs(backdrop - source)";
			case BlendMode.INVERT:
				"1.0 - backdrop";
			case BlendMode.EXCLUSION:
				"blendExclusion(backdrop, source)";
			case BlendMode.SOFTLIGHT:
				"blendSoftLight(backdrop, source)";
			case BlendMode.COLOR_DODGE:
				"blendColorDodge(backdrop, source)";
			case BlendMode.COLOR_BURN:
				"blendColorBurn(backdrop, source)";
			case BlendMode.NORMAL:
				"source";
			default:
				"source";
		}
	}
}
