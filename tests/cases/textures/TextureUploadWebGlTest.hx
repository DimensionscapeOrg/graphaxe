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
	public function testWebGl2RawReloadUsesDistinctArrayLayersWithoutCpuPixels():Void {
		#if (js && html5)
		for(pma in [false,true]) {
			var canvas=js.Browser.document.createCanvasElement();canvas.width=canvas.height=16;
			var native:Dynamic=canvas.getContext("webgl2");
			if(native==null){trace("Skipping raw array reload: WebGL 2 unavailable.");Assert.pass();continue;}
			var previous=GL.context;GL.context=cast native;var gl=new GLRenderContext();
			var options=new TextureOptions(1,false,pma),textures:Array<Texture>=[],replicas:Array<gx.textures.TextureReplica>=[];
			var family=new gx.textures.TextureArrayFamily("raw-reload"),root=new Sprite(),target=new RenderTexture(null,16,16,true,true,1),painter=new Painter();
			var queue=new gx.textures.TextureUploadQueue(function()return gl,gl.isFrameActive,null,72,72,4096);
			var tickets:Array<gx.textures.TextureUploadQueue.TextureUploadTicket>=[],images:Array<Image>=[],placements:Array<gx.textures.TexturePlacement>=[];
			function cleanup():Void {for(placement in placements)placement.retire();family.dispose();for(replica in replicas)replica.dispose();queue.dispose();root.dispose();target.dispose();for(texture in textures)texture.dispose();gl.dispose();GL.context=previous;}
			try {
				gl.prepareTextureUploads();
				for(i in 0...2) {
					var encoded=Ktx2Fixture.rgbaColors(9,7,pma,i),texture=Texture.fromKtx2Bytes(encoded,options);textures.push(texture);
					var image=new Image(texture);image.x=i*7;image.y=i*2;root.addChild(image);images.push(image);
					tickets.push(queue.enqueueKtx2(new WebGlRowInput(encoded),0,options,function(_){},function(e)throw e,null,0,0,
						function(ready,failed)ready(new WebGlRowInput(encoded))));
				}
				for(i in 0...30)Assert.isTrue(queue.advance()<=72);
				for(ticket in tickets){Assert.isTrue(ticket.ready && gl.supportsTextureArraySource(ticket.texture.data));Assert.isNull(ticket.texture.data.pixels);}
				painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0x193547,1,true);
				var reference=gl.captureRenderTarget(target.renderTarget),original2D=gl.getTextureMemoryStats().texture2DBytes;
				for(ticket in tickets){var replica=new gx.textures.TextureReplica(ticket.texture.data);replicas.push(replica);family.addTexture(replica.texture);}
				var step=gl.prepareTextureArray(family,72);Assert.equals(504,step.allocatedBytes);Assert.isFalse(step.complete);
				Assert.raises(function()gl.prepareTextureArrayBinding(family,0));
				var transferred=0;
				for(i in 0...20){step=gl.prepareTextureArray(family,72);Assert.isTrue(step.uploadedBytes<=72);transferred+=step.uploadedBytes;if(step.complete)break;}
				Assert.isTrue(step.complete);Assert.equals(504,transferred);
				for(i in 0...2){var placement=new gx.textures.TexturePlacement(tickets[i].texture.data,replicas[i].texture,new gx.math.Rectangle(0,0,9,7));placements.push(placement);tickets[i].texture.data.setPlacement(placement);images[i].texture=tickets[i].texture;}
				painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0x193547,1,true);
				var actual=gl.captureRenderTarget(target.renderTarget);
				for(y in 0...16)for(x in 0...16)Assert.equals(reference.getPixel32(x,y),actual.getPixel32(x,y));
				actual.dispose();reference.dispose();Assert.equals(original2D,gl.getTextureMemoryStats().texture2DBytes);
				for(replica in replicas){Assert.isNull(replica.texture.data.pixels);Assert.isNull(replica.texture.data.compressed);}
				tickets[0].cancel();Assert.isFalse(placements[0].valid);Assert.isTrue(placements[1].valid);
				Assert.equals(GL.NO_ERROR,GL.getError());
			} catch(error:Dynamic){cleanup();throw error;}
			cleanup();trace("WebGL 2 raw source-backed array reload parity passed, pma="+pma);
		}
		#end
	}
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
					if (gl.supportsTextureArraySource(eager.data)) {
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
						Assert.isTrue(gl.supportsTextureArraySource(ticket.texture.data));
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
