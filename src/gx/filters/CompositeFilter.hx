package gx.filters;
import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.math.Point;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Filter that composites up to four textured layers with configurable offsets and modes.
 */
class CompositeFilter extends FragmentFilter
{
	private var layers:Array<CompositeLayer>;
	private var activeBaseTexture:Texture;
	private var passScaleFactor:Float = 1.0;

	/**
	 * Creates a composite filter with a fixed number of layers.
	 *
	 * @throws ArgumentError If `numLayers` is outside the supported `1..4` range.
	 */
	public function new(numLayers:Int = 4)
	{
		super();

		if (numLayers < 1 || numLayers > 4)
		{
			throw new ArgumentError("CompositeFilter supports between 1 and 4 layers.");
		}

		layers = [];
		for (index in 0...numLayers)
		{
			layers.push(new CompositeLayer());
		}
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		passScaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		activeBaseTexture = layers[0].texture != null ? layers[0].texture : input;
		return super.process(context, runtime, activeBaseTexture, width, height);
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		activeBaseTexture = null;

		if (layers[0].texture != null)
		{
			return null;
		}

		passScaleFactor = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		return super.getDirectPass(runtime, width, height);
	}

	/** @inheritDoc */
	public override function getProgramKey():String
	{
		return buildProgramKey(null);
	}

	private function buildProgramKey(activeLayers:Null<Int>):String
	{
		var key = super.getProgramKey();
		for (index in 0...layers.length)
		{
			var layer = layers[index];
			key += ":" + index
				+ ":" + (isShaderLayerActive(index, activeLayers) ? "tex" : "none")
				+ ":" + layer.mode
				+ ":" + (layer.replaceColor ? "replace" : "tint")
				+ ":" + (layer.invertAlpha ? "invert" : "normal");
		}
		return key;
	}

	private function isShaderLayerActive(index:Int, activeLayers:Null<Int>):Bool
	{
		return activeLayers == null ? layers[index].texture != null : (activeLayers & (1 << index)) != 0;
	}

	// Drop shadow supplies its transient second input only during processing. Describe
	// that same shader without allocating a dummy texture or mutating layer ownership.
	@:allow(gx.filters.DropShadowFilter)
	private function shaderVariantForLayers(activeLayers:Int):gx.rendering.UiShaderVariant
	{
		var count = 1;
		for (index in 1...layers.length) if (isShaderLayerActive(index, activeLayers)) count++;
		return gx.rendering.UiShaderVariant.filterProgram(buildProgramKey(activeLayers), getVertexShaderSource(),
			buildFragmentShaderSource(activeLayers), usesDefaultVertexShaderSource(), count);
	}

	/** @inheritDoc */
	public override function getUniforms():Array<FilterUniform>
	{
		var result:Array<FilterUniform> = [];
		var baseTexture = activeBaseTexture;
		if (baseTexture == null)
		{
			result.push(new FilterUniform("u_baseUvRect", FilterUniformType.FLOAT4, [0.0, 0.0, 1.0, 1.0]));
		}
		else
		{
			result.push(new FilterUniform("u_baseUvRect", FilterUniformType.FLOAT4, [
				baseTexture.u1,
				baseTexture.v1,
				baseTexture.u2 - baseTexture.u1,
				baseTexture.v2 - baseTexture.v1
			]));
		}

		for (index in 0...layers.length)
		{
			var layer = layers[index];
			var active = index == 0 || layer.texture != null;
			result.push(new FilterUniform("u_layer" + index + "Flags", FilterUniformType.FLOAT4, [
				active ? 1.0 : 0.0,
				compositeModeID(layer.mode),
				layer.replaceColor ? 1.0 : 0.0,
				layer.invertAlpha ? 1.0 : 0.0
			]));
			if (!active) continue;

			var offsetY = layer.y;
			if (layer.texture != null && layer.texture.data != null && layer.texture.data.isStoredBottomUp())
			{
				offsetY = -offsetY;
			}

			var offsetTexture = layer.texture != null ? layer.texture : baseTexture;
			var offsetScale = offsetTexture != null ? offsetTexture.scale : 1.0;
			var offsetXUv = offsetTexture != null && offsetTexture.data != null && offsetTexture.data.width > 0
				? (layer.x * offsetScale) / offsetTexture.data.width
				: 0.0;
			var offsetYUv = offsetTexture != null && offsetTexture.data != null && offsetTexture.data.height > 0
				? (offsetY * offsetScale) / offsetTexture.data.height
				: 0.0;

			result.push(new FilterUniform("u_layer" + index + "Offset", FilterUniformType.FLOAT2, [
				offsetXUv,
				offsetYUv
			]));
			result.push(new FilterUniform("u_layer" + index + "Color", FilterUniformType.FLOAT4, [
				((layer.color >> 16) & 0xFF) / 255.0,
				((layer.color >> 8) & 0xFF) / 255.0,
				(layer.color & 0xFF) / 255.0,
				layer.alpha
			]));

			if (index > 0 && layer.texture != null)
			{
				result.push(new FilterUniform("u_layer" + index + "UvRect", FilterUniformType.FLOAT4, [
					layer.texture.u1,
					layer.texture.v1,
					layer.texture.u2 - layer.texture.u1,
					layer.texture.v2 - layer.texture.v1
				]));
			}
		}

		return result;
	}

	public override function getTextureInputs():Array<FilterTextureInput>
	{
		var inputs:Array<FilterTextureInput> = [];

		for (index in 1...layers.length)
		{
			var layer = layers[index];
			if (layer.texture == null) continue;

			inputs.push(new FilterTextureInput("u_layer" + index + "Texture", layer.texture, "u_layer" + index + "TexturePma"));
		}

		return inputs;
	}

	/** @inheritDoc */
	public override function getFragmentShaderSource():String
	{
		return buildFragmentShaderSource(null);
	}

	private function buildFragmentShaderSource(activeLayers:Null<Int>):String
	{
		var lines:Array<String> = [
			"#ifdef GL_ES",
			"precision mediump float;",
			"#endif",
			"varying vec2 v_texCoord;",
			"varying vec4 v_color;",
			"uniform sampler2D u_texture;",
			"uniform float u_texturePma;",
			"uniform vec4 u_baseUvRect;"
		];

		for (index in 0...layers.length)
		{
			var layer = layers[index];
			if (index != 0 && !isShaderLayerActive(index, activeLayers)) continue;

			lines.push("uniform vec2 u_layer" + index + "Offset;");
			lines.push("uniform vec4 u_layer" + index + "Color;");

			if (index > 0)
			{
				lines.push("uniform sampler2D u_layer" + index + "Texture;");
				lines.push("uniform float u_layer" + index + "TexturePma;");
				lines.push("uniform vec4 u_layer" + index + "UvRect;");
			}
		}

		lines.push("");
		lines.push("vec4 sampleColor(sampler2D sampler, vec2 uv, float texturePma) {");
		lines.push("	vec4 sample = texture2D(sampler, uv);");
		lines.push("	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, texturePma);");
		lines.push("	return sample;");
		lines.push("}");
		lines.push("");
		lines.push("vec2 remapCompositeUv(vec2 baseUv, vec4 baseRect, vec4 layerRect) {");
		lines.push("	vec2 localUv = (baseUv - baseRect.xy) / baseRect.zw;");
		lines.push("	return layerRect.xy + localUv * layerRect.zw;");
		lines.push("}");
		lines.push("");
		lines.push("void main() {");

		appendLayerSample(lines, "result", 0, "u_texture", "u_texturePma");

		for (index in 1...layers.length)
		{
			var layer = layers[index];
			if (!isShaderLayerActive(index, activeLayers)) continue;

			var layerVar = "layer" + index;
			appendLayerSample(lines, layerVar, index, "u_layer" + index + "Texture", "u_layer" + index + "TexturePma");
			appendComposite(lines, layerVar, layer.mode);
		}

		lines.push("	gl_FragColor = clamp(result * v_color, 0.0, 1.0);");
		lines.push("}");
		return lines.join("\n");
	}

	/** @inheritDoc */
	public override function getPaddingLeft():Float
	{
		var padding = 0.0;
		for (index in 0...layers.length)
		{
			var layer = layers[index];
			if (index != 0 && layer.texture == null) continue;
			if (layer.x < 0.0 && -layer.x > padding) padding = -layer.x;
		}
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingRight():Float
	{
		var padding = 0.0;
		for (index in 0...layers.length)
		{
			var layer = layers[index];
			if (index != 0 && layer.texture == null) continue;
			if (layer.x > padding) padding = layer.x;
		}
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingTop():Float
	{
		var padding = 0.0;
		for (index in 0...layers.length)
		{
			var layer = layers[index];
			if (index != 0 && layer.texture == null) continue;
			if (layer.y < 0.0 && -layer.y > padding) padding = -layer.y;
		}
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingBottom():Float
	{
		var padding = 0.0;
		for (index in 0...layers.length)
		{
			var layer = layers[index];
			if (index != 0 && layer.texture == null) continue;
			if (layer.y > padding) padding = layer.y;
		}
		return padding;
	}

	/** Returns the current offset of a layer. */
	public function getOffsetAt(layerID:Int, ?out:Point):Point
	{
		var layer = getLayerAt(layerID);
		if (out == null) out = new Point();
		return out.setTo(layer.x, layer.y);
	}

	/** Sets the offset of a layer. */
	public function setOffsetAt(layerID:Int, x:Float, y:Float, invalidate:Bool = true):Void
	{
		var layer = getLayerAt(layerID);
		if (layer.x == x && layer.y == y) return;
		layer.x = x;
		layer.y = y;
		if (invalidate) setRequiresRedraw();
	}

	/** Returns the texture assigned to a layer. */
	public function getTextureAt(layerID:Int):Texture
	{
		return getLayerAt(layerID).texture;
	}

	/** Assigns the texture for a layer. */
	public function setTextureAt(layerID:Int, texture:Texture, invalidate:Bool = true):Void
	{
		var layer = getLayerAt(layerID);
		if (layer.texture == texture) return;
		layer.texture = texture;
		if (invalidate) setRequiresRedraw();
	}

	/** Returns the tint color of a layer. */
	public function getColorAt(layerID:Int):Int
	{
		return getLayerAt(layerID).color;
	}

	/** Sets the tint color and replacement mode for a layer. */
	public function setColorAt(layerID:Int, color:Int, replace:Bool = false, invalidate:Bool = true):Void
	{
		var layer = getLayerAt(layerID);
		var changed = layer.color != color || layer.replaceColor != replace;
		layer.color = color;
		layer.replaceColor = replace;
		if (changed && invalidate) setRequiresRedraw();
	}

	/** Returns whether the layer uses replace-color mode. */
	public function getReplaceColorAt(layerID:Int):Bool
	{
		return getLayerAt(layerID).replaceColor;
	}

	/** Returns the alpha multiplier of a layer. */
	public function getAlphaAt(layerID:Int):Float
	{
		return getLayerAt(layerID).alpha;
	}

	/** Sets the alpha multiplier of a layer. */
	public function setAlphaAt(layerID:Int, alpha:Float, invalidate:Bool = true):Void
	{
		var layer = getLayerAt(layerID);
		if (layer.alpha == alpha) return;
		layer.alpha = alpha;
		if (invalidate) setRequiresRedraw();
	}

	/** Returns the composite mode of a layer. */
	public function getModeAt(layerID:Int):String
	{
		return getLayerAt(layerID).mode;
	}

	/** Sets the composite mode of a layer. */
	public function setModeAt(layerID:Int, mode:String, invalidate:Bool = true):Void
	{
		if (!CompositeMode.isValid(mode))
		{
			mode = CompositeMode.NORMAL;
		}

		var layer = getLayerAt(layerID);
		if (layer.mode == mode) return;
		layer.mode = mode;
		if (invalidate) setRequiresRedraw();
	}

	/** Returns whether alpha is inverted before compositing for a layer. */
	public function getInvertAlphaAt(layerID:Int):Bool
	{
		return getLayerAt(layerID).invertAlpha;
	}

	/** Sets whether alpha is inverted before compositing for a layer. */
	public function setInvertAlphaAt(layerID:Int, value:Bool = true, invalidate:Bool = true):Void
	{
		var layer = getLayerAt(layerID);
		if (layer.invertAlpha == value) return;
		layer.invertAlpha = value;
		if (invalidate) setRequiresRedraw();
	}

	/** Number of configured composite layers. */
	public var numLayers(get, never):Int;

	private function get_numLayers():Int
	{
		return layers.length;
	}

	private function getLayerAt(layerID:Int):CompositeLayer
	{
		if (layerID < 0 || layerID >= layers.length)
		{
			throw new LookupError("Invalid composite layer index: " + layerID);
		}

		return layers[layerID];
	}

	private function appendLayerSample(lines:Array<String>, variableName:String, layerIndex:Int, samplerName:String, pmaUniformName:String):Void
	{
		var layer = layers[layerIndex];
		if (layerIndex == 0)
		{
			lines.push("	vec4 " + variableName + " = sampleColor(" + samplerName + ", v_texCoord - u_layer" + layerIndex + "Offset, " + pmaUniformName + ");");
		}
		else
		{
			lines.push("	vec2 " + variableName + "Uv = remapCompositeUv(v_texCoord, u_baseUvRect, u_layer" + layerIndex + "UvRect) - u_layer" + layerIndex + "Offset;");
			lines.push("	vec4 " + variableName + " = sampleColor(" + samplerName + ", " + variableName + "Uv, " + pmaUniformName + ");");
		}

		if (layer.replaceColor)
		{
			var alphaSource = layer.invertAlpha ? "(1.0 - " + variableName + ".a)" : variableName + ".a";
			lines.push("	float " + variableName + "Alpha = clamp(" + alphaSource + " * u_layer" + layerIndex + "Color.a, 0.0, 1.0);");
			lines.push("	" + variableName + " = vec4(u_layer" + layerIndex + "Color.rgb * " + variableName + "Alpha, " + variableName + "Alpha);");
		}
		else
		{
			lines.push("	" + variableName + " *= vec4(u_layer" + layerIndex + "Color.rgb * u_layer" + layerIndex + "Color.a, u_layer" + layerIndex + "Color.a);");
		}
	}

	private function appendComposite(lines:Array<String>, layerVar:String, mode:String):Void
	{
		switch (mode)
		{
			case CompositeMode.INSIDE:
				lines.push("	result = " + layerVar + " * result.a + result * (1.0 - " + layerVar + ".a);");
			case CompositeMode.INSIDE_KNOCKOUT:
				lines.push("	result = " + layerVar + " * result.a;");
			case CompositeMode.OUTSIDE:
				lines.push("	result = result + " + layerVar + " * (1.0 - result.a);");
			case CompositeMode.OUTSIDE_KNOCKOUT:
				lines.push("	result = " + layerVar + " * (1.0 - result.a);");
			case CompositeMode.NORMAL:
				lines.push("	result = " + layerVar + " + result * (1.0 - " + layerVar + ".a);");
			default:
				lines.push("	result = " + layerVar + " + result * (1.0 - " + layerVar + ".a);");
		}
	}

	private static function compositeModeID(mode:String):Float
	{
		return switch (mode)
		{
			case CompositeMode.INSIDE:
				1.0;
			case CompositeMode.INSIDE_KNOCKOUT:
				2.0;
			case CompositeMode.OUTSIDE:
				3.0;
			case CompositeMode.OUTSIDE_KNOCKOUT:
				4.0;
			default:
				0.0;
		}
	}
}

private class CompositeLayer
{
	public var alpha:Float = 1.0;
	public var color:Int = 0xFFFFFF;
	public var invertAlpha:Bool = false;
	public var mode:String = CompositeMode.NORMAL;
	public var replaceColor:Bool = false;
	public var texture:Texture = null;
	public var x:Float = 0.0;
	public var y:Float = 0.0;

	public function new() {}
}
