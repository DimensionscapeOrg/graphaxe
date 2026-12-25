package gx.rendering.macros;

#if macro
import haxe.Json;
import haxe.crypto.Base64;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import StringTools;
#end

/**
 * Generates Vulkan shader artifacts for ShaderEffect subclasses with static
 * string shader sources.
 */
class VulkanShaderEffectMacro
{
	#if macro
	private static inline var PRIMARY_SAMPLER:String = "u_texture";
	private static inline var ARTIFACT_FIELD:String = "__graphaxeVulkanShaderArtifact";

	public static macro function build():Array<Field>
	{
		var fields = Context.getBuildFields();
		if (Context.defined("graphaxe_no_vulkan_shaders") || Context.defined("graphaxe-no-vulkan-shaders"))
		{
			return fields;
		}
		if (hasField(fields, "getVulkanShaderArtifact"))
		{
			return fields;
		}

		var localClass = Context.getLocalClass();
		if (localClass == null)
		{
			return fields;
		}
		var classRef = localClass.get();
		if (classRef.pack.join(".") == "gx.rendering" && classRef.name == "ShaderEffect")
		{
			return fields;
		}

		var fragmentSource = extractReturnedString(fields, "getFragmentSource");
		var vertexSource = extractReturnedString(fields, "getVertexSource");
		var fragmentArtifactPath = metadataString(classRef, ["graphaxeVulkanFragment", "vulkanShaderFragment"]);
		var vertexArtifactPath = metadataString(classRef, ["graphaxeVulkanVertex", "vulkanShaderVertex"]);
		var explicitDefaultVertex = metadataBool(classRef, ["graphaxeVulkanUsesDefaultVertex", "vulkanShaderUsesDefaultVertex"]);

		if (fragmentArtifactPath != null && fragmentArtifactPath.length > 0)
		{
			var shader = inferVulkanShaderMetadata(fragmentSource);
			var fragmentBase64 = readBase64Artifact(fragmentArtifactPath);
			var vertexBase64 = vertexArtifactPath != null && vertexArtifactPath.length > 0 ? readBase64Artifact(vertexArtifactPath) : null;
			var usesDefaultVertex = explicitDefaultVertex != null ? explicitDefaultVertex : vertexBase64 == null;
			appendArtifactFields(fields, classRef, shader, fragmentBase64, vertexBase64, usesDefaultVertex);
			return fields;
		}

		if (fragmentSource == null || fragmentSource.length == 0)
		{
			return fields;
		}

		if (vertexSource != null && vertexSource.length > 0)
		{
			Context.warning("Graphaxe Vulkan shader macro skipped `" + className(classRef)
				+ "` because custom vertex ShaderEffect source needs an explicit @:graphaxeVulkanVertex(...) artifact.", classRef.pos);
			return fields;
		}

		var shader = buildVulkanFragmentShader(fragmentSource);
		var spirvBase64 = compileShader(shader.source, "fragment", className(classRef));
		if (spirvBase64 == null || spirvBase64.length == 0)
		{
			return fields;
		}

		appendArtifactFields(fields, classRef, shader, spirvBase64, null, true);

		return fields;
	}

	private static function appendArtifactFields(fields:Array<Field>, classRef:ClassType, shader:ShaderBuildResult, fragmentBase64:String,
			?vertexBase64:String, usesDefaultVertexShader:Bool = true):Void
	{
		fields.push({
			name: ARTIFACT_FIELD,
			access: [APrivate, AStatic],
			kind: FVar(macro:gx.rendering.VulkanShaderArtifact, null),
			pos: classRef.pos
		});

		var uniformExprs:Array<Expr> = [];
		for (uniform in shader.uniforms)
		{
			uniformExprs.push(uniformExpr(uniform));
		}
		var textureExprs:Array<Expr> = [];
		for (texture in shader.textureInputs)
		{
			textureExprs.push(macro $v{texture});
		}
		var uniformArray = {expr: EArrayDecl(uniformExprs), pos: classRef.pos};
		var textureArray = {expr: EArrayDecl(textureExprs), pos: classRef.pos};
		var fragmentBytes = macro gx.rendering.ShaderEffect.decodeVulkanSpirvBase64($v{fragmentBase64});
		var vertexBytes = vertexBase64 != null && vertexBase64.length > 0
			? macro gx.rendering.ShaderEffect.decodeVulkanSpirvBase64($v{vertexBase64})
			: macro null;

		fields.push({
			name: "getVulkanShaderArtifact",
			access: [APublic, AOverride],
			kind: FFun({
				args: [],
				ret: macro:gx.rendering.VulkanShaderArtifact,
				expr: macro {
					if ($i{ARTIFACT_FIELD} == null)
					{
						$i{ARTIFACT_FIELD} = new gx.rendering.VulkanShaderArtifact(
							$e{fragmentBytes},
							$uniformArray,
							$textureArray,
							$e{vertexBytes},
							$v{usesDefaultVertexShader}
						);
					}
					return $i{ARTIFACT_FIELD};
				}
			}),
			pos: classRef.pos
		});
	}

	private static function hasField(fields:Array<Field>, name:String):Bool
	{
		for (field in fields)
		{
			if (field != null && field.name == name) return true;
		}
		return false;
	}

	private static function extractReturnedString(fields:Array<Field>, name:String):String
	{
		for (field in fields)
		{
			if (field == null || field.name != name) continue;
			return switch (field.kind)
			{
				case FFun(fn) if (fn != null && fn.expr != null):
					extractStringReturn(fn.expr);
				default:
					null;
			}
		}
		return null;
	}

	private static function extractStringReturn(expr:Expr):String
	{
		return switch (expr.expr)
		{
			case EBlock(exprs):
				for (candidate in exprs)
				{
					var value = extractStringReturn(candidate);
					if (value != null) return value;
				}
				null;
			case EReturn(value):
				extractStringConstant(value);
			default:
				null;
		}
	}

	private static function extractStringConstant(expr:Expr):String
	{
		if (expr == null) return null;
		return switch (expr.expr)
		{
			case EConst(CString(value, _)):
				value;
			case EBinop(OpAdd, left, right):
				var leftValue = extractStringConstant(left);
				var rightValue = extractStringConstant(right);
				leftValue != null && rightValue != null ? leftValue + rightValue : null;
			default:
				null;
		}
	}

	private static function buildVulkanFragmentShader(effectSource:String):ShaderBuildResult
	{
		var metadata = inferVulkanShaderMetadata(effectSource);
		var uniforms = metadata.uniforms;
		var textureInputs = metadata.textureInputs;
		var transformed = metadata.source;
		var lines = [
			"#version 450",
			"",
			"layout(location = 0) in vec2 v_texCoord;",
			"layout(location = 1) in vec4 v_color;",
			"",
			"layout(set = 0, binding = 0) uniform sampler2D u_texture;",
			"",
			"layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms",
			"{",
			"\tvec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved"
		];
		for (uniform in uniforms)
		{
			lines.push("\t" + uniform.glslType + " " + uniform.name + ";");
		}
		lines.push("};");
		lines.push("");

		for (index in 0...textureInputs.length)
		{
			lines.push("layout(set = 0, binding = " + (2 + index) + ") uniform sampler2D " + textureInputs[index] + ";");
		}
		if (textureInputs.length > 0) lines.push("");

		lines = lines.concat([
			"layout(location = 0) out vec4 outColor;",
			"",
			"vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex)",
			"{",
			"\tvec4 texColor = texture(u_texture, uv);",
			"\ttexColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_graphaxeCore.x);",
			"\treturn texColor;",
			"}",
			"",
			transformed,
			"",
			"void main()",
			"{",
			"\tfloat textureIndex = 0.0;",
			"\tvec4 sampledColor = graphaxeSamplePrimaryTexture(v_texCoord, textureIndex);",
			"\tvec4 vertexColor = v_color;",
			"\tvertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_graphaxeCore.y);",
			"\tvec4 outputColor = graphaxeEffectFragment(v_texCoord, vertexColor, sampledColor, textureIndex);",
			"\tif (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)",
			"\t{",
			"\t\tdiscard;",
			"\t}",
			"\toutColor = outputColor;",
			"}"
		]);
		return {source: lines.join("\n"), uniforms: uniforms, textureInputs: textureInputs};
	}

	private static function inferVulkanShaderMetadata(effectSource:String):ShaderBuildResult
	{
		var uniforms:Array<UniformInfo> = [];
		var textureInputs:Array<String> = [];
		var transformed = effectSource != null && effectSource.length > 0 ? normalizeEffectSource(effectSource, uniforms, textureInputs) : "";
		return {source: transformed, uniforms: uniforms, textureInputs: textureInputs};
	}

	private static function normalizeEffectSource(source:String, uniforms:Array<UniformInfo>, textureInputs:Array<String>):String
	{
		var uniformRegex = ~/uniform\s+(float|vec2|vec4|mat4)\s+([A-Za-z_][A-Za-z0-9_]*)\s*;/g;
		var samplerRegex = ~/uniform\s+sampler2D\s+([A-Za-z_][A-Za-z0-9_]*)\s*;/g;
		var result = source;
		while (uniformRegex.match(result))
		{
			var glslType = uniformRegex.matched(1);
			var name = uniformRegex.matched(2);
			uniforms.push({name: name, glslType: glslType});
			result = uniformRegex.matchedLeft() + uniformRegex.matchedRight();
		}
		while (samplerRegex.match(result))
		{
			var name = samplerRegex.matched(1);
			if (name != PRIMARY_SAMPLER) textureInputs.push(name);
			result = samplerRegex.matchedLeft() + samplerRegex.matchedRight();
		}
		result = result.split("texture2D(").join("texture(");
		result = stripPrecisionDirectives(result);
		return StringTools.trim(result);
	}

	private static function stripPrecisionDirectives(source:String):String
	{
		var lines = source.split("\n");
		var result:Array<String> = [];
		for (line in lines)
		{
			var trimmed = StringTools.trim(line);
			if (trimmed == "#ifdef GL_ES" || trimmed == "#endif" || StringTools.startsWith(trimmed, "precision ")) continue;
			result.push(line);
		}
		return result.join("\n");
	}

	private static function compileShader(source:String, stage:String, owner:String):String
	{
		var folder = makeTemporaryFolder(), name = sanitize(owner) + "." + stage;
		var sourcePath = Path.join([folder, name + ".glsl"]), outputPath = Path.join([folder, name + ".spv"]);
		File.saveContent(sourcePath, source);

		var errors:Array<String> = [], spirvBase64:String = null;
		var modulePath = resolveGlslangModulePath();
		if (modulePath != null) spirvBase64 = compileShaderWithGlslangModule(modulePath, sourcePath, stage, owner, errors);

		var nativeCompiler = spirvBase64 == null || spirvBase64.length == 0 ? resolveNativeShaderCompiler() : null;
		if (nativeCompiler != null) spirvBase64 = compileShaderWithNativeCompiler(nativeCompiler, sourcePath, outputPath, stage, owner, errors);

		deleteTemporaryFolder(folder);
		if (spirvBase64 != null && spirvBase64.length > 0) return spirvBase64;

		if (shouldRequireVulkanShaderCompile() || Context.defined("graphaxe_vulkan_shaders") || Context.defined("graphaxe-vulkan-shaders"))
		{
			var details = errors.length > 0 ? " Last error: " + errors.join(" | ") : "";
			var message = "Graphaxe Vulkan shader macro skipped `" + owner
				+ "` because no GLSL-to-SPIR-V compiler was available. Set GRAPHAXE_GLSLANG_MODULE, GRAPHAXE_SHADER_COMPILER, "
				+ "GRAPHAXE_GLSLANG_VALIDATOR, GRAPHAXE_GLSLC, or install Vulkan SDK/glslangValidator/glslc." + details;
			if (shouldRequireVulkanShaderCompile())
			{
				Context.error(message, Context.currentPos());
			}
			else
			{
				Context.warning(message, Context.currentPos());
			}
		}
		return null;
	}

	/** A folder of this shader's own: other builds may compile one of the same name at the same time. */
	private static function makeTemporaryFolder():String
	{
		var root = Sys.getEnv("TEMP");
		if (root == null) root = Sys.getEnv("TMPDIR");
		if (root == null) root = "/tmp";
		var path:String = null;
		do
		{
			path = Path.join([root, "graphaxe-vulkan-shader-" + StringTools.hex(Std.random(0x3fffffff), 8) + StringTools.hex(Std.random(0x3fffffff), 8)]);
		}
		while (FileSystem.exists(path));
		FileSystem.createDirectory(path);
		return path;
	}

	/** What another program still holds, as a virus scanner may, stays in the system's temporary folder. */
	private static function deleteTemporaryFolder(path:String):Void
	{
		try
		{
			for (entry in FileSystem.readDirectory(path)) FileSystem.deleteFile(Path.join([path, entry]));
			FileSystem.deleteDirectory(path);
		}
		catch (_:Dynamic) {}
	}

	private static function compileShaderWithGlslangModule(modulePath:String, sourcePath:String, stage:String, owner:String, errors:Array<String>):String
	{
		var script = "const fs=require('fs');"
			+ "const glslangModule=require(" + Json.stringify(modulePath) + ");"
			+ "const glslang=glslangModule();"
			+ "const src=fs.readFileSync(process.argv[1],'utf8');"
			+ "const words=glslang.compileGLSL(src," + Json.stringify(stage) + ");"
			+ "const bytes=Buffer.from(words.buffer,words.byteOffset,words.byteLength);"
			+ "process.stdout.write(bytes.toString('base64'));";
		try
		{
			var process = new Process("node", ["-e", script, sourcePath]);
			var output = process.stdout.readAll().toString();
			var error = process.stderr.readAll().toString();
			var exitCode = process.exitCode();
			process.close();
			if (exitCode != 0)
			{
				errors.push("@webgpu/glslang failed for `" + owner + "`: " + trimWarning(error));
				return null;
			}
			return StringTools.trim(output);
		}
		catch (error:Dynamic)
		{
			errors.push("@webgpu/glslang launch failed for `" + owner + "`: " + trimWarning(Std.string(error)));
			return null;
		}
	}

	private static function compileShaderWithNativeCompiler(compiler:NativeShaderCompiler, sourcePath:String, outputPath:String, stage:String, owner:String,
			errors:Array<String>):String
	{
		var args = nativeCompilerArgs(compiler, sourcePath, outputPath, stage);
		try
		{
			var process = new Process(compiler.path, args);
			// glslangValidator says there what is wrong with a shader, glslc with its errors
			var output = process.stdout.readAll().toString();
			var error = process.stderr.readAll().toString();
			var exitCode = process.exitCode();
			process.close();
			if (exitCode != 0 || !FileSystem.exists(outputPath))
			{
				// The file is gone when this is read
				var said = StringTools.replace(output + error, sourcePath, Path.withoutDirectory(sourcePath));
				errors.push(compiler.path + " failed for `" + owner + "`: " + trimWarning(said));
				return null;
			}
			return Base64.encode(File.getBytes(outputPath));
		}
		catch (error:Dynamic)
		{
			errors.push(compiler.path + " launch failed for `" + owner + "`: " + trimWarning(Std.string(error)));
			return null;
		}
	}

	private static function nativeCompilerArgs(compiler:NativeShaderCompiler, sourcePath:String, outputPath:String, stage:String):Array<String>
	{
		return switch (compiler.kind)
		{
			case "glslc":
				["-fshader-stage=" + stage, "-o", outputPath, sourcePath];
			default:
				["-V", "-S", glslangStageName(stage), "-o", outputPath, sourcePath];
		}
	}

	private static function glslangStageName(stage:String):String
	{
		return switch (stage)
		{
			case "fragment": "frag";
			case "vertex": "vert";
			default: stage;
		}
	}

	private static function readBase64Artifact(path:String):String
	{
		var resolved = try Context.resolvePath(path) catch (_:Dynamic) null;
		if (resolved == null || !FileSystem.exists(resolved))
		{
			Context.error("Graphaxe Vulkan shader artifact not found: " + path, Context.currentPos());
		}
		return StringTools.trim(File.getContent(resolved));
	}

	private static function metadataString(classRef:ClassType, names:Array<String>):String
	{
		for (entry in classRef.meta.get())
		{
			if (!metadataNameMatches(entry.name, names) || entry.params == null || entry.params.length == 0) continue;
			return extractStringConstant(entry.params[0]);
		}
		return null;
	}

	private static function metadataBool(classRef:ClassType, names:Array<String>):Null<Bool>
	{
		for (entry in classRef.meta.get())
		{
			if (!metadataNameMatches(entry.name, names) || entry.params == null || entry.params.length == 0) continue;
			return switch (entry.params[0].expr)
			{
				case EConst(CIdent("true")): true;
				case EConst(CIdent("false")): false;
				default: null;
			}
		}
		return null;
	}

	private static function metadataNameMatches(entryName:String, names:Array<String>):Bool
	{
		var normalized = entryName != null && StringTools.startsWith(entryName, ":") ? entryName.substr(1) : entryName;
		for (name in names)
		{
			if (normalized == name) return true;
		}
		return false;
	}

	private static function resolveGlslangModulePath():String
	{
		var candidates = [
			Context.definedValue("graphaxe_vulkan_glslang_module"),
			Context.definedValue("graphaxe-vulkan-glslang-module"),
			Sys.getEnv("GRAPHAXE_GLSLANG_MODULE"),
			Path.join([Sys.getCwd(), "node_modules", "@webgpu", "glslang"]),
			Sys.getEnv("TEMP") != null ? Path.join([Sys.getEnv("TEMP"), "graphaxe-glslang-test", "node_modules", "@webgpu", "glslang"]) : null
		];
		for (candidate in candidates)
		{
			if (candidate != null && candidate.length > 0 && FileSystem.exists(candidate))
			{
				return Path.normalize(candidate);
			}
		}
		return null;
	}

	private static function resolveNativeShaderCompiler():NativeShaderCompiler
	{
		var explicitCandidates = [
			Context.definedValue("graphaxe_vulkan_shader_compiler"),
			Context.definedValue("graphaxe-vulkan-shader-compiler"),
			Context.definedValue("graphaxe_vulkan_glslang_validator"),
			Context.definedValue("graphaxe-vulkan-glslang-validator"),
			Context.definedValue("graphaxe_vulkan_glslc"),
			Context.definedValue("graphaxe-vulkan-glslc"),
			Sys.getEnv("GRAPHAXE_SHADER_COMPILER"),
			Sys.getEnv("GRAPHAXE_GLSLANG_VALIDATOR"),
			Sys.getEnv("GRAPHAXE_GLSLC")
		];
		for (candidate in explicitCandidates)
		{
			var compiler = nativeCompilerFromCandidate(candidate);
			if (compiler != null) return compiler;
		}

		for (candidate in graphaxeShaderToolCandidates())
		{
			var compiler = nativeCompilerFromCandidate(candidate);
			if (compiler != null) return compiler;
		}

		var sdkRoot = Sys.getEnv("VULKAN_SDK");
		var sdkCandidates = sdkRoot != null && sdkRoot.length > 0 ? [
			Path.join([sdkRoot, "Bin", executableName("glslangValidator")]),
			Path.join([sdkRoot, "Bin", executableName("glslc")])
		] : [];
		for (candidate in sdkCandidates)
		{
			var compiler = nativeCompilerFromCandidate(candidate);
			if (compiler != null) return compiler;
		}

		var pathCandidates = [
			executableName("glslangValidator"),
			executableName("glslc"),
			"C:\\Program Files\\RenderDoc\\plugins\\spirv\\glslangValidator.exe",
			"C:\\Program Files (x86)\\RenderDoc\\plugins\\spirv\\glslangValidator.exe"
		];
		for (candidate in pathCandidates)
		{
			var compiler = nativeCompilerFromCandidate(candidate);
			if (compiler != null) return compiler;
		}
		return null;
	}

	private static function graphaxeShaderToolCandidates():Array<String>
	{
		var root = resolveGraphaxeRoot();
		if (root == null) return [];
		return [
			Path.join([root, "tools", "shader-tools", "glslang", "bin", executableName("glslangValidator")]),
			Path.join([root, "tools", "shader-tools", "glslang", "bin", executableName("glslang")]),
			Path.join([root, "tools", "shader-tools", "glslangValidator", "bin", executableName("glslangValidator")]),
			Path.join([root, "tools", "shader-tools", "glslangValidator", "bin", executableName("glslang")]),
			Path.join([root, "tools", "shader-tools", "shaderc", "bin", executableName("glslc")]),
			Path.join([root, "tools", "shader-tools", "glslc", "bin", executableName("glslc")])
		];
	}

	private static function resolveGraphaxeRoot():String
	{
		var macroPath = try Context.resolvePath("gx/rendering/macros/VulkanShaderEffectMacro.hx") catch (_:Dynamic) null;
		if (macroPath == null) return null;
		return Path.normalize(Path.join([Path.directory(macroPath), "..", "..", "..", ".."]));
	}

	private static function nativeCompilerFromCandidate(candidate:String):NativeShaderCompiler
	{
		if (candidate == null || candidate.length == 0) return null;
		var normalized = Path.normalize(candidate);
		if (!FileSystem.exists(normalized) && !canLaunchProcess(candidate, ["--version"])) return null;
		return {path: FileSystem.exists(normalized) ? normalized : candidate, kind: inferNativeCompilerKind(candidate)};
	}

	private static function inferNativeCompilerKind(path:String):String
	{
		var lower = path != null ? path.toLowerCase() : "";
		return lower.indexOf("glslc") >= 0 ? "glslc" : "glslangValidator";
	}

	private static function executableName(name:String):String
	{
		return Sys.systemName() == "Windows" ? name + ".exe" : name;
	}

	private static function canLaunchProcess(command:String, args:Array<String>):Bool
	{
		try
		{
			var process = new Process(command, args);
			process.stdout.readAll();
			process.stderr.readAll();
			var exitCode = process.exitCode();
			process.close();
			return exitCode == 0;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function trimWarning(value:String):String
	{
		var trimmed = value != null ? StringTools.trim(value) : "";
		if (trimmed.length > 700) return trimmed.substr(0, 700) + "...";
		return trimmed;
	}

	private static function shouldRequireVulkanShaderCompile():Bool
	{
		var envValue = Sys.getEnv("GRAPHAXE_REQUIRE_VULKAN_SHADERS");
		return Context.defined("graphaxe_require_vulkan_shaders")
			|| Context.defined("graphaxe-require-vulkan-shaders")
			|| envValue == "1"
			|| envValue == "true";
	}

	private static function uniformExpr(uniform:UniformInfo):Expr
	{
		var typeExpr = switch (uniform.glslType)
		{
			case "float": macro gx.rendering.ShaderUniformType.FLOAT1;
			case "vec2": macro gx.rendering.ShaderUniformType.FLOAT2;
			case "vec4": macro gx.rendering.ShaderUniformType.FLOAT4;
			case "mat4": macro gx.rendering.ShaderUniformType.MATRIX4;
			default: macro gx.rendering.ShaderUniformType.FLOAT1;
		}
		var values = defaultUniformValues(uniform.glslType);
		var valueExprs = [for (value in values) macro $v{value}];
		var valueArray = {expr: EArrayDecl(valueExprs), pos: Context.currentPos()};
		return macro new gx.rendering.ShaderUniform($v{uniform.name}, $typeExpr, $valueArray);
	}

	private static function defaultUniformValues(glslType:String):Array<Float>
	{
		return switch (glslType)
		{
			case "float": [0.0];
			case "vec2": [0.0, 0.0];
			case "vec4": [0.0, 0.0, 0.0, 0.0];
			case "mat4": [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0];
			default: [0.0];
		}
	}

	private static function className(classRef:ClassType):String
	{
		return (classRef.pack.length > 0 ? classRef.pack.join(".") + "." : "") + classRef.name;
	}

	private static function sanitize(value:String):String
	{
		var result = new StringBuf();
		for (index in 0...value.length)
		{
			var code = value.charCodeAt(index);
			var valid = (code >= "A".code && code <= "Z".code)
				|| (code >= "a".code && code <= "z".code)
				|| (code >= "0".code && code <= "9".code);
			result.add(valid ? value.charAt(index) : "_");
		}
		return result.toString();
	}
	#end
}

#if macro
private typedef UniformInfo =
{
	var name:String;
	var glslType:String;
}

private typedef ShaderBuildResult =
{
	var source:String;
	var uniforms:Array<UniformInfo>;
	var textureInputs:Array<String>;
}

private typedef NativeShaderCompiler =
{
	var path:String;
	var kind:String;
}
#end
