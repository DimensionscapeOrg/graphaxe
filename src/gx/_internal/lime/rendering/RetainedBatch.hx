package gx._internal.lime.rendering;

import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLVertexArrayObject;
import gx.display.BlendMode;
import gx.rendering.SamplerState;
import gx.rendering.TextureHandle;
import gx.textures.Texture;
import gx.textures.TextureData;

class RetainedBatch
{
	public var blendMode(default, null):BlendMode;
	public var indexBuffer(default, null):GLBuffer;
	public var indexCount(default, null):Int;
	public var quadCount(default, null):Int;
	public var samplerState(default, null):SamplerState;
	public var textured(default, null):Bool;
	public var texture(default, null):Texture;
	public var textureHandle(default, null):TextureHandle;
	public var textureData(default, null):TextureData;
	public var texturePma(default, null):Bool;
	private var textureRevision:Int;
	private var textureWidth:Int;
	private var textureHeight:Int;
	private var textureMipMaps:Bool;
	public var vertexBuffer(default, null):GLBuffer;
	public var vertexArray(default, null):GLVertexArrayObject;

	public function new(blendMode:BlendMode, indexBuffer:GLBuffer, indexCount:Int, quadCount:Int, samplerState:SamplerState, textured:Bool, texture:Texture,
			textureHandle:TextureHandle, texturePma:Bool, vertexBuffer:GLBuffer, vertexArray:GLVertexArrayObject)
	{
		this.blendMode = blendMode;
		this.indexBuffer = indexBuffer;
		this.indexCount = indexCount;
		this.quadCount = quadCount;
		this.samplerState = samplerState;
		this.textured = textured;
		this.texture = texture;
		this.textureHandle = textureHandle;
		this.texturePma = texturePma;
		textureData = textured && texture != null ? texture.data : null;
		if (textureData != null)
		{
			textureRevision = textureData.contentRevision;
			textureWidth = textureData.width;
			textureHeight = textureData.height;
			textureMipMaps = textureData.usesMipMapping();
		}
		this.vertexBuffer = vertexBuffer;
		this.vertexArray = vertexArray;
	}

	/** CPU metadata only; native residency is checked by the owning render context. */
	public function isTextureCurrent():Bool
	{
		if (!textured) return true;
		var data = texture != null ? texture.data : null;
		return data != null && data == textureData && !data.disposed && data.contentRevision == textureRevision
			&& data.width == textureWidth && data.height == textureHeight && data.premultipliedAlpha == texturePma
			&& data.usesMipMapping() == textureMipMaps;
	}
}
