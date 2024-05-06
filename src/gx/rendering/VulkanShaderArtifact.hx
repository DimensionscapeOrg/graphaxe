package gx.rendering;

import haxe.io.Bytes;
#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;
import sys.io.File;
import StringTools;
#end

/**
 * Precompiled Vulkan shader payload and binding metadata for a ShaderMaterial.
 */
class VulkanShaderArtifact
{
	/** Fragment SPIR-V compiled for Graphaxe's Vulkan shader-material ABI. */
	public var fragmentSpirv(default, null):Bytes;
	/** Optional vertex SPIR-V. Null means Graphaxe's standard Vulkan vertex path. */
	public var vertexSpirv(default, null):Bytes;
	/** Uniform layout written into binding 1 after the reserved Graphaxe core vec4. */
	public var uniformLayout(default, null):Array<ShaderUniform>;
	/** Auxiliary texture input names mapped to bindings 2..5 in order. */
	public var textureInputNames(default, null):Array<String>;
	/** Whether the artifact can use the standard Graphaxe Vulkan vertex shader. */
	public var usesDefaultVertexShader(default, null):Bool;

	public function new(fragmentSpirv:Bytes, ?uniformLayout:Array<ShaderUniform>, ?textureInputNames:Array<String>, ?vertexSpirv:Bytes,
			usesDefaultVertexShader:Bool = true)
	{
		this.fragmentSpirv = fragmentSpirv;
		this.vertexSpirv = vertexSpirv;
		this.uniformLayout = cloneUniformLayout(uniformLayout);
		this.textureInputNames = textureInputNames != null ? textureInputNames.copy() : [];
		this.usesDefaultVertexShader = usesDefaultVertexShader;
	}

	private static function cloneUniformLayout(source:Array<ShaderUniform>):Array<ShaderUniform>
	{
		var result:Array<ShaderUniform> = [];
		if (source == null) return result;
		for (uniform in source)
		{
			if (uniform != null) result.push(uniform.clone());
		}
		return result;
	}

	/**
	 * Embeds a base64-encoded SPIR-V artifact at compile time.
	 *
	 * The path is resolved through the Haxe class path, for example
	 * `showcase/core/vulkan/shaders/wave.frag.spv.b64`.
	 */
	public static macro function embedBase64(path:String):ExprOf<Bytes>
	{
		#if macro
		var resolved = try Context.resolvePath(path) catch (_:Dynamic) null;
		if (resolved == null || !FileSystem.exists(resolved))
		{
			Context.error("Vulkan shader artifact not found: " + path, Context.currentPos());
		}
		var encoded = StringTools.trim(File.getContent(resolved));
		return macro haxe.crypto.Base64.decode($v{encoded});
		#else
		return macro null;
		#end
	}
}
