package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import support.PngFixture;

/** Native safe-boundary oracle. Actual file resolution, GL uploads, eager pixel parity and recovery. */
@:access(gx.runtime.GraphaxeRuntime)
class PngRowUploadGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks = 0, results:Array<Dynamic> = [], errors:Array<String> = [];
		function check(ok:Bool, message:String):Void { checks++; if (!ok) throw message; }
		var paths:Array<String> = [], temporary:Array<String> = [];
		#if sys
		for (channels in [3, 4]) {
			var path = Sys.getCwd() + '/png-row-oracle-$channels.png';
			sys.io.File.saveBytes(path, PngFixture.encode(9, 10, channels, 17)); paths.push(path); temporary.push(path);
		}
		var supplied = Sys.getEnv("GX_PNG_QA_PATHS");
		if (supplied != null) for (path in supplied.split(";")) if (path.length > 0) paths.push(path);
		#end
		var gl:gx._internal.lime.rendering.GLRenderContext = cast runtime.context;
		for (path in paths) {
			var eager:Texture = null, target:gx.textures.RenderTexture = null, root:Sprite = null;
			var reference:gx.display.BitmapData = null, actual:gx.display.BitmapData = null;
			var queue:TextureUploadQueue = null, stream:TextureStream = null;
			try {
				eager = Texture.fromFile(path, new TextureOptions(1, false, false));
				var width = eager.nativeWidth, height = eager.nativeHeight;
				target = runtime.createRenderTexture(width, height);
				root = new Sprite(); var image = new Image(eager); root.addChild(image);
				image.textureSmoothing = gx.textures.TextureSmoothing.NONE;
				var painter = new Painter();
				function draw():gx.display.BitmapData {
					painter.renderToTarget(root, gl, target.renderTarget, width, height, new Matrix(), 1, 0x193547, 1, true);
					return gl.captureRenderTarget(target.renderTarget);
				}
				reference = draw();
				queue = new TextureUploadQueue(function() return gl, null, null, width * 4, width * 4);
				var options = new TextureStreamOptions(); options.uploadQueue = queue; options.pngRowUploads = true;
				stream = new TextureStream(runtime.assets, options, runtime);
				var published = stream.addPath("png", path), placeholder = published.data;
				stream.request("png"); check(stream.getEntry("png").loadPath == "png-rows", "native file selects PNG rows");
				check(queue.advance() == 0, "allocation is a separate step");
				for (y in 0...height) {
					check(queue.advance() == width * 4, "one-row upload budget");
					if (y + 1 < height) check(published.data == placeholder, "partial storage remains unpublished");
				}
				check(stream.residentCount == 1 && published.data.pixels == null && published.data.uploadOnly, "GPU-only publication");
				check(queue.decoderAllocatedBytes == 0, "decoder reservation released at publication");
				image.texture = published;
				actual = draw();
				for (y in 0...height) for (x in 0...width) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "eager/row rendered pixel parity");
				actual.dispose(); actual = null;
				gl.invalidate(); queue.advance(); check(stream.residentCount == 0, "context loss unpublishes old backing");
				for (i in 0...(height + 2)) queue.advance();
				check(stream.residentCount == 1, "owning stream reopens PNG after context loss");
				actual = draw();
				for (y in 0...height) for (x in 0...width) check(reference.getPixel32(x, y) == actual.getPixel32(x, y), "recovered rendered pixel parity");
				results.push({path:path, width:width, height:height, decoderReservation:queue.peakDecoderBytes,
					uploadBuffer:queue.peakStagingBytes, retainedPixels:published.data.pixels != null});
				check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR, "clean GL state");
			} catch (error:Dynamic) errors.push(path + ": " + Std.string(error));
			if (actual != null) actual.dispose();
			if (reference != null) reference.dispose();
			if (root != null) root.dispose();
			if (stream != null) stream.dispose();
			if (queue != null) queue.dispose();
			if (target != null) target.dispose();
			if (eager != null) eager.dispose();
		}
		#if sys
		for (path in temporary) if (sys.FileSystem.exists(path)) sys.FileSystem.deleteFile(path);
		#end
		return {success:errors.length == 0 && results.length == paths.length && paths.length > 0, checks:checks, cases:results, errors:errors};
	}
}
