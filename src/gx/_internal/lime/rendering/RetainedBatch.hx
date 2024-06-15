package gx._internal.lime.rendering;

import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLVertexArrayObject;
import gx.display.BlendMode;
import gx.rendering.SamplerState;
import gx.rendering.TextureHandle;
import gx.textures.Texture;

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
	public var texturePma(default, null):Bool;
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
		this.vertexBuffer = vertexBuffer;
		this.vertexArray = vertexArray;
	}
}
