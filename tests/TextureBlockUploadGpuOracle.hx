package;

import gx.assets.PackedTextureVariantFamily;
import gx.assets.BytesAssetSource;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.TextureUploadSpec;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Ktx2Reader;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import haxe.io.Bytes;
import support.Ktx2Fixture;

/** Real-driver block uploads through the same safe application boundary as the RGBA oracle. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.runtime.GraphaxeRuntime)
class TextureBlockUploadGpuOracle
{
	public static function run(runtime:GraphaxeRuntime):Dynamic
	{
		var gl:gx._internal.lime.rendering.GLRenderContext = cast runtime.context;
		var checks = 0, errors:Array<String> = [], exercised:Array<String> = [], skipped:Array<String> = [];
		function check(value:Bool, label:String):Void { checks++; if (!value) throw label; }
		function rejects(action:Void->Void, label:String):Void { var failed = false; try action() catch (_:Dynamic) failed = true; check(failed, label); }
		gl.getMaxTextureSize(); // Normal context initialization precedes metadata-only capability queries.
		var target = runtime.createRenderTexture(24, 24), root = new Sprite(), painter = new Painter();
		var image:Image = null, eager:Texture = null, uploaded:Texture = null;
		var queue:TextureUploadQueue = null, stream:TextureStream = null;
		var session:gx.rendering.ITextureUploadSession = null;
		var path:String = null;
		function draw():gx.display.BitmapData
		{
			painter.renderToTarget(root, gl, target.renderTarget, 24, 24, new Matrix(), 1, 0x193547, 1, true);
			return gl.captureRenderTarget(target.renderTarget);
		}
		function compare():Void
		{
			image.texture = eager; var expected = draw(); image.texture = uploaded; var actual = draw();
			for (y in 0...24) for (x in 0...24) check(expected.getPixel32(x, y) == actual.getPixel32(x, y), "compressed pixels match eager reference");
			expected.dispose(); actual.dispose();
		}
		try
		{
			rejects(function() new TextureUploadSpec(2147483647, 4), "native RGBA byte count cannot wrap");
			rejects(function() new TextureUploadSpec(2147483647, 2147483647, null, PackedTextureVariantFamily.BC7, 0x8E8C), "native compressed byte count cannot wrap");
			var fixtures = [Ktx2Fixture.bc7Colors(12, 12), Ktx2Fixture.bc7Colors(9, 7), Ktx2Fixture.bc7Colors(12, 12, 1, true)];
			#if sys
			var astcPath = Sys.getEnv("GX_TEST_ASTC_KTX2");
			if (astcPath != null && sys.FileSystem.exists(astcPath)) fixtures.push(sys.io.File.getBytes(astcPath));
			else skipped.push("Encoder-produced ASTC fixture not supplied (GX_TEST_ASTC_KTX2).");
			#end
			for (bytes in fixtures)
			{
				var source = new BytesAssetSource(bytes), reader = new Ktx2Reader(source);
				var options = new TextureOptions(1, false, reader.premultipliedAlpha);
				var spec = new TextureUploadSpec(reader.width, reader.height, options, reader.family, reader.internalFormat);
				var name = spec.family + ":" + spec.internalFormat + ":" + spec.width + "x" + spec.height;
				if (!gl.supportsTextureUpload(spec)) { skipped.push(name + " unsupported"); source.close(); continue; }
				eager = Texture.fromKtx2Reader(reader, 0, false, options);
				image = new Image(eager); image.textureSmoothing = gx.textures.TextureSmoothing.NONE; root.addChild(image);
				var initial = draw(); initial.dispose(); var baseline = gl.getVideoMemoryBytes();
				session = gl.beginTextureUpload(spec);
				check(gl.getVideoMemoryBytes() == baseline + spec.byteLength, "compressed ledger uses block bytes, not RGBA size");
				rejects(function() session.finish(), "partial compressed backing remains unpublished");
				var staging = Bytes.alloc(spec.rowBytes + 7);
				rejects(function() session.uploadRows(staging, 8, 1), "source-offset bounds checked before driver upload");
				for (row in 0...spec.rowCount)
				{
					reader.readRows(0, row, 1, staging, 7); session.uploadRows(staging, 7, 1);
					check(session.uploadedRows == row + 1, "one block row acknowledged");
				}
				uploaded = session.finish(); session = null;
				check(uploaded.data.isCompressed() && uploaded.data.compressed == null && uploaded.data.pixels == null, "GPU-only format without retained level bytes");
				compare();
				if (spec.family == PackedTextureVariantFamily.BC7 && spec.internalFormat == 0x8E8C)
				{
					var known = draw(), columns = Std.int(Math.ceil(spec.width / 4));
					for (y in 0...spec.height) for (x in 0...spec.width)
					{
						var block = (Std.int(y / 4) * columns + Std.int(x / 4)) % 3;
						check(known.getPixel32(x, y) == (0xFF000000 | ((65 + block * 32) << 16) | (129 << 8) | (193 - block * 32)), "known BC7 mode-six colors render correctly");
					}
					known.dispose();
				}
				image.texture = eager; uploaded.dispose(); uploaded = null;
				check(gl.getVideoMemoryBytes() == baseline, "compressed finish/dispose releases bytes exactly once");
				session = gl.beginTextureUpload(spec); session.uploadRows(staging, 7, 1); session.cancel(); session.cancel(); session = null;
				check(gl.getVideoMemoryBytes() == baseline, "partial compressed cancellation releases bytes exactly once");
				#if sys
				path = haxe.io.Path.join([Sys.getCwd(), ".tmp-block-upload.ktx2"]); sys.io.File.saveBytes(path, bytes);
				queue = new TextureUploadQueue(function() return gl, gl.isFrameActive, null, spec.rowBytes + 7, spec.rowBytes + 7, 8192);
				var streamOptions = new TextureStreamOptions(0, 0, MANUAL, false); streamOptions.uploadQueue = queue;
				stream = new TextureStream(runtime.assets, streamOptions, runtime);
				var published = stream.addKtx2Level("blocks", path, 0); stream.request("blocks");
				check(stream.getEntry("blocks").loadPath == "compressed-blocks", "native file selects block path");
				check(queue.advance() == 0 && stream.residentCount == 0, "compressed allocation stays a separate step");
				for (row in 0...spec.rowCount) check(queue.advance() == spec.rowBytes, "block reads obey odd byte budget without rounding up");
				check(stream.residentCount == 1 && stream.residentBytes == spec.byteLength, "compressed publication/accounting");
				uploaded = published; compare(); uploaded = null;
				gl.invalidate(); queue.advance(); check(stream.residentCount == 0, "lost compressed backing unpublished before next draw");
				for (i in 0...(spec.rowCount + 2)) queue.advance();
				check(stream.residentCount == 1, "compressed stream reloads from native source");
				uploaded = published; compare(); uploaded = null;
				image.texture = eager; stream.dispose(); stream = null; queue.advance();
				check(queue.residentBytes == 0 && queue.pendingBytes == 0, "compressed reservations retired");
				queue.dispose(); queue = null; sys.FileSystem.deleteFile(path); path = null;
				#end
				source.close(); image.removeFromParent(true); image = null; eager.dispose(); eager = null;
				exercised.push(name);
			}
			check(exercised.length > 0, "at least one compressed family actually exercised");
			check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR, "no GL error after compressed lifecycle");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		if (session != null) session.cancel(); if (image != null) image.texture = eager;
		if (stream != null) stream.dispose(); if (queue != null) queue.dispose();
		if (uploaded != null && stream == null) uploaded.dispose(); root.dispose(); if (eager != null) eager.dispose(); target.dispose();
		#if sys
		if (path != null && sys.FileSystem.exists(path)) sys.FileSystem.deleteFile(path);
		#end
		runtime.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, exercised:exercised, skipped:skipped, errors:errors};
	}
}
