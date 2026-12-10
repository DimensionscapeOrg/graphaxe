package gx.display._internal;

import gx.filters.FilterTextureInput;
import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;
import gx.math.Rectangle;
import gx.textures.Texture;

/**
 * Draws a processed backdrop over an object's bounds: each fragment reads the backdrop where it lies on the target,
 * as the advanced blend composite does, then takes tint, saturation and rounded corners. One program for every
 * backdrop; its settings are uniforms.
 */
@:dox(hide)
@:graphaxeVulkanFragment("gx/_internal/lime/rendering/vulkan/shaders/filter_backdrop_present.frag.spv.b64")
class BackdropPresentFilter extends FragmentFilter
{
	private var backdropTexture:Texture;
	private var backdropRectUniform:FilterUniform;
	private var backdropUvRectUniform:FilterUniform;
	private var tintUniform:FilterUniform;
	private var shapeUniform:FilterUniform;
	private var quadUvRectUniform:FilterUniform;
	private var uniforms:Array<FilterUniform>;
	private var backdropInput:FilterTextureInput;
	private var textureInputs:Array<FilterTextureInput> = [];

	public function new()
	{
		super();
		backdropRectUniform = new FilterUniform("u_backdropRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]);
		backdropUvRectUniform = new FilterUniform("u_backdropUvRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]);
		tintUniform = new FilterUniform("u_tint", FilterUniformType.FLOAT4, [1.0, 1.0, 1.0, 0.0]);
		shapeUniform = new FilterUniform("u_shape", FilterUniformType.FLOAT4, [1.0, 1.0, 0.0, 1.0]);
		quadUvRectUniform = new FilterUniform("u_quadUvRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]);
		uniforms = [backdropRectUniform, backdropUvRectUniform, tintUniform, shapeUniform, quadUvRectUniform];
		backdropInput = new FilterTextureInput("u_backdropTexture", null, "u_backdropTexturePma");
	}

	/**
	 * `backdrop` holds the target's pixels in `backdropRect` (target coordinates, as `copyCurrentRenderTargetToTexture`
	 * reports them); `quad` is the texture the quad is drawn with, whose coordinates give the position in the object.
	 */
	public function configure(backdrop:Texture, backdropRect:Rectangle, quad:Texture, width:Float, height:Float, tint:Int, tintAlpha:Float,
			saturation:Float, cornerRadius:Float):Void
	{
		backdropTexture = backdrop;
		var rect = backdropRectUniform.values;
		rect[0] = backdropRect.x;
		rect[1] = backdropRect.y;
		rect[2] = backdropRect.width > 0.0 ? backdropRect.width : 1.0;
		rect[3] = backdropRect.height > 0.0 ? backdropRect.height : 1.0;
		var uv = backdropUvRectUniform.values;
		// Rows of a copy lie in memory as the fragments they came from are numbered, and v runs the other way
		uv[0] = backdrop.u1;
		uv[1] = backdrop.v2;
		uv[2] = backdrop.u2 - backdrop.u1;
		uv[3] = backdrop.v1 - backdrop.v2;
		var colour = tintUniform.values;
		colour[0] = ((tint >> 16) & 0xFF) / 255.0;
		colour[1] = ((tint >> 8) & 0xFF) / 255.0;
		colour[2] = (tint & 0xFF) / 255.0;
		colour[3] = tintAlpha;
		var shape = shapeUniform.values;
		shape[0] = width > 0.0 ? width : 1.0;
		shape[1] = height > 0.0 ? height : 1.0;
		shape[2] = Math.min(cornerRadius, Math.min(width, height) * 0.5);
		shape[3] = saturation;
		var quadUv = quadUvRectUniform.values;
		quadUv[0] = quad.u1;
		quadUv[1] = quad.v1;
		quadUv[2] = quad.u2 - quad.u1;
		quadUv[3] = quad.v2 - quad.v1;
	}

	public function clear():Void
	{
		backdropTexture = null;
	}

	public override function getUniforms():Array<FilterUniform>
	{
		return uniforms;
	}

	public override function getTextureInputs():Array<FilterTextureInput>
	{
		if (backdropTexture == null)
		{
			textureInputs.resize(0);
			return textureInputs;
		}
		backdropInput.setTexture(backdropTexture);
		if (textureInputs.length == 0) textureInputs.push(backdropInput);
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
uniform sampler2D u_backdropTexture;
uniform float u_backdropTexturePma;
uniform vec4 u_backdropRect;
uniform vec4 u_backdropUvRect;
uniform vec4 u_tint;
// width, height, corner radius, saturation
uniform vec4 u_shape;
uniform vec4 u_quadUvRect;

void main() {
	vec2 backdropCoord = clamp((gl_FragCoord.xy - u_backdropRect.xy) / u_backdropRect.zw, 0.0, 1.0);
	vec4 backdrop = texture2D(u_backdropTexture, u_backdropUvRect.xy + backdropCoord * u_backdropUvRect.zw);
	backdrop.rgb = mix(backdrop.rgb * backdrop.a, backdrop.rgb, u_backdropTexturePma);
	float grey = dot(backdrop.rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 colour = clamp(mix(vec3(grey), backdrop.rgb, u_shape.w), 0.0, backdrop.a);
	// The tint lies over the backdrop, so it shows where nothing was drawn behind, as a background colour would
	vec4 glass = vec4(colour, backdrop.a) * (1.0 - u_tint.a) + vec4(u_tint.rgb, 1.0) * u_tint.a;
	// The corners: distance outside a rounded rectangle, in the object's pixels (the same either way up)
	vec2 local = abs((v_texCoord - u_quadUvRect.xy) / u_quadUvRect.zw - 0.5) * u_shape.xy;
	vec2 corner = local - (u_shape.xy * 0.5 - vec2(u_shape.z));
	float outside = length(max(corner, 0.0)) - u_shape.z;
	float coverage = u_shape.z > 0.0 ? clamp(0.5 - outside, 0.0, 1.0) : 1.0;
	gl_FragColor = glass * coverage * v_color;
}";
	}
}
