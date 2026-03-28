package gx.tools.build.internal;

import haxe.Json;
import gx.build.ProjectSpec;
import gx.tools.build.internal.ProjectProviderDiscovery.DiscoveredProjectProvider;
import gx.tools.build.internal.ProjectProviderDiscovery.ProjectProviderKind;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class ProjectExtractor
{
	private static inline final AEDIFEX_GRAPHAXE_EXTENSION_CLASS:String = "aedifex.graphaxe.GraphaxeExtension";
	private static inline final AEDIFEX_GRAPHAXE_BRIDGE_CLASS:String = "aedifex.graphaxe.GraphaxeProjectBridge";

	public static function extract(cwd:String, provider:DiscoveredProjectProvider, ?target:String, ?profileName:String):ProjectSpec
	{
		var tempDirectory = PathTools.join(cwd, ".graphaxe/tmp");
		PathTools.ensureDirectory(PathTools.join(cwd, ".graphaxe"));
		PathTools.ensureDirectory(tempDirectory);
		var projectLibraries = collectProjectLibraries(cwd);
		var runnerPath = PathTools.join(tempDirectory, "GraphaxeProjectExtractRunner.hx");
		File.saveContent(runnerPath, buildRunnerSourceForProvider(provider, projectLibraries.indexOf("aedifex-graphaxe-extension") >= 0));

		var args = ["--cwd", cwd, "-cp", PathTools.join(ToolEnvironment.getGraphaxeRoot(), "src")];
		for (classPath in collectProjectClassPaths(cwd, provider, tempDirectory))
		{
			args.push("-cp");
			args.push(classPath);
		}
		for (library in projectLibraries)
		{
			args.push("-lib");
			args.push(library);
		}
		args.push("-lib");
		args.push("lime");
		args.push("--run");
		args.push("GraphaxeProjectExtractRunner");
		if (target != null && target.length > 0)
		{
			args.push(target);
		}
		if (profileName != null && profileName.length > 0)
		{
			if (target == null || target.length == 0) args.push("");
			args.push(profileName);
		}

		var result = ProcessTools.capture("haxe", args);
		if (result.code != 0)
		{
			throw new BuildError("Failed to extract Graphaxe project config from `" + provider.className + "`.\n" + StringTools.trim(result.stderr + "\n" + result.stdout));
		}

		for (line in result.stdout.split("\n"))
		{
			if (!StringTools.startsWith(line, "__GRAPHAXE_PROJECT__")) continue;
			var payload = line.substr("__GRAPHAXE_PROJECT__".length);
			return ProjectCoercion.fromDynamic(Json.parse(payload));
		}

		throw new BuildError("The Graphaxe project extractor did not produce any project data for `" + provider.className + "`.");
	}

	private static function buildRunnerSourceForProvider(provider:DiscoveredProjectProvider, includeAedifexGraphaxeBridge:Bool):String
	{
		var lines:Array<String> = [
			"package;",
			""
		];
		lines.push("class GraphaxeProjectExtractRunner");
		lines.push("{");
		lines.push('\tprivate static inline final AEDIFEX_GRAPHAXE_EXTENSION_CLASS:String = "${AEDIFEX_GRAPHAXE_EXTENSION_CLASS}";');
		lines.push('\tprivate static inline final AEDIFEX_GRAPHAXE_BRIDGE_CLASS:String = "${AEDIFEX_GRAPHAXE_BRIDGE_CLASS}";');
		lines.push("");
		lines.push("\tpublic static function main():Void");
		lines.push("\t{");
		lines.push("\t\tvar args = Sys.args();");
		lines.push("\t\tvar target = args.length > 0 && args[0] != null && args[0].length > 0 ? args[0] : null;");
		lines.push("\t\tvar profileName = args.length > 1 && args[1] != null && args[1].length > 0 ? args[1] : null;");
		if (includeAedifexGraphaxeBridge)
		{
			lines.push("\t\tType.getClassName(aedifex.graphaxe.GraphaxeProjectBridge);");
		}
		lines.push("\t\tvar project:Dynamic = " + provider.className + ".project;");
		lines.push("\t\tproject = maybeBridgeAedifexGraphaxeProject(project, target, profileName);");
		lines.push('\t\tSys.println("__GRAPHAXE_PROJECT__" + haxe.Json.stringify(project));');
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function maybeBridgeAedifexGraphaxeProject(project:Dynamic, target:String, profileName:String):Dynamic");
		lines.push("\t{");
		lines.push("\t\tif (!hasGraphaxeExtension(project)) return project;");
		lines.push("\t\tvar bridgeClass = Type.resolveClass(AEDIFEX_GRAPHAXE_BRIDGE_CLASS);");
		lines.push("\t\tif (bridgeClass == null) return project;");
		lines.push('\t\tvar createProject = Reflect.field(bridgeClass, "createProject");');
		lines.push("\t\tif (createProject == null) return project;");
		lines.push("\t\treturn Reflect.callMethod(bridgeClass, createProject, [project, target, profileName]);");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function hasGraphaxeExtension(project:Dynamic):Bool");
		lines.push("\t{");
		lines.push('\t\tvar extensions:Array<Dynamic> = cast Reflect.field(project, "extensions");');
		lines.push("\t\tif (extensions == null) return false;");
		lines.push("\t\tfor (extension in extensions)");
		lines.push("\t\t{");
		lines.push('\t\t\tif (extension != null && Reflect.field(extension, "name") == AEDIFEX_GRAPHAXE_EXTENSION_CLASS) return true;');
		lines.push("\t\t}");
		lines.push("\t\treturn false;");
		lines.push("\t}");
		lines.push("}");
		lines.push("");
		return lines.join("\n");
	}

	private static function collectProjectClassPaths(cwd:String, provider:DiscoveredProjectProvider, tempDirectory:String):Array<String>
	{
		var results:Array<String> = [];
		var seen:Map<String, Bool> = new Map();

		addClassPath(results, seen, provider.sourceRoot);
		if (provider.kind == ProjectProviderKind.BUILD_FILE)
		{
			appendLikelySourceRoots(PathTools.normalize(cwd), results, seen);
		}
		addClassPath(results, seen, tempDirectory);

		return results;
	}

	private static function collectProjectLibraries(cwd:String):Array<String>
	{
		var results:Array<String> = [];
		var haxelibPath = PathTools.join(cwd, "haxelib.json");
		if (!FileSystem.exists(haxelibPath) || FileSystem.isDirectory(haxelibPath))
		{
			return results;
		}

		try
		{
			var data:Dynamic = Json.parse(File.getContent(haxelibPath));
			var dependencies:Dynamic = Reflect.field(data, "dependencies");
			if (dependencies == null)
			{
				return results;
			}

			for (field in Reflect.fields(dependencies))
			{
				if (field == null || StringTools.trim(field).length == 0) continue;
				results.push(field);
			}
		}
		catch (_:Dynamic) {}

		return results;
	}

	private static function appendLikelySourceRoots(directory:String, results:Array<String>, seen:Map<String, Bool>):Void
	{
		appendSourceRootIfPresent(PathTools.join(directory, "src"), results, seen);
		appendSourceRootIfPresent(PathTools.join(directory, "source"), results, seen);

		for (entry in FileSystem.readDirectory(directory))
		{
			var fullPath = PathTools.join(directory, entry);
			if (!FileSystem.isDirectory(fullPath)) continue;
			if (shouldSkipDirectory(entry)) continue;
			appendSourceRootIfPresent(PathTools.join(fullPath, "src"), results, seen);
			appendSourceRootIfPresent(PathTools.join(fullPath, "source"), results, seen);
		}
	}

	private static function appendSourceRootIfPresent(directory:String, results:Array<String>, seen:Map<String, Bool>):Void
	{
		if (!FileSystem.exists(directory) || !FileSystem.isDirectory(directory)) return;
		if (!containsHaxeSource(directory)) return;
		addClassPath(results, seen, directory);
	}

	private static function addClassPath(results:Array<String>, seen:Map<String, Bool>, path:String):Void
	{
		var normalized = PathTools.normalize(path);
		if (seen.exists(normalized)) return;
		seen.set(normalized, true);
		results.push(normalized);
	}

	private static function shouldSkipDirectory(name:String):Bool
	{
		if (name == ".git" || name == ".graphaxe" || name == "obj" || name == "node_modules" || name == "dependencies") return true;
		return name == "bin" || StringTools.startsWith(name, "bin-");
	}

	private static function containsHaxeSource(directory:String):Bool
	{
		for (entry in FileSystem.readDirectory(directory))
		{
			var fullPath = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				if (shouldSkipDirectory(entry)) continue;
				if (containsHaxeSource(fullPath)) return true;
				continue;
			}

			if (StringTools.endsWith(entry, ".hx")) return true;
		}

		return false;
	}
}
