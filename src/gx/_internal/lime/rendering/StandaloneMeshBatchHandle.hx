package gx._internal.lime.rendering;

import lime.graphics.opengl.GLBuffer;
import gx.rendering.GLResourceOwner;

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
	private var resources:GLResourceOwner;

	public function new(contextToken:Int, contextGeneration:Int, resources:GLResourceOwner)
	{
		this.resources = resources;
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
				resources.deleteBuffer(vertexBuffer);
			}
			catch (_:Dynamic) {}
			vertexBuffer = null;
		}

		if (indexBuffer != null)
		{
			try
			{
				resources.deleteBuffer(indexBuffer);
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

	public function resetForContext(contextToken:Int, contextGeneration:Int, resources:GLResourceOwner):Void
	{
		// Release any driver objects that still belong to the previous context before
		// we start caching buffers for the new one.
		dispose();
		this.resources = resources;
		this.contextToken = contextToken;
		this.contextGeneration = contextGeneration;
	}
}
