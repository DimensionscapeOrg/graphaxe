package support;

#if !macro
import gx.rendering.macros.VulkanFilterFragment;
#end
import haxe.macro.Expr;
#if sys
import haxe.crypto.Base64;
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Writes the programs that the library's own filters are drawn with on Vulkan, after a change of their shaders:
 *
 *     haxe -cp src -cp tests -lib lime -lib emitter -D lime-opengl --run support.VulkanFilterShaders <path of glslangValidator>
 */
class VulkanFilterShaders {
	static inline final FOLDER = "src/gx/_internal/lime/rendering/vulkan/shaders/filter_";

	/** What is committed of one, as it was when this was compiled. */
	public static macro function committed(name:String):ExprOf<String>
		return macro $v{StringTools.replace(File.getContent(FOLDER + name + ".frag.glsl"), "\r\n", "\n")};

	#if !macro
	/** The shader of each, for OpenGL. */
	public static function sources():Map<String, String> {
		var bloom = new gx.filters.BloomFilter();
		return [
			"backdrop_composite" => @:privateAccess gx.display._internal.BackdropCompositeFilter.buildFragmentShader(null),
			"backdrop_present" => new gx.display._internal.BackdropPresentFilter().getFragmentShaderSource(),
			"bloom_bright" => @:privateAccess bloom.brightPass.getFragmentShaderSource(),
			"bloom_composite" => @:privateAccess bloom.compositePass.getFragmentShaderSource(),
			"color_grade" => new gx.filters.ColorGradeFilter(null).getFragmentShaderSource()
		];
	}

	#if sys
	static function main():Void {
		var compiler = Sys.args()[0];
		if (compiler == null) throw "Which glslangValidator?";
		for (name => source in sources()) {
			var path = FOLDER + name + ".frag", compiled = path + ".spv";
			File.saveContent(path + ".glsl", new VulkanFilterFragment(source).source);
			if (Sys.command(compiler, ["-V", "-S", "frag", "-o", compiled, path + ".glsl"]) != 0) throw name + " doesn't compile";
			File.saveContent(compiled + ".b64", Base64.encode(File.getBytes(compiled)));
			FileSystem.deleteFile(compiled);
		}
	}
	#end
	#end
}
