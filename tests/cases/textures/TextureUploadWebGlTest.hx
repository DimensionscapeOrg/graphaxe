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
			var family:gx.textures.TextureArrayFamily=null,replica:gx.textures.TextureReplica=null;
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
						replica=new gx.textures.TextureReplica(eager.data);family=new gx.textures.TextureArrayFamily("webgl-blocks");family.addTexture(replica.texture);
						var step=gl.prepareTextureArray(family,32);Assert.isFalse(step.complete);Assert.equals(0,step.uploadedBytes);
						Assert.raises(function()gl.prepareTextureArrayBinding(family,0));
						for(i in 0...3){step=gl.prepareTextureArray(family,32);Assert.equals(32,step.uploadedBytes);}
						Assert.isTrue(step.complete);Assert.equals(96,gl.getTextureArrayMemoryBytes(family));
						image.texture=eager;painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);
						expected=gl.captureRenderTarget(target.renderTarget);image.texture=replica.texture;
						painter.renderToTarget(root,gl,target.renderTarget,16,16,new Matrix(),1,0,1,true);actual=gl.captureRenderTarget(target.renderTarget);
						for(y in 0...16)for(x in 0...16)Assert.equals(expected.getPixel32(x,y),actual.getPixel32(x,y));
						expected.dispose();actual.dispose();trace("WebGL 2 BC7 staged array GPU parity passed.");
					}
				}
				else { trace("Skipping WebGL 2 BC7 GPU parity: BPTC unavailable."); Assert.pass(); }
				Assert.isTrue(gl.supportsTextureUpload(new TextureUploadSpec(4, 4)));
				Assert.equals(GL.NO_ERROR, GL.getError());
			}
			catch (error:Dynamic)
			{
				if (source != null) source.close();
				if(family!=null)family.dispose();if(replica!=null)replica.dispose();
				if (session != null) session.cancel(); if (root != null) root.dispose();
				if (target != null) target.dispose(); if (uploaded != null) uploaded.dispose(); if (eager != null) eager.dispose();
				gl.dispose(); GL.context = previous; throw error;
			}
			if(family!=null)family.dispose();if(replica!=null)replica.dispose();
			if (source != null) source.close(); if (root != null) root.dispose(); if (target != null) target.dispose();
			if (uploaded != null) uploaded.dispose(); if (eager != null) eager.dispose(); gl.dispose(); GL.context = previous;
		}
		#end
	}
}
