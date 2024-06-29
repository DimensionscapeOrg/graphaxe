package gx._internal.lime.rendering.vulkan;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.io.Path;
import sys.io.File;
import sys.FileSystem;
import StringTools;
#end

/**
 * Embeds Graphaxe-owned Vulkan shader artifacts into generated Haxe code.
 *
 * The runtime renderer receives Bytes without knowing where build-time shader
 * artifacts live on disk.
 */
@:dox(hide)
class VulkanShaderAssetsMacro
{
	public static macro function embedBase64(name:String):ExprOf<haxe.io.Bytes>
	{
		var path = resolveShaderPath(name);
		var encoded = StringTools.trim(File.getContent(path));
		return macro haxe.crypto.Base64.decode($v{encoded});
	}

	#if macro
	private static function resolveShaderPath(name:String):String
	{
		var relativePath = "gx/_internal/lime/rendering/vulkan/shaders/" + name;
		try
		{
			var resolved = Context.resolvePath(relativePath);
			if (resolved != null && FileSystem.exists(resolved))
			{
				return resolved;
			}
		}
		catch (_:Dynamic) {}

		var macroFile = Context.getPosInfos(Context.currentPos()).file;
		var macroDir = Path.directory(macroFile);
		var fallback = Path.normalize(Path.join([macroDir, "shaders", name]));
		if (FileSystem.exists(fallback))
		{
			return fallback;
		}

		Context.error("Vulkan shader asset not found: " + relativePath, Context.currentPos());
		return relativePath;
	}
	#end
}
