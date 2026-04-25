package support;

import gx.display.MeshBatch;
import gx.math.Rectangle;
import gx.rendering.Material;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.textures.Texture;

/** Isolated CPU-emission A/B; no shaping, rasterization, GPU submission or app-state changes. */
@:access(gx.display.MeshBatch)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
class TextQuadEmissionBenchmark {
	static inline var GLYPHS = 1024;
	// Native samples exceed the platform clock's millisecond granularity; keep portable smoke runs short.
	static inline var PASSES = #if cpp 256 #else 32 #end;
	static inline var SAMPLES = 7;
	public static function run():Dynamic {
		var page = Texture.fromColor(128,128,0xFFFFFF,1);
		var textures = [for (i in 0...64) Texture.fromTexture(page,new Rectangle(i%8*16,Std.int(i/8)*16,8+i%8,10+i%4))];
		var direct = new GraphaxeTextMeshRenderer(), image = new GraphaxeTextMeshRenderer();
		direct.contentMaterial = new EmissionBenchMaterial(true); image.contentMaterial = new EmissionBenchMaterial(false);
		function emit(renderer:GraphaxeTextMeshRenderer):Void {
			renderer.clear();
			for (i in 0...GLYPHS) renderer.addGlyph(textures[i%64],i%64*10,Std.int(i/64)*17,0.9,0.9,0x65D1BC,0.75);
		}
		var checks = 0, failures:Array<String> = [];
		var timings:Array<Dynamic> = [];
		try {
			for (i in 0...4) { emit(direct); emit(image); }
			var a = direct.primaryContentBatch, b = image.primaryContentBatch;
			for (i in 0...a.numVertices*8) {
				checks++; if (a.vertexData.rawData[i] != b.vertexData.rawData[i] && failures.length < 5) failures.push('vertex '+i);
			}
			for (i in 0...a.numIndices) {
				checks++; if (a.indexData.rawData[i] != b.indexData.rawData[i] && failures.length < 5) failures.push('index '+i);
			}
			function measure(renderer:GraphaxeTextMeshRenderer):Dynamic {
				var vertices = renderer.primaryContentBatch.vertexData.rawData, indices = renderer.primaryContentBatch.indexData.rawData;
				EmissionBenchMaterial.copies = 0;
				#if cpp
				cpp.vm.Gc.run(false); cpp.vm.Gc.enable(false);
				var memoryBefore = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT);
				#end
				var elapsed:Float;
				try {
					var start = haxe.Timer.stamp();
					for (i in 0...PASSES) emit(renderer);
					elapsed = haxe.Timer.stamp()-start;
				} catch (error:Dynamic) {
					#if cpp
					cpp.vm.Gc.enable(true);
					#end
					throw error;
				}
				#if cpp
				var allocated = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT)-memoryBefore;
				cpp.vm.Gc.enable(true);
				#else
				var allocated:Null<Float> = null;
				#end
				return {microsecondsPerGlyph:elapsed*1000000/(PASSES*GLYPHS),heapBytes:allocated,materialCopies:EmissionBenchMaterial.copies,
					helperImageRetained:@:privateAccess renderer._contentLayer.glyphHelper != null,
					buffersRetained:vertices == renderer.primaryContentBatch.vertexData.rawData && indices == renderer.primaryContentBatch.indexData.rawData};
			}
			for (i in 0...SAMPLES) {
				// Alternate order to reduce systematic warm/cache/clock bias.
				var d:Dynamic, old:Dynamic;
				if (i%2 == 0) { d=measure(direct); old=measure(image); } else { old=measure(image); d=measure(direct); }
				timings.push({direct:d,image:old});
			}
		} catch (error:Dynamic) { failures.push(Std.string(error)); }
		direct.dispose(); image.dispose(); for (texture in textures) texture.dispose(); page.dispose();
		return {success:failures.length == 0,assertions:checks,details:failures,glyphsPerSample:GLYPHS*PASSES,samples:timings,
			note:'Paired warm CPU emission only; Image compatibility path, same material type and geometry. Native heap delta includes uncollected garbage and incidental threads, not total process memory or FPS.'};
	}
	static function main():Void { Sys.println(haxe.Json.stringify(run())); }
}

private class EmissionBenchMaterial extends Material {
	public static var copies = 0;
	var direct:Bool;
	public function new(direct:Bool = true) { super(); this.direct=direct; }
	public override function supportsDirectQuadWriting():Bool return direct;
	public override function clone():Material { var copy = new EmissionBenchMaterial(direct); copy.copyFrom(this); return copy; }
	public override function copyFrom(other:Material):Void { copies++; super.copyFrom(other); }
}
