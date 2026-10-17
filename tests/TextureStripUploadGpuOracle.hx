package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.TextureUploadSpec;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import haxe.io.Bytes;
import support.Ktx2Fixture;

/** Native oracle, called at a safe boundary through the existing application bridge. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.rendering.Painter)
class TextureStripUploadGpuOracle
{
	public static function run(runtime:GraphaxeRuntime):Dynamic
	{
		var gl:gx._internal.lime.rendering.GLRenderContext = cast runtime.context;
		var checks = 0, errors:Array<String> = [];
		function check(condition:Bool, label:String):Void { checks++; if (!condition) throw label; }
		function rejects(action:Void->Void, label:String):Void { var failed = false; try action() catch (_:Dynamic) failed = true; check(failed, label); }
		var target = runtime.createRenderTexture(16, 8);
		var root = new Sprite(); var image = new Image(Texture.fromKtx2Bytes(Ktx2Fixture.rgba()));
		image.textureSmoothing = gx.textures.TextureSmoothing.NONE; root.addChild(image); var eager = image.texture;
		var painter = new Painter(); var viewport = new gx.runtime.Viewport(0, 0, 16, 8, 1);
		function draw():gx.display.BitmapData
		{
			painter.renderToTarget(root, gl, target.renderTarget, 16, 8, new Matrix(), 1, 0x193547, 1, true);
			return gl.captureRenderTarget(target.renderTarget);
		}
		var reference:gx.display.BitmapData = null;
		var streamed:Texture = null;
		var queue:TextureUploadQueue = null;
		var stream:TextureStream = null;
		var sourcePath:String = null;
		try
		{
			reference = draw();
			var baseline = gl.getVideoMemoryBytes();
			var spec = new TextureUploadSpec(8, 4, new TextureOptions(1, false, false));
			var session = gl.beginTextureUpload(spec);
			check(gl.getVideoMemoryBytes() == baseline + 128, "allocation ledger includes hidden storage");
			rejects(function() session.finish(), "incomplete finish is rejected");
			var hidden:gx.textures.TextureData = null;
			for (data in gl.textureHandles.keys()) if (gl.textureHandles.get(data).uploadPending) hidden = data;
			check(hidden != null && hidden.pixels == null && hidden.uploadOnly, "unpublished storage retains no full pixels");
			rejects(function() gl.prepareTexture(new Texture(hidden, null, null, false)), "partial storage cannot be sampled");
			var bytes = Texture.fromKtx2Bytes(Ktx2Fixture.rgba());
			var staging = Bytes.alloc(40);
			gl.beginOffscreenPass(viewport, 0, 1, true, target.renderTarget);
			rejects(function() session.uploadRows(staging, 0, 1), "upload rejects active rendering");
			rejects(function() gl.beginTextureUpload(spec), "allocation rejects active rendering");
			rejects(function() session.cancel(), "cancellation rejects active rendering");
			gl.endOffscreenPass();
			for (row in 0...4)
			{
				staging.blit(4, bytes.data.pixels, row * 32, 32);
				session.uploadRows(staging, 4, 1);
				check(session.uploadedRows == row + 1, "each upload acknowledges one row");
			}
			bytes.dispose(); streamed = session.finish();
			check(streamed.data.pixels == null && streamed.data.uploadOnly, "finished storage is explicitly GPU-only");
			rejects(function() session.finish(), "ownership transfers only once");
			image.texture = streamed; var actual = draw();
			for (y in 0...8) for (x in 0...16) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "strip pixels and surrounding renderer state match eager load");
			actual.dispose(); image.texture = eager; streamed.dispose(); streamed = null;
			check(gl.getVideoMemoryBytes() == baseline, "completed allocation is released exactly once");
			session = gl.beginTextureUpload(spec); session.cancel(); session.cancel();
			check(gl.getVideoMemoryBytes() == baseline, "cancel releases pending allocation exactly once");
			session = gl.beginTextureUpload(spec); gl.invalidate();
			check(!session.valid, "generation change invalidates hidden storage");
			rejects(function() session.uploadRows(staging, 0, 1), "stale session cannot upload into replacement context");
			session.cancel(); session.cancel();
			var recovered = draw(); recovered.dispose();
			#if sys
			sourcePath = haxe.io.Path.join([Sys.getCwd(), ".tmp-strip-" + Std.string(Date.now().getTime()) + ".ktx2"]);
			sys.io.File.saveBytes(sourcePath, Ktx2Fixture.rgba());
			queue = new TextureUploadQueue(function() return gl, gl.isFrameActive, null, 32, 32, 512);
			var options = new TextureStreamOptions(0, 0, MANUAL, false); options.uploadQueue = queue;
			stream = new TextureStream(runtime.assets, options, runtime);
			var published = stream.addKtx2Level("native", sourcePath, 0); stream.request("native");
			root.x = 20; root.y = 150; image.texture = published; image.width = 8; image.height = 4;
			runtime.stage.addChild(root); runtime.render(); runtime.render(); runtime.render();
			check(runtime.painter.lastRenderedSceneRevision >= 0, "main scene has retained rendering evidence before publication");
			check(stream.getEntry("native").loadPath == "rgba8-strips", "native file selects bounded strip path");
			queue.advance(); check(stream.residentCount == 0, "allocation does not publish texture");
			for (i in 0...3) { check(queue.advance() == 32, "native source obeys one-row budget"); check(stream.residentCount == 0, "partial native file remains hidden"); }
			queue.advance(); check(stream.residentCount == 1 && published.data.pixels == null, "native file publishes without retained decoded pixels");
			check(runtime.painter.lastRenderedSceneRevision == -1, "publication invalidates retained main-scene commands");
			root.removeFromParent(); root.x = 0; root.y = 0;
			image.texture = published; actual = draw();
			for (y in 0...8) for (x in 0...16) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "native stream pixels match reference");
			actual.dispose();
			gl.invalidate(); queue.advance(); check(stream.residentCount == 0, "lost native backing returns to placeholder before rendering");
			for (i in 0...6) queue.advance(); check(stream.residentCount == 1, "native source reloads after generation loss");
			actual = draw();
			for (y in 0...8) for (x in 0...16) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "reloaded native pixels match reference");
			actual.dispose();
			image.texture = eager; stream.dispose(); stream = null; queue.advance();
			check(queue.residentBytes == 0 && queue.pendingBytes == 0, "stream release retires its reservations");
			queue.dispose(); queue = null;
			// Exercise the actual runtime-owned pre-render pump, not just a manually stepped queue.
			stream = new TextureStream(runtime.assets, null, runtime);
			published = stream.addKtx2Level("automatic", sourcePath, 0); stream.request("automatic");
			runtime.render(); check(stream.residentCount == 0, "runtime pump allocates without early publication");
			runtime.render(); check(stream.residentCount == 1 && published.data.pixels == null, "runtime pump completes upload before main draw");
			image.texture = published; actual = draw();
			for (y in 0...8) for (x in 0...16) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "automatic runtime stream pixels match reference");
			actual.dispose(); image.texture = eager; stream.dispose(); stream = null; runtime.render();
			check(runtime.textureUploads.residentBytes == 0 && runtime.textureUploads.pendingBytes == 0, "runtime pump safely retires released storage");
			#end
			check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR, "no GL error after upload/cancel/recovery");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		if (stream != null) stream.dispose(); if (queue != null) queue.dispose();
		image.texture = eager; root.dispose(); eager.dispose(); if (streamed != null) streamed.dispose();
		if (reference != null) reference.dispose(); target.dispose();
		#if sys
		if (sourcePath != null && sys.FileSystem.exists(sourcePath)) sys.FileSystem.deleteFile(sourcePath);
		#end
		runtime.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors};
	}
}
