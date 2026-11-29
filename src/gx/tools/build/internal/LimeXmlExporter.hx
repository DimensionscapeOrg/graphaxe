package gx.tools.build.internal;

import gx.build.BuildCommand;
import gx.build.BuildCondition;
import gx.build.BuildCommand.BuildHookPhase;
import gx.build.ProjectSpec.AssetPackaging;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.PackedTextureManifest;
import sys.FileSystem;

@:dox(hide)
class LimeXmlExporter
{
	public static function export(resolved:ResolvedProject, includeHooks:Bool, ?projectFilePath:String):String
	{
		var projectFileDirectory = projectFilePath != null && projectFilePath.length > 0
			? PathTools.normalize(haxe.io.Path.directory(projectFilePath))
			: resolved.cwd;
		var lines:Array<String> = [];
		lines.push('<?xml version="1.0" encoding="utf-8"?>');
		lines.push("<!-- " + ResolvedProject.GENERATED_XML_MARKER + " -->");
		lines.push("<project>");
		lines.push("\t" + emptyElement("meta", [
			attr("title", resolved.app.title),
			attr("package", resolved.app.packageName),
			attr("version", resolved.app.version),
			attr("company", resolved.app.company)
		]));
		lines.push("\t" + emptyElement("app", [
			attr("main", resolveExportedMainClass(resolved)),
			attr("path", resolveExportPath(resolved, resolved.buildOutputPath(), projectFileDirectory)),
			attr("file", resolved.app.file)
		]));
		if (resolved.app.icon != null && resolved.app.icon.length > 0)
		{
			lines.push("\t" + emptyElement("icon", [attr("path", resolveExportPath(resolved, resolved.app.icon, projectFileDirectory))]));
		}
		for (icon in resolved.app.iconSizes)
		{
			lines.push("\t" + emptyElement("icon", withCondition([
				attr("path", resolveExportPath(resolved, icon.path, projectFileDirectory)),
				attr("size", Std.string(icon.size))
			], icon.condition)));
		}
		lines.push("");
		lines.push("\t" + emptyElement("window", [
			attr("width", Std.string(resolved.window.width)),
			attr("height", Std.string(resolved.window.height)),
			attr("background", intLiteral(resolved.window.background)),
			attr("vsync", boolLiteral(resolved.window.vsync)),
			attr("fps", Std.string(resolved.window.fps)),
			attr("resizable", boolLiteral(resolved.window.resizable)),
			attr("allow-high-dpi", boolLiteral(resolved.window.allowHighDPI)),
			attr("depth-buffer", boolLiteral(resolved.window.depthBuffer)),
			attr("stencil-buffer", boolLiteral(resolved.window.stencilBuffer)),
			attr("fullscreen", optionalBool(resolved.window.fullscreen)),
			attr("hidden", optionalBool(resolved.window.hidden)),
			attr("maximized", optionalBool(resolved.window.maximized)),
			attr("minimized", optionalBool(resolved.window.minimized)),
			attr("borderless", optionalBool(resolved.window.borderless)),
			attr("always-on-top", optionalBool(resolved.window.alwaysOnTop)),
			attr("orientation", resolved.window.orientation),
			attr("hardware", optionalBool(!resolved.window.hardware ? false : null)),
			attr("antialiasing", resolved.window.antialiasing > 0 ? Std.string(resolved.window.antialiasing) : null),
			attr("color-depth", resolved.window.colorDepth > 0 ? Std.string(resolved.window.colorDepth) : null),
			attr("x", resolved.window.x != null ? Std.string(resolved.window.x) : null),
			attr("y", resolved.window.y != null ? Std.string(resolved.window.y) : null)
		]));
		lines.push("");

		for (source in resolved.sources)
		{
			lines.push("\t" + emptyElement("source", [attr("path", resolveExportPath(resolved, source, projectFileDirectory))]));
		}
		lines.push("\t" + emptyElement("source", [attr("path", resolveExportPath(resolved, ResolvedProject.GENERATED_SOURCE_PATH, projectFileDirectory))]));
		lines.push("");

		// Defines before the haxelibs: lime reads a project top to bottom, so a library's include.xml only sees the
		// defines written above it (lime's `windows software-gl` section, which puts Mesa beside the executable, never
		// fired while they came after)
		for (define in resolved.defines)
		{
			lines.push("\t" + emptyElement("define", withCondition([
				attr("name", define.name),
				attr("value", define.value)
			], define.condition)));
		}

		for (library in resolved.libraries)
		{
			lines.push("\t" + emptyElement("haxelib", withCondition([
				attr("name", library.name),
				attr("path", library.path),
				attr("version", library.version)
			], library.condition)));
		}

		for (flag in resolved.haxeflags)
		{
			lines.push("\t" + emptyElement("haxeflag", withCondition([
				attr("name", flag.name),
				attr("value", flag.value)
			], flag.condition)));
		}

		for (library in resolved.nativeLibraries)
		{
			lines.push("\t" + emptyElement("ndll", withCondition([
				attr("name", library.name),
				attr("haxelib", library.haxelib),
				attr("path", resolveExportPath(resolved, library.path, projectFileDirectory))
			], library.condition)));
		}

		if (includeHooks)
		{
			for (hook in resolved.hooks)
			{
				if (hook.environment != null && hook.environment.length > 0) continue;
				if (hook.cwd != null && hook.cwd.length > 0) continue;
				lines.push("\t" + emptyElement(hook.phase == BuildHookPhase.POSTBUILD ? "postbuild" : "prebuild", withCondition([
					attr("command", buildCommandString(hook))
				], hook.condition)));
			}
		}

		for (asset in resolved.assets)
		{
			if (asset.packaging == AssetPackaging.EXTERNAL || resolved.packedAssetRules.exists(asset)) continue;
			var usesProcessedSource = resolved.processedAssetSources != null && resolved.processedAssetSources.exists(asset);
			var processedSource = usesProcessedSource ? resolved.processedAssetSources.get(asset) : null;
			var exportPath = usesProcessedSource ? processedSource : asset.source;
			var runtimeBase = resolveRuntimeBase(asset);
			// Write the individual files when a rule omits source PNGs, or when a
			// single-file rule needs to ship generated siblings outside its own path.
			if (usesProcessedSource && asset.texturePack != null && asset.texturePack.mode == "packed")
			{
				var isDirectory = FileSystem.exists(processedSource) && FileSystem.isDirectory(processedSource);
				var cookedOnly = asset.texturePack.cook && !asset.texturePack.keepRawFallback;
				var manifestPath = resolved.processedAssetManifestPaths.get(asset);
				if ((!isDirectory || cookedOnly) && manifestPath != null)
				{
					var manifest = PackedTextureManifest.parse(manifestPath);
					var stagedRoot = isDirectory ? processedSource : haxe.io.Path.directory(processedSource);
					var paths = [for (path in manifest.entries.keys()) path];
					paths.sort(Reflect.compare);
					for (path in paths)
					{
						for (variant in manifest.entries.get(path).variants)
						{
							var variantPath = resolveExportPath(resolved, PathTools.join(stagedRoot, variant.path), projectFileDirectory);
							var variantRuntimePath = PackedTextureManifest.runtimePath(variant, runtimeBase, isDirectory);
							lines.push(exportAsset(asset, variantPath, variantRuntimePath, null, null));
						}
					}
					continue;
				}
			}
			exportPath = resolveExportPath(resolved, exportPath, projectFileDirectory);
			lines.push(exportAsset(asset, exportPath, runtimeBase, usesProcessedSource ? null : pipeList(asset.include),
				usesProcessedSource ? null : pipeList(asset.exclude)));
		}

		for (pack in resolved.assetPacks)
		{
			lines.push("\t" + emptyElement("assets", withCondition([
				attr("path", resolveExportPath(resolved, pack.sourcePath, projectFileDirectory)),
				attr("rename", pack.runtimePath),
				attr("type", "binary"),
				attr("embed", "false")
			], pack.condition)));
		}

		// Lines under one condition go in one section, so an element written over several of them stays whole
		var rawSection = "";
		for (raw in resolved.rawXmlLines)
		{
			var section = withCondition([], raw.condition).join(" ");
			if (section != rawSection)
			{
				if (rawSection != "") lines.push("	</section>");
				if (section != "") lines.push("	<section " + section + ">");
				rawSection = section;
			}
			lines.push((section != "" ? "		" : "	") + StringTools.trim(raw.xml));
		}
		if (rawSection != "") lines.push("	</section>");

		lines.push("</project>");
		return lines.join("\n");
	}

	private static function exportAsset(asset:gx.build.ProjectSpec.AssetRule, path:String, rename:String, include:String, exclude:String):String
	{
		return "\t" + emptyElement("assets", withCondition([
			attr("path", path),
			attr("rename", rename),
			attr("include", include),
			attr("exclude", exclude),
			// Lime's default on native copies files beside the executable. State both modes explicitly.
			attr("embed", switch (asset.packaging)
			{
				case AssetPackaging.EMBED: "true";
				case AssetPackaging.COPY: "false";
				default: null;
			})
		], asset.condition));
	}

	private static function buildCommandString(hook:BuildCommand):String
	{
		var parts = [hook.command];
		if (hook.args != null)
		{
			for (argument in hook.args)
			{
				if (argument == null || argument.length == 0) continue;
				parts.push(argument.indexOf(" ") >= 0 ? '"' + StringTools.replace(argument, '"', '\\"') + '"' : argument);
			}
		}
		return parts.join(" ");
	}

	private static function withCondition(attributes:Array<String>, condition:BuildCondition):Array<String>
	{
		var results = attributes.copy();
		var ifValue = BuildCondition.toIfAttribute(condition);
		var unlessValue = BuildCondition.toUnlessAttribute(condition);
		if (ifValue != null) results.push(attr("if", ifValue));
		if (unlessValue != null) results.push(attr("unless", unlessValue));
		return results;
	}

	private static function emptyElement(tag:String, attributes:Array<String>):String
	{
		var normalized = [];
		for (attribute in attributes)
		{
			if (attribute == null || attribute.length == 0) continue;
			normalized.push(attribute);
		}
		return "<" + tag + (normalized.length > 0 ? " " + normalized.join(" ") : "") + " />";
	}

	private static function attr(name:String, value:String):String
	{
		return value != null ? name + '="' + escape(value) + '"' : null;
	}

	private static function escape(value:String):String
	{
		return StringTools.replace(StringTools.replace(StringTools.replace(StringTools.replace(StringTools.replace(StringTools.replace(value, "&", "&amp;"), "\"", "&quot;"), "<", "&lt;"), "\n", "&#10;"), "\r", "&#13;"), "\t", "&#9;");
	}

	private static function boolLiteral(value:Bool):String
	{
		return value ? "true" : "false";
	}

	private static function optionalBool(value:Null<Bool>):String
	{
		return value == null ? null : boolLiteral(value);
	}

	private static function intLiteral(value:Int):String
	{
		return "0x" + StringTools.hex(value, 6);
	}

	private static function pipeList(values:Array<String>):String
	{
		if (values == null || values.length == 0) return null;
		var filtered:Array<String> = [];
		for (value in values)
		{
			if (value == null || value.length == 0) continue;
			filtered.push(value);
		}
		return filtered.length > 0 ? filtered.join("|") : null;
	}

	private static function resolveExportedMainClass(resolved:ResolvedProject):String
	{
		return resolved != null && resolved.graphaxe != null ? "gx.build.ProjectBuildApplicationGenerated" : resolved.mainClass;
	}

	private static function resolveRuntimeBase(asset:gx.build.ProjectSpec.AssetRule):String
	{
		if (asset == null) return null;
		return PathTools.normalize(asset.rename != null && asset.rename.length > 0 ? asset.rename : asset.source);
	}

	private static function resolveExportPath(resolved:ResolvedProject, value:String, projectFileDirectory:String):String
	{
		if (value == null || value.length == 0) return value;
		var normalized = PathTools.normalize(value);
		if (projectFileDirectory == null || projectFileDirectory.length == 0 || projectFileDirectory == resolved.cwd)
		{
			return normalized;
		}

		var absolute = PathTools.isAbsolute(normalized) ? normalized : PathTools.toAbsolute(resolved.cwd, normalized);
		return PathTools.relative(projectFileDirectory, absolute);
	}
}
