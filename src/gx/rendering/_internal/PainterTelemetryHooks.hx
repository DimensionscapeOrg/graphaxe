package gx.rendering._internal;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.rendering.BatchProcessor;
import gx.rendering.Material;
import gx.rendering.RenderStats;
import gx.rendering._internal.RenderBatchTextureTelemetry;
import gx.textures.Texture;

@:dox(hide)
#if telemetry
class PainterTelemetryHooks
{
	private var capture:gx.rendering.RenderTelemetryCapture;
	private var detailCaptureEnabled:Bool = false;

	public function new()
	{
		capture = new gx.rendering.RenderTelemetryCapture();
	}

	public inline function setDetailCapture(enabled:Bool):Void
	{
		detailCaptureEnabled = enabled;
	}

	public inline function beginFrame(stats:RenderStats, batchProcessor:BatchProcessor):Void
	{
		if (!detailCaptureEnabled)
		{
			stats.batchGroups.resize(0);
			batchProcessor.endTelemetryCapture();
			return;
		}

		capture.reset();
		batchProcessor.beginTelemetryCapture(capture);
	}

	public inline function endFrame(stats:RenderStats, batchProcessor:BatchProcessor):Void
	{
		if (detailCaptureEnabled)
		{
			stats.batchGroups = capture.copyGroups();
			batchProcessor.endTelemetryCapture();
		}
		else
		{
			stats.batchGroups.resize(0);
		}
	}

	public function withObject<T>(object:DisplayObject, depth:Int, callback:Void->T):T
	{
		if (!detailCaptureEnabled) return callback();

		capture.pushObject(object, depth);
		var caughtError:Dynamic = null;
		var result:T = null;
		try
		{
			result = callback();
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}
		capture.popObject();
		if (caughtError != null) throw caughtError;
		return result;
	}

	public inline function recordDirectGroup(kind:String, blendMode:BlendMode, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			material:Material, ?texture:Texture, ?textures:Array<Texture>, ?detail:String):Void
	{
		if (!detailCaptureEnabled) return;

		var textureItems:Array<RenderBatchTextureTelemetry> = [];
		if (textures != null)
		{
			for (candidate in textures)
			{
				var info = gx.rendering.RenderTelemetryCapture.captureTexture(candidate);
				if (info != null) textureItems.push(info);
			}
		}
		else if (texture != null)
		{
			var info = gx.rendering.RenderTelemetryCapture.captureTexture(texture);
			if (info != null) textureItems.push(info);
		}

		capture.recordDirectGroup(kind, "DIRECT", blendMode, quadCount, vertexCount, indexCount, projected,
			gx.rendering.RenderTelemetryCapture.describeMaterial(material), textureItems != null && textureItems.length > 0 ? textureItems.length : 0,
			textureItems != null && textureItems.length > 0 ? textureItems.length : 0, null, textureItems, detail);
	}

	public inline function recordOpaqueDirectGroup(kind:String, blendMode:BlendMode, quadCount:Int, detail:String):Void
	{
		if (!detailCaptureEnabled) return;
		capture.recordDirectGroup(kind, "DIRECT", blendMode, quadCount, quadCount * 4, quadCount * 6, false, "opaque", 0, 0, null, [], detail);
	}

	public static function describeClassInstance(value:Dynamic, fallback:String):String
	{
		if (value == null) return fallback;
		var cls = Type.getClass(value);
		var className = cls != null ? Type.getClassName(cls) : null;
		if (className == null || className.length == 0) return fallback;
		var lastDot = className.lastIndexOf(".");
		return lastDot >= 0 ? className.substr(lastDot + 1) : className;
	}
}
#else
class PainterTelemetryHooks
{
	public function new() {}

	public inline function setDetailCapture(enabled:Bool):Void {}

	public inline function beginFrame(stats:RenderStats, batchProcessor:BatchProcessor):Void {}

	public inline function endFrame(stats:RenderStats, batchProcessor:BatchProcessor):Void {}

	public inline function withObject<T>(object:DisplayObject, depth:Int, callback:Void->T):T
	{
		return callback();
	}

	public inline function recordDirectGroup(kind:String, blendMode:BlendMode, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			material:Material, ?texture:Texture, ?textures:Array<Texture>, ?detail:String):Void {}

	public inline function recordOpaqueDirectGroup(kind:String, blendMode:BlendMode, quadCount:Int, detail:String):Void {}

	public static inline function describeClassInstance(value:Dynamic, fallback:String):String
	{
		return fallback;
	}
}
#end
