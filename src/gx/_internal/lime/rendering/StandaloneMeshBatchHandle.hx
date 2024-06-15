package gx._internal.lime.rendering;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;

class StandaloneMeshBatchHandle
{
	public var contextGeneration:Int;
	public var contextToken:Int;
	public var indexBuffer:GLBuffer;
	public var indexCapacity:Int;
	public var indexRevision:Int;
	public var vertexBuffer:GLBuffer;
	public var vertexFloatCapacity:Int;
	public var vertexRevision:Int;
	public var geometryStream = new gx.rendering.GeometryStream();

	public function new(contextToken:Int, contextGeneration:Int)
	{
		this.contextToken = contextToken;
		this.contextGeneration = contextGeneration;
		vertexBuffer = null;
		indexBuffer = null;
		vertexFloatCapacity = 0;
		indexCapacity = 0;
		vertexRevision = -1;
		indexRevision = -1;
	}

	public function dispose():Void
	{
		geometryStream.invalidate();
		if (vertexBuffer != null)
		{
			try
			{
				GL.deleteBuffer(vertexBuffer);
			}
			catch (_:Dynamic) {}
			vertexBuffer = null;
		}

		if (indexBuffer != null)
		{
			try
			{
				GL.deleteBuffer(indexBuffer);
			}
			catch (_:Dynamic) {}
			indexBuffer = null;
		}

		vertexFloatCapacity = 0;
		indexCapacity = 0;
		vertexRevision = -1;
		indexRevision = -1;
	}

	public function matchesContext(contextToken:Int, contextGeneration:Int):Bool
	{
		var ret:Bool = this.contextToken == contextToken && this.contextGeneration == contextGeneration;
		return ret;
	}

	public function resetForContext(contextToken:Int, contextGeneration:Int):Void
	{
		// Release any driver objects that still belong to the previous context before
		// we start caching buffers for the new one.
		dispose();
		this.contextToken = contextToken;
		this.contextGeneration = contextGeneration;
	}
}
