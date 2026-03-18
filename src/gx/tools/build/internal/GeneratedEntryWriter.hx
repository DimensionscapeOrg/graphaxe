package gx.tools.build.internal;

import sys.FileSystem;
import sys.io.File;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;

@:dox(hide)
class GeneratedEntryWriter
{
	public static function write(resolved:ResolvedProject):String
	{
		var sourceDirectory = PathTools.join(resolved.cwd, ResolvedProject.GENERATED_SOURCE_PATH);
		deletePath(sourceDirectory);
		var packageDirectory = PathTools.join(sourceDirectory, "gx/build");
		PathTools.ensureDirectory(PathTools.join(sourceDirectory, "gx"));
		PathTools.ensureDirectory(packageDirectory);
		GeneratedAssetCatalogWriter.write(resolved);

		var outputPath = PathTools.join(packageDirectory, "ProjectBuildRuntimeGenerated.hx");
		File.saveContent(outputPath, buildSource(resolved));
		File.saveContent(PathTools.join(packageDirectory, "ProjectBuildApplicationGenerated.hx"), buildApplicationSource(resolved));
		return outputPath;
	}

	private static function deletePath(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path))
			{
				deletePath(PathTools.join(path, entry));
			}
			FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}

	private static function buildSource(resolved:ResolvedProject):String
	{
		var assetCatalogPackage = resolved.assetCatalog != null && resolved.assetCatalog.packageName != null && resolved.assetCatalog.packageName.length > 0
			? resolved.assetCatalog.packageName
			: resolved.app.packageName + ".assets";
		var lines:Array<String> = [];
		lines.push("package gx.build;");
		lines.push("");
		lines.push("import " + assetCatalogPackage + ".AssetCatalogGenerated;");
		lines.push("import lime.app.Application;");
		lines.push("import gx.assets.AssetCatalog;");
		lines.push("import gx.GraphaxeConfig;");
		lines.push("import gx._internal.lime.GraphaxeApplication;");
		lines.push("import gx.rendering.AntialiasMode;");
		lines.push("import gx.rendering.FXAAQuality;");
		lines.push("import gx.rendering.RenderBackend;");
		lines.push("import gx.rendering.SMAAQuality;");
		lines.push("import gx.runtime.MainLoopSettings;");
		lines.push("");
		lines.push("@:keep");
		lines.push("class ProjectBuildRuntimeGenerated");
		lines.push("{");
		lines.push("\tpublic static function tryApply(app:Application, mainClassName:String):Void");
		lines.push("\t{");
		lines.push('\t\tif (mainClassName != "' + escapeLiteral(resolved.mainClass) + '") return;');
		lines.push("\t\tif (Std.isOfType(app, GraphaxeApplication))");
		lines.push("\t\t{");
		if (resolved.graphaxe != null)
		{
			lines.push("\t\t\tcast(app, GraphaxeApplication).setProjectConfig(createGraphaxeConfig());");
		}
		lines.push("\t\t\tcast(app, GraphaxeApplication).setProjectAssetCatalog(createAssetCatalog());");
		lines.push("\t\t}");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function createAssetCatalog():AssetCatalog");
		lines.push("\t{");
		lines.push("\t\treturn AssetCatalogGenerated.create();");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function createGraphaxeConfig():GraphaxeConfig");
		lines.push("\t{");
		if (resolved.graphaxe == null)
		{
			lines.push("\t\treturn null;");
		}
		else
		{
			var mainLoopExpr = resolved.graphaxe.mainLoop != null
				? 'new MainLoopSettings("${escapeLiteral(resolved.graphaxe.mainLoop.mode)}", "${escapeLiteral(resolved.graphaxe.mainLoop.profile)}", ${floatLiteral(resolved.graphaxe.mainLoop.targetFrameRate)}, "${escapeLiteral(resolved.graphaxe.mainLoop.vsyncMode)}", "${escapeLiteral(resolved.graphaxe.mainLoop.frameMetricsMode)}")'
				: "null";
			var antialiasExpr = antialiasModeLiteral(resolved.graphaxe.antialiasMode);
			lines.push('\t\tvar config = new GraphaxeConfig(${resolved.graphaxe.stageWidth}, ${resolved.graphaxe.stageHeight}, ${hexLiteral(resolved.graphaxe.clearColor)}, ${floatLiteral(resolved.graphaxe.clearAlpha)}, ${floatLiteral(resolved.graphaxe.contentScaleFactor)}, ${resolved.graphaxe.autoClear}, ${resolved.graphaxe.antialiasing}, "${escapeLiteral(resolved.graphaxe.graphicsProfile)}", ${resolved.graphaxe.allowGraphicsProfileFallback}, "${escapeLiteral(resolved.graphaxe.scaleMode)}", "${escapeLiteral(resolved.graphaxe.stageAlign)}", ${mainLoopExpr}, ${antialiasExpr});');
			lines.push("\t\t#if graphaxe_force_vulkan");
			lines.push("\t\tconfig.renderBackend = RenderBackend.VULKAN;");
			lines.push("\t\t#elseif graphaxe_force_opengl");
			lines.push("\t\tconfig.renderBackend = RenderBackend.OPENGL;");
			lines.push("\t\t#else");
			lines.push('\t\tconfig.renderBackend = "${escapeLiteral(resolved.graphaxe.renderBackend)}";');
			lines.push("\t\t#end");
			lines.push("\t\treturn config;");
		}
		lines.push("\t}");
		lines.push("}");
		lines.push("");
		return lines.join("\n");
	}

	private static function buildApplicationSource(resolved:ResolvedProject):String
	{
		var lines:Array<String> = [];
		lines.push("package gx.build;");
		lines.push("");
		lines.push("import " + resolved.mainClass + " as ProjectBuildEntryRoot;");
		lines.push("import gx.display.DisplayObject;");
		lines.push("import gx.errors.GraphaxeError;");
		lines.push("import gx._internal.lime.GraphaxeApplication;");
		lines.push("");
		lines.push("@:keep");
		lines.push("class ProjectBuildApplicationGenerated extends GraphaxeApplication");
		lines.push("{");
		lines.push("\tpublic function new()");
		lines.push("\t{");
		lines.push("\t\tsuper();");
		lines.push('\t\tProjectBuildRuntime.tryApply(this, "' + escapeLiteral(resolved.mainClass) + '");');
		lines.push("\t}");
		lines.push("");
		lines.push("\toverride public function createRoot():DisplayObject");
		lines.push("\t{");
		lines.push("\t\tvar created = new ProjectBuildEntryRoot();");
		lines.push("\t\tif (!Std.isOfType(created, DisplayObject))");
		lines.push("\t\t{");
		lines.push('\t\t\tthrow new GraphaxeError("Graphaxe delegated builds currently require `' + escapedForMessage(resolved.mainClass) + '` to extend gx.display.DisplayObject.");');
		lines.push("\t\t}");
		lines.push("");
		lines.push("\t\treturn cast created;");
		lines.push("\t}");
		lines.push("}");
		lines.push("");
		return lines.join("\n");
	}

	private static function floatLiteral(value:Float):String
	{
		if (Math.isNaN(value)) return "0.0";
		if (!Math.isFinite(value)) return "0.0";
		if (value == Math.ffloor(value)) return Std.string(Std.int(value)) + ".0";
		return Std.string(value);
	}

	private static function hexLiteral(value:Int):String
	{
		return "0x" + StringTools.hex(value, 6);
	}

	private static function antialiasModeLiteral(value:AntialiasMode):String
	{
		return AntialiasModeTools.toCodeLiteral(value);
	}

	private static function escapedForMessage(value:String):String
	{
		return escapeLiteral(value);
	}

	private static function escapeLiteral(value:String):String
	{
		if (value == null) return "";
		var text = StringTools.replace(value, "\\", "\\\\");
		text = StringTools.replace(text, "\"", "\\\"");
		text = StringTools.replace(text, "\n", "\\n");
		text = StringTools.replace(text, "\r", "\\r");
		return text;
	}
}
