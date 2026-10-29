package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.math.Matrix;
import gx.rendering.BatchTextureInfo;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;

/** Retained draws must not outlive their sampled handle or captured payload metadata. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.textures.TextureData)
class RetainedTextureLifetimeOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks = 0, errors:Array<String> = [], cases = 0, bufferNameReused = false;
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 35) errors.push(label); }
		var output = new RenderTexture(null, 8, 8, true, true, 1), revision = 710;
		context.getMaxBatchTextureSlots();
		function begin():Void context.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0x112233, 1, true, output.renderTarget);
		for (transport in ["batch", "standalone"]) for (action in ["owned", "alias", "evict", "pixels", "prepared_pixels", "layout", "pma", "mipmaps", "gpu_write", "render_target"])
		{
			var label = transport + "/" + action; cases++; revision++;
			var owner:Texture, renderSource:RenderTexture = null;
			if (action == "render_target") {
				renderSource = new RenderTexture(null, 4, 4, true, true, 1); owner = renderSource;
				context.beginFrame(new Viewport(0, 0, 4, 4), new Matrix(), 0x2277DD, 1, true, renderSource.renderTarget); context.endFrame();
			} else owner = Texture.fromColor(4, 4, 0x2277DD);
			var view = action == "alias" ? Texture.fromTexture(owner) : owner;
			var image = new Image(view), mesh = new MeshBatch(); mesh.addMesh(image);
			function draw():Void {
				if (transport == "standalone") context.drawStandaloneMeshBatch(mesh, new Matrix(), 1);
				else context.drawMeshBatch(image.vertexData.rawData, image.numVertices, image.indexData.rawData, image.numIndices, BlendMode.NORMAL, BatchTextureInfo.single(image.texture), 1, true);
			}
			try
			{
				begin(); context.beginRetainedFrameCapture(revision); draw(); context.endFrame();
				check(context.hasRetainedFrame(revision) && context.retainedBatches.length == 1, label + ": supported path captured");
				var batch = context.retainedBatches[0], handle = batch.textureHandle;
				var programs = context.shaderProgramCompilations, uploads = context.getTextureUploadCount();
				for (_ in 0...100) context.hasRetainedFrame(revision);
				check(context.shaderProgramCompilations == programs && context.getTextureUploadCount() == uploads, label + ": readiness has no upload/compile side effects");
				// A genuinely unchanged frame still replays with no uploads or new retained geometry.
				begin(); context.replayRetainedFrame(revision); context.endFrame();
				check(context.getDrawCallCount() == 1 && context.getTextureUploadCount() == 0 && context.retainedBatches[0] == batch, label + ": valid replay stays warm");
				var pixels = context.captureRenderTarget(output.renderTarget);
				check(pixels.getPixel32(1, 1) == 0xFF2277DD && pixels.getPixel32(6, 6) == 0xFF112233, label + ": valid replay pixels"); pixels.dispose();
				var unrelated = Texture.fromColor(4, 4, 0xAA7733); context.prepareTexture(unrelated); unrelated.dispose();
				check(context.hasRetainedFrame(revision), label + ": unrelated release retains cache");
				var expected = 0xFF2277DD;
				switch (action) {
					case "owned", "alias", "render_target": view.dispose();
					case "evict": context.releaseTextureData(owner.data); context.prepareTexture(owner);
					case "pixels", "prepared_pixels":
						var replacement = Texture.fromColor(4, 4, 0xAA7733);
						owner.data.__updatePixelRegion(0, 0, 4, 4, replacement.data.pixels); replacement.dispose(); expected = 0xFFAA7733;
						if (action == "prepared_pixels") context.prepareTexture(owner);
					case "layout":
						var replacement = Texture.fromColor(8, 4, 0xAA7733);
						owner.data.width = 8; owner.data.pixels = replacement.data.pixels; replacement.dispose(); expected = 0xFFAA7733;
					case "mipmaps": owner.data.options.mipMapping = true;
					case "pma": owner.data.premultipliedAlpha = !owner.data.premultipliedAlpha;
					case "gpu_write":
						var replacement = Texture.fromColor(4, 4, 0xAA7733);
						context.drawTextureToTexture(owner, replacement); replacement.dispose(); expected = 0xFFAA7733;
				}
				// Direct replay must also reject stale input, without relying on Painter's guard.
				begin(); var caught:Dynamic = null;
				try context.replayRetainedFrame(revision) catch (error:Dynamic) caught = error;
				check(caught == null && context.getDrawCallCount() == 0, label + ": stale replay is rejected before submission");
				check(!context.hasRetainedFrame(revision) && context.retainedBatches.length == 0, label + ": stale geometry invalidated");
				check(!GL.isBuffer(batch.vertexBuffer) && !GL.isBuffer(batch.indexBuffer), label + ": invalidated retained buffers released");
				context.endFrame();
				if (owner.data != null) {
					image.texture = owner; mesh.clear(); mesh.addMesh(image);
					begin(); context.beginRetainedFrameCapture(revision); draw(); context.endFrame();
					check(context.hasRetainedFrame(revision), label + ": normal draw can recapture same scene revision");
					pixels = context.captureRenderTarget(output.renderTarget);
					check(pixels.getPixel32(1, 1) == expected, label + ": rebuilt pixels use current source"); pixels.dispose();
				}
				check(GL.getError() == GL.NO_ERROR, label + ": no GL errors");
			}
			catch (error:Dynamic) errors.push(label + ": " + Std.string(error));
			context.endFrame(); context.clearRetainedBatches(); mesh.dispose(); image.dispose(); if (view != owner) view.dispose(); owner.dispose();
			// Isolate the pre-fix failing control; production does not consume the error queue.
			while (GL.getError() != GL.NO_ERROR) {}
		}
		// Eviction during capture invalidates the whole capture, not just its first batch.
		var source = Texture.fromColor(4, 4, 0x2277DD), image = new Image(source);
		function drawSource():Void context.drawMeshBatch(image.vertexData.rawData, 4, image.indexData.rawData, 6, BlendMode.NORMAL, BatchTextureInfo.single(source), 1, true);
		begin(); context.beginRetainedFrameCapture(++revision); drawSource();
		var first = context.retainedBatches[0]; context.releaseTextureData(source.data);
		check(!GL.isBuffer(first.vertexBuffer) && !GL.isBuffer(first.indexBuffer), "mid-capture invalidation releases first retained geometry");
		drawSource(); context.endFrame();
		// Native GL names may be recycled by that ordinary draw. Check deletion at release,
		// not after a later allocation may legitimately own the same numeric name.
		#if !(js && html5)
		bufferNameReused = GL.isBuffer(first.vertexBuffer) || GL.isBuffer(first.indexBuffer);
		#end
		check(!context.hasRetainedFrame(revision) && context.retainedBatches.length == 0, "mid-capture release cannot publish a partial retained frame");
		check(GL.getError() == GL.NO_ERROR, "mid-capture release leaves no GL errors");
		// Invalidating a cache after replay must also forget its currently bound geometry.
		begin(); context.beginRetainedFrameCapture(++revision); drawSource(); context.endFrame();
		var bound = context.retainedBatches[0];
		begin(); context.replayRetainedFrame(revision);
		var changed = Texture.fromColor(4, 4, 0xAA7733);
		source.data.__updatePixelRegion(0, 0, 4, 4, changed.data.pixels); changed.dispose();
		check(!context.hasRetainedFrame(revision), "payload mutation invalidates already-bound retained geometry");
		check(context.retainedBatches.length == 1 && GL.isBuffer(bound.vertexBuffer) && GL.isBuffer(bound.indexBuffer), "stale readiness query leaves geometry untouched");
		var draws = context.getDrawCallCount(); context.replayRetainedFrame(revision);
		check(context.getDrawCallCount() == draws && context.retainedBatches.length == 0, "stale replay reclaims geometry without submitting it");
		check(context.currentArrayBufferBinding != bound.vertexBuffer && context.activeVertexBuffer != bound.vertexBuffer && context.activeIndexBuffer != bound.indexBuffer,
			"retained invalidation clears matching buffer cache bindings");
		#if !(js && html5)
		check(bound.vertexArray == null || context.currentVertexArrayBinding != bound.vertexArray, "retained invalidation clears matching VAO cache binding");
		#end
		drawSource(); context.endFrame();
		var pixels = context.captureRenderTarget(output.renderTarget);
		check(pixels.getPixel32(1, 1) == 0xFFAA7733, "ordinary drawing resumes after bound retained geometry is deleted"); pixels.dispose();
		check(GL.getError() == GL.NO_ERROR, "bound retained invalidation leaves no GL errors");
		context.clearRetainedBatches(); image.dispose(); source.dispose();
		var solid = new Quad(4, 4, 0x55AA33);
		begin(); context.beginRetainedFrameCapture(++revision);
		context.drawMeshBatch(solid.vertexData.rawData, 4, solid.indexData.rawData, 6, BlendMode.NORMAL, BatchTextureInfo.single(null), 1, true); context.endFrame();
		check(context.hasRetainedFrame(revision), "untextured retained geometry has no texture dependency");
		begin(); context.replayRetainedFrame(revision); context.endFrame();
		pixels = context.captureRenderTarget(output.renderTarget);
		check(context.getDrawCallCount() == 1 && pixels.getPixel32(1, 1) == 0xFF55AA33, "untextured retained replay remains correct"); pixels.dispose();
		check(GL.getError() == GL.NO_ERROR, "untextured retained replay leaves no GL errors");
		context.clearRetainedBatches(); solid.dispose(); output.dispose();
		return {success:errors.length == 0, assertions:checks, errors:errors, cases:cases, bufferNameReused:bufferNameReused};
	}
}
