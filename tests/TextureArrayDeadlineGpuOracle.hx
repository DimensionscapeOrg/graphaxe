package;

import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureReplica;
import gx.textures.TexturePayloadSnapshot;
import gx.utils.TimeTools;
import support.Ktx2Fixture;

/** Explicit-deadline transport checks, separate from timing/performance assertions. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.runtime.GraphaxeRuntime)
class TextureArrayDeadlineGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var checks=0,errors:Array<String>=[];
		function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
		gl.getMaxTextureSize();
		for(compressed in [false,true]) {
			var textures=[for(i in 0...2)compressed ? Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,1,false,i)) : Texture.fromColor(16,16,0x123456+i)];
			var replicas=[for(texture in textures)new TextureReplica(texture.data)],family=new TextureArrayFamily("deadline");
			family.addTextureDataBatch([for(replica in replicas)replica.texture.data]);
			var bytes=TexturePayloadSnapshot.storageBytes(textures[0].data)*2,baseline=gl.getVideoMemoryBytes();
			try {
				for(invalid in [Math.NaN,Math.POSITIVE_INFINITY]) {
					var rejected=false;try gl.prepareTextureArray(family,65536,invalid)catch(_:Dynamic)rejected=true;
					check(rejected,"non-finite deadline is rejected; omit it for unbounded explicit work");
				}
				var step=gl.prepareTextureArray(family,65536,TimeTools.nowSeconds()-1);
				check(!step.complete && step.allocatedBytes==0 && step.uploadedBytes==0,"expired deadline allocates/uploads nothing");
				check(gl.getVideoMemoryBytes()==baseline,"expired deadline preserves the GPU ledger");
				step=gl.prepareTextureArray(family,65536,TimeTools.nowSeconds()+1);
				check(!step.complete && step.allocatedBytes==bytes && step.uploadedBytes==0,"allocation remains its own indivisible acknowledgement");
				step=gl.prepareTextureArray(family,65536,TimeTools.nowSeconds()-1);
				check(!step.complete && step.allocatedBytes==0 && step.uploadedBytes==0,"expired upload deadline preserves partial storage");
				// A sub-row allowance cannot transfer anything. It must not touch driver state
				// while the scheduler is waiting for enough work budget.
				var alignment:Dynamic=lime.graphics.opengl.GL.getParameter(lime.graphics.opengl.GL.UNPACK_ALIGNMENT);
				lime.graphics.opengl.GL.pixelStorei(lime.graphics.opengl.GL.UNPACK_ALIGNMENT,8);
				step=gl.prepareTextureArray(family,63);
				var untouched=lime.graphics.opengl.GL.getParameter(lime.graphics.opengl.GL.UNPACK_ALIGNMENT)==8;
				lime.graphics.opengl.GL.pixelStorei(lime.graphics.opengl.GL.UNPACK_ALIGNMENT,alignment);
				check(!step.complete && step.uploadedBytes==0 && step.allocatedBytes==0 && untouched,"sub-row preparation yields without changing GL unpack state");
				var uploaded=0;
				for(i in 0...100) {
					step=gl.prepareTextureArray(family,64,TimeTools.nowSeconds()+1);uploaded+=step.uploadedBytes;
					check(step.uploadedBytes<=64 && step.allocatedBytes==0,"deadline never increases the byte allowance or reallocates");
					if(step.complete)break;
				}
				check(step.complete && uploaded==bytes,"yielded storage resumes to exactly one full upload");
				step=gl.prepareTextureArray(family,65536);
				check(step.complete && step.uploadedBytes==0 && step.allocatedBytes==0,"omitted deadline retains completed byte-only behavior");
				gl.cancelTextureArrayPreparation(family);
				check(gl.getVideoMemoryBytes()==baseline,"cancellation releases the prepared generation");
				check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"deadline lifecycle has no GL errors");
			} catch(error:Dynamic)errors.push("compressed="+compressed+": "+Std.string(error));
			gl.cancelTextureArrayPreparation(family);family.dispose();for(replica in replicas)replica.dispose();for(texture in textures)texture.dispose();
		}
		return {success:errors.length==0,assertions:checks,errors:errors};
	}
}
