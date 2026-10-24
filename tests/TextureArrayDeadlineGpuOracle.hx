package;

import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureReplica;
import gx.textures.TexturePayloadSnapshot;
import gx.utils.TimeTools;
import support.Ktx2Fixture;
import lime.graphics.opengl.GL;

/** Explicit-deadline transport checks, separate from timing/performance assertions. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.textures.TextureData)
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
				// Deterministic name-only states avoid relying on a machine being slow enough
				// to cross a deadline in glGenTextures during this correctness check.
				function pendingName():gx.rendering.TextureHandle {
					var plan=new gx.textures._internal.TextureArrayPreparation(family);
					var value=gl.createTextureHandle(GL.createTexture(),family.width,family.height,family.mipMapping,false,false,GL.TEXTURE_2D_ARRAY,family.layerCount);
					value.preparation=plan;value.preparationStoragePending=true;value.layerSources=plan.sources.copy();value.layerRevisions=[for(_ in plan.sources)-1];
					gl.textureArrayHandles.set(family,value);for(data in plan.sources)if(data!=null)data.__registerContext(gl);
					gl.textureMemory.set(value,1,0);return value;
				}
				var provisional=pendingName(),nativeName=provisional.native;
				step=gl.prepareTextureArray(family,0);
				check(step.allocationPending && step.allocatedBytes==0 && step.uploadedBytes==0 && gl.getVideoMemoryBytes()==baseline,"name-only yield claims no GPU storage");
				step=gl.prepareTextureArray(family,65536,TimeTools.nowSeconds()-1);
				check(!step.complete && step.allocatedBytes==0 && provisional.preparationStoragePending,"expired resume leaves storage pending");
				var sampled=false;try gl.prepareTextureArrayBinding(family,0)catch(_:Dynamic)sampled=true;
				check(sampled,"name-only array cannot be sampled or implicitly completed");
				step=gl.prepareTextureArray(family,65536);
				check(!step.allocationPending && step.allocatedBytes==bytes && step.uploadedBytes==0 && provisional.native==nativeName,"resume allocates exactly once with the existing name");
				step=gl.prepareTextureArray(family,65536);check(step.complete && step.uploadedBytes==bytes,"resumed storage fills normally");
				gl.cancelTextureArrayPreparation(family);check(gl.getVideoMemoryBytes()==baseline,"resumed storage cancellation restores accounting");
				provisional=pendingName();gl.cancelTextureArrayPreparation(family);
				check(!gl.textureArrayHandles.exists(family) && gl.getVideoMemoryBytes()==baseline,"cancelling a name-only object retires it without invented byte releases");
				provisional=pendingName();replicas[0].texture.data.__markContentUpdated();
				check(!gl.textureArrayHandles.exists(family) && provisional.preparation==null && gl.getVideoMemoryBytes()==baseline,"pixel notification immediately retires a name-only object");
				// Exercise the independent frozen-plan guard without its eager notification.
				provisional=pendingName();replicas[0].texture.data.__revision++;
				var stale=false;try gl.prepareTextureArray(family,65536)catch(_:Dynamic)stale=true;
				check(stale && !gl.textureArrayHandles.exists(family) && gl.getVideoMemoryBytes()==baseline,"stale name-only generation retires before storage allocation");
				if(compressed) {
					provisional=pendingName();var generation=gl.getTextureGeneration();gl.invalidate();
					check(gl.getTextureGeneration()!=generation && !gl.textureArrayHandles.exists(family) && provisional.preparation==null,"context invalidation retires name-only preparation");
					step=gl.prepareTextureArray(family,65536);
					check(step.allocatedBytes==bytes && !step.allocationPending,"new context generation allocates fresh storage normally");
					gl.cancelTextureArrayPreparation(family);
				}
				check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"deadline lifecycle has no GL errors");
			} catch(error:Dynamic)errors.push("compressed="+compressed+": "+Std.string(error));
			gl.cancelTextureArrayPreparation(family);family.dispose();for(replica in replicas)replica.dispose();for(texture in textures)texture.dispose();
		}
		return {success:errors.length==0,assertions:checks,errors:errors};
	}
}
