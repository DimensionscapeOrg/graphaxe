package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureReplica;
import gx.textures.TexturePayloadSnapshot;
import lime.graphics.opengl.GL;
import support.Ktx2Fixture;

/** Resident image copies and safe upload fallback. Readbacks are correctness checks, not timings. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class CompressedTextureCopyGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
		gl.prepareTextureUploads();
		var enabled=gl.compressedTextureCopiesEnabled,supported=gl.copyImageSupported;
		for(kind in ["mips-linear","mips-srgb","npot","missing-resident","rejected-copy"]) {
			gl.compressedTextureCopiesEnabled=true;gl.copyImageSupported=supported;
			var npot=kind=="npot",size=npot ? 19 : 16,height=npot ? 17 : 16,levels=npot ? 1 : 5;
			var source=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(size,height,levels,kind=="mips-srgb",1));
			var replica=new TextureReplica(source.data),family=new TextureArrayFamily("copy-"+kind);family.addTexture(replica.texture);
			var root=new Sprite(),image=new Image(source);root.addChild(image);
			var painter=new Painter(),target=runtime.createRenderTexture(32,32,true,false,1),reference:gx.display.BitmapData=null;
			var originalHandle:gx.rendering.TextureHandle=null;
			var savedNative:Dynamic=null,badNative:lime.graphics.opengl.GLTexture=null;
			function draw():Void painter.renderToTarget(root,gl,target.renderTarget,32,32,new Matrix(),1,0x193547,1,true);
			try {
				check(supported,"native image-copy capability required by this oracle");
				originalHandle=gl.prepareTexture(source);draw();reference=gl.captureRenderTarget(target.renderTarget);
				if(kind=="missing-resident")gl.releaseTextureData(source.data);
				if(kind=="rejected-copy") {
					savedNative=originalHandle.native;badNative=GL.createTexture();originalHandle.native=badNative;
				}
				var copiedBefore=gl.getTextureCopiedBytes(),uploaded=0,copied=0,bytes=TexturePayloadSnapshot.storageBytes(source.data);
				var step=gl.prepareTextureArray(family,80);
				check(!step.complete && step.allocatedBytes==bytes && step.uploadedBytes==0,"allocation is separate from transfer");
				for(i in 0...100) {
					step=gl.prepareTextureArray(family,80);uploaded+=step.uploadedBytes;copied+=step.copiedBytes;
					check(step.uploadedBytes<=80 && step.copiedBytes<=step.uploadedBytes,"copies obey the shared byte quota");
					if(step.complete)break;
				}
				check(step.complete && uploaded==bytes,"every mip and edge block acknowledged exactly once");
				var fallback=kind=="missing-resident" || kind=="rejected-copy";
				check(copied==(fallback ? 0 : bytes) && gl.getTextureCopiedBytes()-copiedBefore==copied,"copy counters distinguish uploads");
				if(kind=="missing-resident")check(!gl.textureHandles.exists(source.data),"preparation does not upload a missing original");
				if(kind=="rejected-copy")check(!gl.copyImageSupported,"driver rejection disables copies for this context generation");
				if(savedNative!=null){originalHandle.native=savedNative;savedNative=null;GL.deleteTexture(badNative);badNative=null;}
				for(level in 0...levels) {
					if(level>0) {
						reference.dispose();image.texture=source;image.scaleX=image.scaleY=Math.pow(.5,level);
						draw();reference=gl.captureRenderTarget(target.renderTarget);
					}
					image.texture=replica.texture;draw();var actual=gl.captureRenderTarget(target.renderTarget);
					for(y in 0...32)for(x in 0...32)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"copied/fallback mip pixels match original");actual.dispose();
				}
				check(GL.getError()==GL.NO_ERROR,"no leaked GL error after copy/fallback");
				cases.push({kind:kind,bytes:bytes,copied:copied});
			} catch(error:Dynamic)errors.push(kind+": "+Std.string(error));
			if(savedNative!=null)originalHandle.native=savedNative;if(badNative!=null)GL.deleteTexture(badNative);
			gl.cancelTextureArrayPreparation(family);root.dispose();family.dispose();replica.dispose();source.dispose();
			if(reference!=null)reference.dispose();target.dispose();
		}
		gl.compressedTextureCopiesEnabled=enabled;gl.copyImageSupported=supported;runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
