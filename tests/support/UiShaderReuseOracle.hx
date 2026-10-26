package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.filters.BlurFilter;
import gx.filters.FragmentFilter;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.SDFMaterial;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import lime.graphics.opengl.GL;

/** Shared native/WebGL oracle. Pixel controls use single-source SDF and separately keyed blur passes. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.filters.BlurFilter)
class UiShaderReuseOracle {
	public static function run(context:GLRenderContext):Dynamic {
		var checks=0,errors:Array<String>=[],sources:Array<Texture>=[],root=new Sprite(),painter=new Painter();
		var target=new RenderTexture(null,128,20,true,false,1),saved=context.getMaxBatchTextureSlots();
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<16)errors.push(label);}
		function same(a:BitmapData,b:BitmapData,label:String):Void {
			var equal=true;
			for(y in 0...a.height)for(x in 0...a.width) {
				var av=a.getPixel32(x,y),bv=b.getPixel32(x,y);
				for(shift in [0,8,16,24])if(Math.abs(((av>>>shift)&255)-((bv>>>shift)&255))>1)equal=false;
			}
			check(equal,label);
		}
		function draw():Void painter.renderToTarget(root,context,target.renderTarget,128,20,new Matrix(),1,0x152030,1,true);
		try {
			var limit=Std.int(Math.min(8,saved));
			check(limit>=4,"Fixture requires four native/WebGL texture slots");
			context.maxBatchTextureSlots=limit;
			for(i in 0...8) {
				var t=Texture.fromColor(12,12,0x537799+i*0x10201,.55+i*.04,new TextureOptions(1,false,i%2==0));
				t.data.automaticBatching=false;sources.push(t);
			}
			for(msdf in [false,true])for(mode in [SDFMaterial.MODE_BASIC,SDFMaterial.MODE_OUTLINE,SDFMaterial.MODE_GLOW,SDFMaterial.MODE_SHADOW]) {
				root.removeChildren(0,-1,true);
				for(i in 0...8) {
					var material=new SDFMaterial(.2,.4);material.texture=sources[i];material.mode=mode;material.multiChannel=msdf;
					material.outerColor=0xBB6644;material.outerThreshold=.15;material.outerAlphaStart=.7;material.shadowOffsetX=1;
					var image=new Image(sources[i]);image.material=material;image.x=i*16;root.addChild(image);
				}
				// Make the single-source control ready before counting the multi-source family.
				context.maxBatchTextureSlots=1;draw();context.maxBatchTextureSlots=limit;
				var programs=context.shaderProgramCompilations;
				for(count in [2,3,4,5,6,7,8,5,3,8,5]) {
					if(count>limit)continue;
					for(i in 0...8)root.getChildAt(i).visible=i<count;
					draw();var actual=context.captureRenderTarget(target.renderTarget);
					var handle=context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,count,mode==SDFMaterial.MODE_SHADOW),capacity=handle.samplerLocations.length;
					check(capacity==gx.rendering._internal.SamplerProgramCapacity.resolve(count,limit),"SDF uses bounded compatible capacities");
					for(i in count...capacity)check(Std.int(GL.getUniform(handle.program,handle.samplerLocations[i]))==0,"Unused SDF sampler aliases valid unit zero");
					if(count<capacity) {
						GL.useProgram(handle.program);GL.uniform1i(handle.samplerLocations[count],7);context.invalidateRenderStateCache();
						draw();check(Std.int(GL.getUniform(handle.program,handle.samplerLocations[count]))==0,"External invalidation resets unused SDF samplers");
					}
					context.maxBatchTextureSlots=1;draw();context.maxBatchTextureSlots=limit;
					var reference=context.captureRenderTarget(target.renderTarget);same(actual,reference,"Shared SDF program matches single-source pixels: "+mode+" / "+msdf);
					actual.dispose();reference.dispose();check(GL.getError()==GL.NO_ERROR,"SDF leaves no GL error");
				}
				check(context.shaderProgramCompilations-programs==(limit>4 ? 3 : 2),"SDF creates one program per compatible capacity, not per live count");
				if(limit>=6) {
					context.maxBatchTextureSlots=6;
					var odd=context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,5);
					check(odd==context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,6) && odd.samplerLocations.length==6,"Odd terminal SDF capacity respects the slot limit");
				}
				context.maxBatchTextureSlots=limit;
				var bounded=context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,3,true);
				check(bounded==context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,4,true)
					&& bounded!=context.getDistanceFieldProgram(MULTI_SAMPLER,mode,msdf,4,false),"Source-sampling contract stays separate while sharing capacity");
			}
			var blur=new BlurFilter(),horizontal:FragmentFilter=blur.horizontalPass,vertical:FragmentFilter=blur.verticalPass;
			var temp=new RenderTexture(null,32,16,true,false,1),output=new RenderTexture(null,32,16,true,false,1);
			var hControl=new IndependentBlurPass(horizontal,"h"),vControl=new IndependentBlurPass(vertical,"v");
			var before=context.shaderProgramCompilations;
			for(strength in [.5,2.,4.]) {
				blur.horizontalPass.strength=strength;blur.verticalPass.strength=strength*.7;
				horizontal.runPass(context,temp,sources[0],32,16,horizontal);
				vertical.runPass(context,output,temp,32,16,vertical);
				check(context.shaderProgramCompilations-before==(strength==.5 ? 1 : 3),"Blur axes reuse one program as uniforms change");
				var actual=context.captureRenderTarget(output.renderTarget);
				hControl.runPass(context,temp,sources[0],32,16,hControl);vControl.runPass(context,output,temp,32,16,vControl);
				var reference=context.captureRenderTarget(output.renderTarget);same(actual,reference,"Shared blur axes match independently keyed programs");actual.dispose();reference.dispose();
			}
			hControl.dispose();vControl.dispose();blur.dispose();temp.dispose();output.dispose();
			check(GL.getError()==GL.NO_ERROR,"Blur leaves no GL error");
			check(context.simpleQuadVertexBuffer!=null && context.simpleQuadProgram==null,"Direct filters create shared geometry without an unused ordinary quad shader");
			root.removeChildren(0,-1,true);root.addChild(new gx.display.Quad(12,12,0x55CCAA));draw();
			check(context.simpleQuadProgram!=null,"A later ordinary quad lazily initializes its own program");
			var quad=context.captureRenderTarget(target.renderTarget);check(quad.getPixel32(2,2)==0xFF55CCAA,"Ordinary quad still renders with the previously shared geometry");quad.dispose();
		} catch(e:Dynamic)errors.push(Std.string(e));
		root.dispose();target.dispose();for(source in sources)source.dispose();context.maxBatchTextureSlots=saved;
		return {success:errors.length==0,assertions:checks,errors:errors};
	}
}

private class IndependentBlurPass extends FragmentFilter {
	var source:FragmentFilter;
	var suffix:String;
	public function new(source:FragmentFilter,suffix:String){super();this.source=source;this.suffix=suffix;}
	override public function getProgramKey():String return super.getProgramKey()+":"+suffix;
	override public function getFragmentShaderSource():String return source.getFragmentShaderSource();
	override public function getUniforms():Array<gx.filters.FilterUniform> {source.setPassSize(getCacheWidth(),getCacheHeight());return source.getUniforms();}
}
