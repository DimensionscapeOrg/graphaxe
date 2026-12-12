package gx.tools.build.internal;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class ProjectScaffolder
{
	public static function create(baseCwd:String, projectPath:String, force:Bool = false):String
	{
		if (projectPath == null || StringTools.trim(projectPath).length == 0)
		{
			throw new BuildError("`graphaxe create` requires a project name or path, for example `graphaxe create hello-graphaxe`.");
		}

		var normalizedArgument = StringTools.trim(projectPath);
		if (normalizedArgument == "." || normalizedArgument == "./" || normalizedArgument == ".\\")
		{
			throw new BuildError("Use `graphaxe init` to scaffold the current directory.");
		}

		var targetDirectory = PathTools.toAbsolute(baseCwd, normalizedArgument);
		return scaffold(targetDirectory, force);
	}

	public static function init(targetDirectory:String, force:Bool = false):String
	{
		return scaffold(PathTools.normalize(targetDirectory), force);
	}

	private static function scaffold(targetDirectory:String, force:Bool):String
	{
		var model = buildModel(targetDirectory);
		var files:Array<{path:String, content:String}> = [
			{path: ".gitignore", content: gitIgnoreSource()},
			{path: "Graphaxe.hx", content: graphaxeSource(model)},
			{path: "project.xml", content: projectXmlSource()},
			{path: "README.md", content: readmeSource(model)},
			{path: ".vscode/extensions.json", content: extensionsSource()},
			{path: ".vscode/settings.json", content: settingsSource()},
			{path: ".vscode/tasks.json", content: tasksSource()},
			{path: ".vscode/launch.json", content: launchSource()},
			{path: "src/Main.hx", content: mainSource(model)}
		];
		prepareTargetDirectory(targetDirectory, [for (file in files) file.path], force);
		for (file in files) writeFile(targetDirectory, file.path, file.content);

		return targetDirectory;
	}

	/** Makes the folder, or checks that nothing in it would be written over: a new repository has a `.git`, and maybe a licence. */
	private static function prepareTargetDirectory(targetDirectory:String, paths:Array<String>, force:Bool):Void
	{
		if (FileSystem.exists(targetDirectory))
		{
			if (!FileSystem.isDirectory(targetDirectory))
			{
				throw new BuildError("Target path `" + targetDirectory + "` already exists and is not a directory.");
			}

			var taken = [for (path in paths) if (FileSystem.exists(PathTools.join(targetDirectory, path))) path];
			if (!force && taken.length > 0)
			{
				throw new BuildError("`" + targetDirectory + "` already has " + taken.join(", ") + ". Move them away first, or use `--force` to replace them.");
			}
		}
		else
		{
			ensureDirectoryTree(targetDirectory);
		}
	}

	private static function writeFile(root:String, relativePath:String, content:String):Void
	{
		var absolutePath = PathTools.join(root, relativePath);
		ensureDirectoryTree(Path.directory(absolutePath));
		File.saveContent(absolutePath, content);
	}

	private static function ensureDirectoryTree(path:String):Void
	{
		var normalized = PathTools.normalize(path);
		if (normalized == null || normalized.length == 0 || FileSystem.exists(normalized)) return;
		var parent = Path.directory(normalized);
		if (parent != null && parent.length > 0 && parent != normalized) ensureDirectoryTree(parent);
		if (!FileSystem.exists(normalized)) FileSystem.createDirectory(normalized);
	}

	private static function buildModel(targetDirectory:String):ProjectScaffoldModel
	{
		var stem = Path.withoutDirectory(targetDirectory);
		if (stem == null || stem.length == 0) stem = "graphaxe-app";

		var appID = sanitizeSlug(stem);
		var title = buildTitle(stem);
		var packageName = sanitizeIdentifier(stem);
		return new ProjectScaffoldModel(appID, title, packageName);
	}

	private static function sanitizeSlug(value:String):String
	{
		var lower = value != null ? value.toLowerCase() : "";
		var output = new StringBuf();
		var previousDash = false;
		for (index in 0...lower.length)
		{
			var char = lower.charAt(index);
			var code = lower.charCodeAt(index);
			var isLetter = code >= "a".code && code <= "z".code;
			var isDigit = code >= "0".code && code <= "9".code;
			if (isLetter || isDigit)
			{
				output.add(char);
				previousDash = false;
			}
			else if (!previousDash)
			{
				output.add("-");
				previousDash = true;
			}
		}

		var result = StringTools.trim(output.toString());
		while (StringTools.startsWith(result, "-")) result = result.substr(1);
		while (StringTools.endsWith(result, "-")) result = result.substr(0, result.length - 1);
		if (result.length == 0) result = "graphaxe-app";
		if (result.charCodeAt(0) >= "0".code && result.charCodeAt(0) <= "9".code) result = "app-" + result;
		return result;
	}

	private static function sanitizeIdentifier(value:String):String
	{
		var lower = value != null ? value.toLowerCase() : "";
		var output = new StringBuf();
		var previousUnderscore = false;
		for (index in 0...lower.length)
		{
			var code = lower.charCodeAt(index);
			var isLetter = code >= "a".code && code <= "z".code;
			var isDigit = code >= "0".code && code <= "9".code;
			if (isLetter || isDigit)
			{
				output.addChar(code);
				previousUnderscore = false;
			}
			else if (!previousUnderscore)
			{
				output.add("_");
				previousUnderscore = true;
			}
		}

		var result = output.toString();
		while (StringTools.startsWith(result, "_")) result = result.substr(1);
		while (StringTools.endsWith(result, "_")) result = result.substr(0, result.length - 1);
		if (result.length == 0) result = "app";
		var first = result.charCodeAt(0);
		if (first >= "0".code && first <= "9".code) result = "app_" + result;
		return result;
	}

	private static function buildTitle(value:String):String
	{
		var source = value != null ? value : "Graphaxe App";
		var parts = ~/[^A-Za-z0-9]+/g.split(source);
		var words:Array<String> = [];
		for (part in parts)
		{
			if (part == null || part.length == 0) continue;
			var lower = part.toLowerCase();
			words.push(lower.charAt(0).toUpperCase() + lower.substr(1));
		}
		return words.length > 0 ? words.join(" ") : "Graphaxe App";
	}

	private static function gitIgnoreSource():String
	{
		return "**/.aedifex/\n**/.graphaxe/\n**/graphaxe-build/\n**/bin/\n**/lib/\n**/obj/\n";
	}

	private static function extensionsSource():String
	{
		return '{\n'
			+ '    "recommendations": [\n'
			+ '        "gx.graphaxe-vscode",\n'
			+ '        "nadako.vshaxe",\n'
			+ '        "ms-vscode.cpptools"\n'
			+ '    ]\n'
			+ '}\n';
	}

	// Workspace contract:
	// - F5 should go through the Graphaxe toolchain, not raw Lime
	// - telemetry-enabled projects should automatically launch the profiler through `graphaxe test`
	// - `project.xml` is only what Lime's editor integration is pointed at: it runs `lime.executable`, which is Graphaxe
	// - keep Graphaxe-specific tasks as support utilities
	private static function settingsSource():String
	{
		return '{\n'
			+ '    // The Lime extension wants a project file. The project is `Graphaxe.hx`, which `lime.executable` builds.\n'
			+ '    "lime.projectFile": "project.xml",\n'
			+ '    "lime.executable": "haxelib run graphaxe",\n'
			+ '    "lime.defaultTargetConfiguration": "HTML5",\n'
			+ '    "gx.defaultBuildTarget": "html5",\n'
			+ '    "gx.commonTargets": [\n'
			+ '        "html5",\n'
			+ '        "windows",\n'
			+ '        "hl"\n'
			+ '    ]\n'
			+ '}\n';
	}

	private static function tasksSource():String
	{
		return '{\n'
			+ '    "version": "2.0.0",\n'
			+ '    "tasks": [\n'
			+ '        // Helper tasks for maintainers and power users. The normal run/debug path stays on the Graphaxe launch configs.\n'
			+ '        {\n'
			+ '            "label": "graphaxe: sync generated sources",\n'
			+ '            "type": "process",\n'
			+ '            "command": "haxelib",\n'
			+ '            "args": [\n'
			+ '                "run",\n'
			+ '                "graphaxe",\n'
			+ '                "sync"\n'
			+ '            ],\n'
			+ '            "problemMatcher": [\n'
			+ '                "' + "$" + 'haxe"\n'
			+ '            ]\n'
			+ '        },\n'
			+ '        {\n'
			+ '            "label": "graphaxe: explain project",\n'
			+ '            "type": "process",\n'
			+ '            "command": "haxelib",\n'
			+ '            "args": [\n'
			+ '                "run",\n'
			+ '                "graphaxe",\n'
			+ '                "explain"\n'
			+ '            ],\n'
			+ '            "problemMatcher": [\n'
			+ '                "' + "$" + 'haxe"\n'
			+ '            ]\n'
			+ '        },\n'
			+ '        {\n'
			+ '            "label": "graphaxe: export xml",\n'
			+ '            "type": "process",\n'
			+ '            "command": "haxelib",\n'
			+ '            "args": [\n'
			+ '                "run",\n'
			+ '                "graphaxe",\n'
			+ '                "export-xml"\n'
			+ '            ],\n'
			+ '            "problemMatcher": [\n'
			+ '                "' + "$" + 'haxe"\n'
			+ '            ]\n'
			+ '        }\n'
			+ '    ]\n'
			+ '}\n';
	}

	private static function launchSource():String
	{
		return '{\n'
			+ '    "version": "0.2.0",\n'
			+ '    "configurations": [\n'
			+ '        {\n'
			+ '            // Default F5 path. Goes through Graphaxe so telemetry-enabled projects\n'
			+ '            // automatically launch the profiler before the app run.\n'
			+ '            "name": "Graphaxe: Test Windows",\n'
			+ '            "type": "node-terminal",\n'
			+ '            "request": "launch",\n'
			+ '            "command": "graphaxe test windows"\n'
			+ '        },\n'
			+ '        {\n'
			+ '            "name": "Graphaxe: Test HTML5",\n'
			+ '            "type": "node-terminal",\n'
			+ '            "request": "launch",\n'
			+ '            "command": "graphaxe test html5"\n'
			+ '        },\n'
			+ '        {\n'
			+ '            // Optional fallback for extension debugging or parity checks.\n'
			+ '            "name": "Graphaxe: Lime (Legacy)",\n'
			+ '            "type": "lime",\n'
			+ '            "request": "launch"\n'
			+ '        }\n'
			+ '    ]\n'
			+ '}\n';
	}

	private static function projectXmlSource():String
	{
		return '<?xml version="1.0" encoding="utf-8"?>\n'
			+ '<!-- Only here for editors that look for a Lime project. The project is Graphaxe.hx, and the Lime project made from it is -->\n'
			+ '<!-- ' + ResolvedProject.GENERATED_XML_PATH + ', which each build writes. -->\n'
			+ '<project />\n';
	}

	private static function graphaxeSource(model:ProjectScaffoldModel):String
	{
		return 'package;\n\n'
			+ 'import gx.build.Project;\n'
			+ 'import gx.build.ProjectSpec;\n'
			+ 'import gx.utils.ScaleMode;\n'
			+ 'import gx.utils.StageAlign;\n\n'
			+ 'class Graphaxe\n'
			+ '{\n'
			+ '\tpublic static final project:ProjectSpec = Project\n'
			+ '\t\t.named("Main")\n'
			+ '\t\t.source("src")\n'
			+ '\t\t.identity("' + model.appID + '", "' + model.title + '")\n'
			+ '\t\t.packageName("com.example.' + model.packageName + '")\n'
			+ '\t\t.window(function(window)\n'
			+ '\t\t{\n'
			+ '\t\t\twindow.size(1280, 720);\n'
			+ '\t\t\twindow.resizable();\n'
			+ '\t\t\twindow.allowHighDPI();\n'
			+ '\t\t\twindow.background(0x0A1119);\n'
			+ '\t\t})\n'
			+ '\t\t.graphaxe(function(runtime)\n'
			+ '\t\t{\n'
			+ '\t\t\truntime.size(1280, 720);\n'
			+ '\t\t\truntime.scaleMode(ScaleMode.SHOW_ALL);\n'
			+ '\t\t\truntime.stageAlign(StageAlign.TOP_LEFT);\n'
			+ '\t\t})\n'
			+ '\t\t.assetCatalog(function(catalog)\n'
			+ '\t\t{\n'
			+ '\t\t\tcatalog.packageName("' + model.packageName + '.assets");\n'
			+ '\t\t})\n'
			+ '\t\t.done();\n'
			+ '}\n';
	}

	private static function mainSource(model:ProjectScaffoldModel):String
	{
		return 'package;\n\n'
			+ 'import gx.display.Quad;\n'
			+ 'import gx.display.Sprite;\n'
			+ 'import gx.events.Event;\n'
			+ 'import gx.text.TextField;\n'
			+ 'import gx.text.TextFormat;\n'
			+ 'import gx.ui.Button;\n'
			+ 'import gx.utils.Align;\n\n'
			+ 'class Main extends Sprite\n'
			+ '{\n'
			+ '\tprivate var titleField:TextField;\n\n'
			+ '\tpublic function new()\n'
			+ '\t{\n'
			+ '\t\tsuper();\n'
			+ '\t\taddEventListener(Event.ADDED_TO_STAGE, onAddedToStage);\n'
			+ '\t}\n\n'
			+ '\tprivate function onAddedToStage(_):Void\n'
			+ '\t{\n'
			+ '\t\tremoveEventListener(Event.ADDED_TO_STAGE, onAddedToStage);\n'
			+ '\t\tbuildScene();\n'
			+ '\t}\n\n'
			+ '\tprivate function buildScene():Void\n'
			+ '\t{\n'
			+ '\t\tvar background = new Quad(1280.0, 720.0, 0x0A1119);\n'
			+ '\t\taddChild(background);\n\n'
			+ '\t\tvar card = new Quad(520.0, 280.0, 0x11202C);\n'
			+ '\t\tcard.x = 72.0;\n'
			+ '\t\tcard.y = 92.0;\n'
			+ '\t\taddChild(card);\n\n'
			+ '\t\ttitleField = new TextField(420.0, 36.0, "' + model.title + '", new TextFormat("", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));\n'
			+ '\t\ttitleField.x = 112.0;\n'
			+ '\t\ttitleField.y = 136.0;\n'
			+ '\t\taddChild(titleField);\n\n'
			+ '\t\tvar subtitle = new TextField(420.0, 52.0, "Your new Graphaxe project is live. Click the button to prove events and UI are working.",\n'
			+ '\t\t\tnew TextFormat("", 15, 0xA8C4D7, Align.LEFT, Align.TOP));\n'
			+ '\t\tsubtitle.x = 112.0;\n'
			+ '\t\tsubtitle.y = 184.0;\n'
			+ '\t\tsubtitle.wordWrap = true;\n'
			+ '\t\taddChild(subtitle);\n\n'
			+ '\t\tvar button = new Button("Click Me");\n'
			+ '\t\tbutton.x = 112.0;\n'
			+ '\t\tbutton.y = 272.0;\n'
			+ '\t\tbutton.addEventListener(Event.TRIGGERED, function(_)\n'
			+ '\t\t{\n'
			+ '\t\t\ttitleField.text = "Graphaxe is running.";\n'
			+ '\t\t});\n'
			+ '\t\taddChild(button);\n'
			+ '\t}\n'
			+ '}\n';
	}

	private static function readmeSource(model:ProjectScaffoldModel):String
	{
		return "# " + model.title + "\n\n"
			+ "This project was scaffolded with `graphaxe create`.\n\n"
			+ "## Build\n\n"
			+ "```bash\n"
			+ "graphaxe test html5\n"
			+ "graphaxe build windows\n"
			+ "```\n\n"
			+ "Without the global CLI shim:\n\n"
			+ "```bash\n"
			+ "haxelib run graphaxe test html5\n"
			+ "haxelib run graphaxe build windows\n"
			+ "```\n\n"
			+ "## VS Code\n\n"
			+ "The generated `.vscode` files make F5 run through Graphaxe itself. The default launch config is `Graphaxe: Test Windows`, and `Graphaxe: Test HTML5` is available alongside it.\n\n"
			+ "If this project is built with `telemetry`, the Graphaxe launch path is also where profiler startup hooks in automatically.\n\n"
			+ "## Files\n\n"
			+ "- `Graphaxe.hx`\n"
			+ "  Root project definition.\n"
			+ "- `src/Main.hx`\n"
			+ "  Starter scene proving the runtime, display list, text, and UI are wired up.\n";
	}
}

private class ProjectScaffoldModel
{
	public var appID:String;
	public var packageName:String;
	public var title:String;

	public function new(appID:String, title:String, packageName:String)
	{
		this.appID = appID;
		this.packageName = packageName;
		this.title = title;
	}
}
