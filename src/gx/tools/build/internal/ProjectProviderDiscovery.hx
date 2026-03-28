package gx.tools.build.internal;

import sys.FileSystem;

@:dox(hide)
class ProjectProviderDiscovery
{
	private static inline final ROOT_PROJECT_CONFIG_FILE:String = "Graphaxe.hx";
	private static inline final ROOT_PROJECT_CONFIG_CLASS:String = "Graphaxe";

	public static function discover(cwd:String):DiscoveredProjectProvider
	{
		var root = PathTools.normalize(cwd);
		var buildFile = PathTools.join(root, ROOT_PROJECT_CONFIG_FILE);
		if (FileSystem.exists(buildFile))
		{
			return parseBuildFileProvider(buildFile);
		}

		var matches:Array<DiscoveredProjectProvider> = [];
		scan(root, matches);

		if (matches.length == 0)
		{
			throw new BuildError("No Graphaxe project config was found. Add `public static final project:ProjectSpec` to an entry class or create `" + ROOT_PROJECT_CONFIG_FILE + "`.");
		}

		if (matches.length > 1)
		{
			var details = [];
			for (match in matches)
			{
				details.push(match.className + " [" + PathTools.relative(root, match.filePath) + "]");
			}
			throw new BuildError("Multiple inline Graphaxe project configs were found:\n- " + details.join("\n- ") + "\nUse `" + ROOT_PROJECT_CONFIG_FILE + "` to make the project root explicit.");
		}

		return matches[0];
	}

	private static function parseBuildFileProvider(filePath:String):DiscoveredProjectProvider
	{
		var content = sys.io.File.getContent(filePath);
		var packageName = parsePackageName(content);
		if (packageName != null && packageName.length > 0)
		{
			throw new BuildError("`" + ROOT_PROJECT_CONFIG_FILE + "` must stay in the root package. Use `package;` or omit the package declaration.");
		}

		if (!~/(?m)^\s*(?:public\s+)?static\s+(?:final|var)\s+project\b/.match(content))
		{
			throw new BuildError("`" + ROOT_PROJECT_CONFIG_FILE + "` must expose `public static final project` from a root `" + ROOT_PROJECT_CONFIG_CLASS + "` class.");
		}

		var classPattern = new EReg("class\\s+" + ROOT_PROJECT_CONFIG_CLASS + "\\b", "");
		if (!classPattern.match(content))
		{
			throw new BuildError("`" + ROOT_PROJECT_CONFIG_FILE + "` must define a root `class " + ROOT_PROJECT_CONFIG_CLASS + "` so the tool has one stable export convention.");
		}

		return new DiscoveredProjectProvider(ProjectProviderKind.BUILD_FILE, ROOT_PROJECT_CONFIG_CLASS, PathTools.normalize(filePath),
			PathTools.normalize(haxe.io.Path.directory(filePath)));
	}

	private static function scan(directory:String, matches:Array<DiscoveredProjectProvider>):Void
	{
		for (entry in FileSystem.readDirectory(directory))
		{
			var fullPath = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				if (shouldSkipDirectory(entry)) continue;
				scan(fullPath, matches);
			}
			else if (StringTools.endsWith(entry, ".hx"))
			{
				if (entry == ROOT_PROJECT_CONFIG_FILE) continue;
				var content = sys.io.File.getContent(fullPath);
				if (!~/(?m)^\s*(?:public\s+)?static\s+(?:final|var)\s+project\b/.match(content)) continue;
				matches.push(parseProvider(fullPath, ProjectProviderKind.INLINE_ENTRY));
			}
		}
	}

	private static function parseProvider(filePath:String, kind:ProjectProviderKind):DiscoveredProjectProvider
	{
		var content = sys.io.File.getContent(filePath);
		var packageName = parsePackageName(content);

		var classMatch = ~/class\s+([A-Za-z_][A-Za-z0-9_]*)/;
		if (!classMatch.match(content))
		{
			throw new BuildError("Unable to determine the config provider class for `" + filePath + "`.");
		}

		var className = classMatch.matched(1);
		var moduleName = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(filePath));
		var qualifiedModule = packageName != null && packageName.length > 0 ? packageName + "." + moduleName : moduleName;
		var qualified = moduleName == className ? (packageName != null && packageName.length > 0 ? packageName + "." + className : className) : qualifiedModule + "." + className;
		var sourceRoot = deriveSourceRoot(filePath, packageName);
		return new DiscoveredProjectProvider(kind, qualified, PathTools.normalize(filePath), sourceRoot);
	}

	private static function parsePackageName(content:String):String
	{
		var packageName = "";
		var packageMatch = ~/(?m)^\s*package\s*([A-Za-z0-9_.]*)\s*;/;
		if (packageMatch.match(content))
		{
			packageName = packageMatch.matched(1);
		}
		return packageName;
	}

	private static function deriveSourceRoot(filePath:String, packageName:String):String
	{
		var directory = PathTools.normalize(haxe.io.Path.directory(filePath));
		if (packageName == null || packageName.length == 0) return directory;

		var packageParts = packageName.split(".");
		var sourceRoot = directory;
		for (_ in packageParts)
		{
			sourceRoot = PathTools.normalize(haxe.io.Path.directory(sourceRoot));
		}
		return sourceRoot;
	}

	private static function shouldSkipDirectory(name:String):Bool
	{
		return name == ".git" || name == ".graphaxe" || name == "bin" || name == "obj" || name == "node_modules";
	}
}

@:dox(hide)
class DiscoveredProjectProvider
{
	public var kind:ProjectProviderKind;
	public var className:String;
	public var filePath:String;
	public var sourceRoot:String;

	public function new(kind:ProjectProviderKind, className:String, filePath:String, sourceRoot:String)
	{
		this.kind = kind;
		this.className = className;
		this.filePath = filePath;
		this.sourceRoot = sourceRoot;
	}
}

@:dox(hide)
enum ProjectProviderKind
{
	BUILD_FILE;
	INLINE_ENTRY;
}
