package cases.textures;

import gx._internal.lime.rendering.GLRenderContext;
import gx.assets.PackedTextureVariantFamily;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.TextureUploadSpec;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

/** Browser-driver checks, separate from queue fakes. Unsupported GPU formats are reported. */
@:access(lime.graphics.opengl.GL)
class TextureUploadWebGlTest extends Test
{
	public function testWebGlStorageCapabilitiesAndBlockUploads():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = canvas.height = 16;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { trace("Skipping " + api + " upload GPU checks: context unavailable."); Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native;
			var gl = new GLRenderContext();
			var target:RenderTexture = null, eager:Texture = null, uploaded:Texture = null, root:Sprite = null;
			var session:gx.rendering.ITextureUploadSession = null;
			var source:gx.assets.BytesAssetSource = null;
			var family:gx.textures.TextureArrayFamily=null,replica:gx.textures.TextureReplica=null,replica2:gx.textures.TextureReplica=null;
			var queue:gx.textures.TextureUploadQueue=null;
			try
			{
				gl.prepareTextureUploads();
				var spec = new TextureUploadSpec(8, 12, new TextureOptions(1, false, false), PackedTextureVariantFamily.BC7, 0x8E8C);
				if (api == "webgl")
				{
					Assert.isFalse(gl.supportsTextureUpload(spec)); // WebGL 1 has no immutable texture storage.
					Assert.raises(function() gl.beginTextureUpload(spec));
				}
				else if (gl.supportsTextureUpload(spec))
				{
					Assert.isFalse(gl.supportsTextureUpload(new TextureUploadSpec(9, 7, null, PackedTextureVariantFamily.BC7, 0x8E8C)));
					source = new gx.assets.BytesAssetSource(Ktx2Fixture.bc7Colors(8, 12));
					var reader = new gx.textures.Ktx2Reader(source);
					eager = Texture.fromKtx2Reader(reader, 0, false, spec.options());
					session = gl.beginTextureUpload(spec); var staging = Bytes.alloc(spec.rowBytes + 5);
					for (row in 0...spec.rowCount) { reader.readRows(0, row, 1, staging, 5); session.uploadRows(staging, 5, 1); }
					uploaded = session.finish(); session = null;
					Assert.isTrue(uploaded.data.isCompressed()); Assert.isNull(uploaded.data.compressed);
					target = new RenderTexture(null, 16, 16, true, true, 1);
					root = new Sprite(); var image = new Image(eager); image.textureSmoothing = gx.textures.TextureSmoothing.NONE; root.addChild(image);
					var painter = new Painter();
					painter.renderToTarget(root, gl, target.renderTarget, 16, 16, new Matrix(), 1, 0, 1, true);
					var expected = gl.captureRenderTarget(target.renderTarget); image.texture = uploaded;
					painter.renderToTarget(root, gl, target.renderTarget, 16, 16, new Matrix(), 1, 0, 1, true);
					var actual = gl.captureRenderTarget(target.renderTarget);
					for (y in 0...16) for (x in 0...16) Assert.equals(expected.getPixel32(x, y), actual.getPixel32(x, y));
					expected.dispose(); actual.dispose(); trace("WebGL 2 BC7 block upload GPU parity passed.");
					if (gl.supportsCompressedTextureArray(eager.data)) {
						// Distinct layers force the array path rather than same-texture 2D batching.
						var second=new Image(eager);second.x=8;second.textureSmoothing=gx.textures.TextureSmoothing.NONE;root.addChild(second);
						replica=new gx.textures.TextureReplica(eager.data);family=new gx.textures.TextureArrayFamily("webgl-blocks");family.addTexture(replica.texture);
						replica2=new gx.textures.TextureReplica(eager.data);family.addTexture(replica2.texture);
						var step=gl.prepareTextureArray(family,32);Assert.isFalse(step.complete);Assert.equals(0,step.uploadedBytes);
						Assert.raises(function()gl.prepareTextureArrayBinding(family,0));
						for(i in 0...6){step=gl.prepareTextureArray(family,32);Assert.equals(32,step.uploadedBytes);}
						Assert.isTrue(step.complete);Assert.equals(192,gl.getTextureArrayMemoryBytes(family));
						image.texture=eager;painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);
						expected=gl.captureRenderTarget(target.renderTarget);image.texture=replica.texture;second.texture=replica2.texture;
						painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);actual=gl.captureRenderTarget(target.renderTarget);
						for(y in 0...16)for(x in 0...16)Assert.equals(expected.getPixel32(x,y),actual.getPixel32(x,y));
						expected.dispose();actual.dispose();Assert.equals(0,gl.getTextureDataMemoryBytes(replica.texture.data));
						trace("WebGL 2 BC7 staged array GPU parity passed.");
						image.texture=second.texture=eager;family.dispose();family=null;replica.dispose();replica=null;replica2.dispose();replica2=null;
						// The reader is a test byte provider; actual bounded file IO is verified natively.
						var encoded=Ktx2Fixture.bc7Colors(8,12);
						queue=new gx.textures.TextureUploadQueue(function()return gl,gl.isFrameActive,null,32,32,4096);
						var ticket=queue.enqueueKtx2(new WebGlRowInput(encoded),0,spec.options(),function(_){},function(e)throw e,null,0,0,
							function(ready,failed)ready(new WebGlRowInput(encoded)));
						for(i in 0...5)queue.advance();Assert.isTrue(ticket.ready && ticket.texture.data.rowSource.valid);
						Assert.isTrue(gl.supportsCompressedTextureArray(ticket.texture.data));
						replica=new gx.textures.TextureReplica(ticket.texture.data);family=new gx.textures.TextureArrayFamily("webgl-reloaded");family.addTexture(replica.texture);
						replica2=new gx.textures.TextureReplica(ticket.texture.data);family.addTexture(replica2.texture);
						step=gl.prepareTextureArray(family,32);Assert.isFalse(step.complete);Assert.equals(0,step.uploadedBytes);
						Assert.raises(function()gl.prepareTextureArrayBinding(family,0));
						for(i in 0...6){step=gl.prepareTextureArray(family,32);Assert.equals(32,step.uploadedBytes);}
						Assert.isTrue(step.complete);Assert.isNull(replica.texture.data.compressed);Assert.isNull(replica.texture.data.pixels);
						image.texture=eager;painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);
						expected=gl.captureRenderTarget(target.renderTarget);image.texture=replica.texture;second.texture=replica2.texture;
						painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);actual=gl.captureRenderTarget(target.renderTarget);
						for(y in 0...16)for(x in 0...16)Assert.equals(expected.getPixel32(x,y),actual.getPixel32(x,y));
						expected.dispose();actual.dispose();Assert.equals(0,gl.getTextureDataMemoryBytes(replica.texture.data));image.texture=second.texture=eager;
						trace("WebGL 2 BC7 source-backed array reload GPU parity passed.");
					}
				}
				else { trace("Skipping WebGL 2 BC7 GPU parity: BPTC unavailable."); Assert.pass(); }
				Assert.isTrue(gl.supportsTextureUpload(new TextureUploadSpec(4, 4)));
				Assert.equals(GL.NO_ERROR, GL.getError());
			}
			catch (error:Dynamic)
			{
				if (source != null) source.close();
				if(family!=null)family.dispose();if(replica!=null)replica.dispose();if(replica2!=null)replica2.dispose();
				if(queue!=null)queue.dispose();
				if (session != null) session.cancel(); if (root != null) root.dispose();
				if (target != null) target.dispose(); if (uploaded != null) uploaded.dispose(); if (eager != null) eager.dispose();
				gl.dispose(); GL.context = previous; throw error;
			}
			if(family!=null)family.dispose();if(replica!=null)replica.dispose();if(replica2!=null)replica2.dispose();
			if(queue!=null)queue.dispose();
			if (source != null) source.close(); if (root != null) root.dispose(); if (target != null) target.dispose();
			if (uploaded != null) uploaded.dispose(); if (eager != null) eager.dispose(); gl.dispose(); GL.context = previous;
		}
		#end
	}
}

private class WebGlRowInput implements gx.assets.IAssetByteSource {
	var source:gx.assets.BytesAssetSource;
	public var length(get,never):Int;
	function get_length():Int return source.length;
	public var streaming(get,never):Bool;
	function get_streaming():Bool return true;
	public function new(bytes:Bytes)source=new gx.assets.BytesAssetSource(bytes);
	public function readAt(offset:Int,destination:Bytes,destinationOffset:Int,count:Int):Void source.readAt(offset,destination,destinationOffset,count);
	public function close():Void source.close();
}
