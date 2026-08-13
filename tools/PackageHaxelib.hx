package;

import haxe.Json;
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader;
import haxe.zip.Tools;
import haxe.zip.Writer;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

/**
 * Builds the haxelib release zip: the files of a commit (HEAD by default), minus the paths `.haxelibignore` lists.
 *
 * `haxelib submit <folder>` zips everything in the folder, including local build output and provisioned tools,
 * and does not read `.haxelibignore`. Package with this instead, then submit the zip it prints:
 *
 *     haxe tools/package-haxelib.hxml [--ref REF] [--output FILE] [--list]
 *     haxelib submit .graphaxe/release/graphaxe-<version>.zip
 *
 * `.haxelibignore` uses `.gitignore` rules: `#` comments, `*`, `?` and `**` globs, a trailing `/` for folders,
 * a leading or inner `/` to anchor a pattern to the repository root, and `!` to keep a path again.
 */
class PackageHaxelib
{
	static function main():Void
	{
		var args = Sys.args();
		var ref = option(args, "--ref", "HEAD");
		var list = args.indexOf("--list") >= 0;

		var meta:Dynamic = Json.parse(git(["show", ref + ":haxelib.json"]).toString());
		var version:String = meta.version;
		var output = option(args, "--output", ".graphaxe/release/" + meta.name + "-" + version + ".zip");
		var rules = IgnoreRules.parse(gitOrNull(["show", ref + ":.haxelibignore"]));

		var archive = Reader.readZip(new BytesInput(git(["archive", "--format=zip", ref])));
		var kept:Array<Entry> = [];
		var skipped = 0;
		var bytes = 0.0;
		for (entry in archive)
		{
			if (StringTools.endsWith(entry.fileName, "/")) continue;
			if (rules.ignores(entry.fileName))
			{
				skipped++;
				continue;
			}
			Tools.uncompress(entry);
			bytes += entry.fileSize;
			Tools.compress(entry, 9);
			kept.push(entry);
			if (list) Sys.println(entry.fileName);
		}
		if (!Lambda.exists(kept, entry -> entry.fileName == "haxelib.json")) fail("haxelib.json is ignored; the package would be invalid.");

		var zip = new BytesOutput();
		new Writer(zip).write(Lambda.list(kept));
		var data = zip.getBytes();
		var directory = Path.directory(output);
		if (directory.length > 0 && !FileSystem.exists(directory)) FileSystem.createDirectory(directory);
		File.saveBytes(output, data);

		Sys.println('Packaged ${meta.name} $version from $ref: ${kept.length} files (${megabytes(bytes)} MB), ${skipped} ignored.');
		Sys.println('Wrote $output (${megabytes(data.length)} MB).');
		Sys.println('Submit it with: haxelib submit $output');
	}

	static function option(args:Array<String>, name:String, fallback:String):String
	{
		var index = args.indexOf(name);
		return index >= 0 && index + 1 < args.length ? args[index + 1] : fallback;
	}

	static function git(args:Array<String>):Bytes
	{
		var result = gitOrNull(args);
		if (result == null) fail("`git " + args.join(" ") + "` failed.");
		return result;
	}

	static function gitOrNull(args:Array<String>):Bytes
	{
		var process = new Process("git", args);
		var out = process.stdout.readAll();
		var code = process.exitCode();
		process.close();
		return code == 0 ? out : null;
	}

	static function megabytes(value:Float):String
	{
		return Std.string(Math.round(value / 104857.6) / 10);
	}

	static function fail(message:String):Void
	{
		Sys.println(message);
		Sys.exit(1);
	}
}

/** `.gitignore` matching for a list of patterns, applied to file paths relative to the repository root. */
class IgnoreRules
{
	var rules:Array<{regex:EReg, negate:Bool, directoryOnly:Bool}> = [];

	function new() {}

	public static function parse(source:Bytes):IgnoreRules
	{
		var result = new IgnoreRules();
		if (source == null) return result;
		for (raw in source.toString().split("\n"))
		{
			var line = StringTools.rtrim(raw);
			if (line.length == 0 || line.charAt(0) == "#") continue;
			var negate = line.charAt(0) == "!";
			if (negate) line = line.substr(1);
			var directoryOnly = StringTools.endsWith(line, "/");
			if (directoryOnly) line = line.substr(0, line.length - 1);
			// A slash at the start or in the middle anchors the pattern to the root.
			var anchored = line.indexOf("/") >= 0;
			if (StringTools.startsWith(line, "/")) line = line.substr(1);
			var body = globToRegex(line);
			result.rules.push({
				regex: new EReg("^" + (anchored ? "" : "(?:.*/)?") + body + "$", ""),
				negate: negate,
				directoryOnly: directoryOnly
			});
		}
		return result;
	}

	/** The last matching pattern decides, as in `.gitignore`. A pattern that matches a folder covers its files. */
	public function ignores(path:String):Bool
	{
		var segments = path.split("/");
		var ignored = false;
		for (rule in rules)
		{
			var prefix = "";
			for (index in 0...segments.length)
			{
				prefix = index == 0 ? segments[0] : prefix + "/" + segments[index];
				var isFile = index == segments.length - 1;
				if (isFile && rule.directoryOnly) break;
				if (rule.regex.match(prefix))
				{
					ignored = !rule.negate;
					break;
				}
			}
		}
		return ignored;
	}

	static function globToRegex(glob:String):String
	{
		var out = new StringBuf();
		var index = 0;
		while (index < glob.length)
		{
			var char = glob.charAt(index);
			if (glob.substr(index, 3) == "**/")
			{
				out.add("(?:.*/)?");
				index += 3;
			}
			else if (glob.substr(index, 2) == "**")
			{
				out.add(".*");
				index += 2;
			}
			else
			{
				out.add(switch (char)
				{
					case "*": "[^/]*";
					case "?": "[^/]";
					case ".", "+", "(", ")", "[", "]", "{", "}", "^", "$", "|", "\\": "\\" + char;
					default: char;
				});
				index++;
			}
		}
		return out.toString();
	}
}
