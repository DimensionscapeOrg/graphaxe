package gx.rendering.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
 * Gives the filters of a build with Vulkan their programs: from the shader they return, if that is one string and there is
 * something to compile it with, or from the file that `@:graphaxeVulkanFragment` names.
 */
@:dox(hide)
@:access(gx.rendering.macros.VulkanShaderEffectMacro)
class VulkanFilterMacro
{
	#if macro
	public static macro function build():Array<Field>
	{
		var fields = Context.getBuildFields();
		if (!Context.defined("lime_vulkan") && !Context.defined("lime-vulkan")) return fields;
		if (Context.defined("graphaxe_no_vulkan_shaders") || Context.defined("graphaxe-no-vulkan-shaders")) return fields;
		if (VulkanShaderEffectMacro.hasField(fields, "getVulkanShaderArtifact")) return fields;
		var fragment = VulkanShaderEffectMacro.extractReturnedString(fields, "getFragmentShaderSource");
		if (fragment == null || fragment.length == 0) return fields;
		var classRef = Context.getLocalClass().get(), name = VulkanShaderEffectMacro.className(classRef);
		var path = VulkanShaderEffectMacro.metadataString(classRef, ["graphaxeVulkanFragment"]);
		// The library's others are drawn by programs that are written for Vulkan
		if (path == null && (classRef.pack.join(".") == "gx.filters" || classRef.pack.join(".") == "gx.display._internal")) return fields;
		var shader = new VulkanFilterFragment(fragment);
		if (shader.problem != null)
		{
			Context.warning("With Vulkan `" + name + "` is drawn without its shader: " + shader.problem + ".", classRef.pos);
			return fields;
		}
		var program = path != null ? VulkanShaderEffectMacro.readBase64Artifact(path) : VulkanShaderEffectMacro.compileShader(shader.source, "fragment", name);
		if (program == null || program.length == 0) return fields;
		VulkanShaderEffectMacro.appendArtifactFields(fields, classRef, {
			source: shader.source,
			uniforms: [for (uniform in shader.uniforms) {name: uniform.name, glslType: uniform.type}],
			textureInputs: shader.textures
		}, program, null, true);
		return fields;
	}
	#end
}
