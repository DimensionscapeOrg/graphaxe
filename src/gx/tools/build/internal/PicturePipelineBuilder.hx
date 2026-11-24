package gx.tools.build.internal;

import gx.build.BuildCondition;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetPackaging;
import gx.build.ProjectSpec.AssetPictureSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.textures._internal.ShelfAtlasPacker;
import gx.tools.build.internal.PngPicture.PngUnsupported;
import haxe.Json;
import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

/**
 * Prepares the pictures of rules that ask for it (`AssetRule.compacted`, `AssetRule.atlased`): crops them, keeps one copy
 * of those that are the same or mirror images, and packs pages.
 *
 * This is the first asset step. Its output folder takes the rule's place in the project, so the steps after it (texture
 * compression, asset packs, Lime's own packaging) treat it as they would a folder of authored files.
 */
@:dox(hide)
class PicturePipelineBuilder
{
	public static function prepare(resolved:ResolvedProject, ?target:String, ?extraDefineNames:Array<String>):Array<PictureSet>
	{
		var rootDirectory = PathTools.join(resolved.cwd, ResolvedProject.PICTURE_BUILD_PATH);
		var cacheDirectory = PathTools.join(resolved.cwd, ResolvedProject.PICTURE_CACHE_PATH);
		var activeTokens = resolved.buildActiveTokens(target, extraDefineNames);
		var results:Array<PictureSet> = [];
		var expectedRoots:Map<String, Bool> = new Map();
		var rootIndex = 0;

		for (index in 0...resolved.assets.length)
		{
			var rule = resolved.assets[index];
			if (rule == null) continue;
			var prepared = resolved.pictureSets.get(rule);
			if (prepared != null)
			{
				expectedRoots.set(prepared.rootName, true);
				rootIndex++;
				continue;
			}
			if (rule.pictures == null) continue;

			// A rule that is off in this build keeps the output an earlier build made
			var runtimeBase = GeneratedAssetCatalogWriter.resolveRuntimeBase(rule);
			var rootName = rootIndex++ + "-" + TexturePipelineBuilder.sanitizeSegment(runtimeBase);
			expectedRoots.set(rootName, true);
			if (!BuildCondition.isActive(rule.condition, activeTokens)) continue;

			var sourceRoot = PathTools.toAbsolute(resolved.cwd, rule.source);
			if (!FileSystem.exists(sourceRoot)) continue;
			validate(rule, sourceRoot);
			var set = new PictureSetBuilder(rule, sourceRoot, rootName, PathTools.join(rootDirectory, rootName),
				PathTools.join(cacheDirectory, rootName + ".json")).build();
			var replacement = rule.clone();
			replacement.source = PathTools.join(ResolvedProject.PICTURE_BUILD_PATH, rootName);
			replacement.rename = runtimeBase;
			replacement.include = [];
			replacement.exclude = [];
			replacement.pictures = null;
			resolved.assets[index] = replacement;
			resolved.pictureSets.set(replacement, set);
			results.push(set);
		}

		prune(rootDirectory, name -> expectedRoots.exists(name));
		prune(cacheDirectory, name -> expectedRoots.exists(Path.withoutExtension(name)));
		return results;
	}

	private static function validate(rule:AssetRule, sourceRoot:String):Void
	{
		var label = "Asset rule `" + rule.source + "`";
		if (!FileSystem.isDirectory(sourceRoot)) throw new BuildError(label + " prepares pictures, so it must point at a folder of them.");
		if (rule.catalogMode == AssetCatalogMode.MANIFEST || rule.packaging == AssetPackaging.EXTERNAL)
			throw new BuildError(label + " prepares pictures, so it needs typed catalog entries and COPY or EMBED packaging.");
		var spec = rule.pictures;
		if (!spec.pages) return;
		if (spec.pageSize < 64 || spec.pageSize > 8192 || spec.pageSize & (spec.pageSize - 1) != 0)
			throw new BuildError(label + " has a pageSize of " + spec.pageSize + ". It must be a power of two from 64 to 8192.");
		if (spec.padding < 0 || spec.padding > 16) throw new BuildError(label + " has a padding of " + spec.padding + ". It must be from 0 to 16.");
	}

	private static function prune(directory:String, keep:String->Bool):Void
	{
		if (!FileSystem.exists(directory)) return;
		for (name in FileSystem.readDirectory(directory)) if (!keep(name)) TexturePipelineBuilder.deletePath(PathTools.join(directory, name));
	}
}

/** What became of one rule's pictures. */
@:dox(hide)
class PictureSet
{
	/** The output folder's name, and its path. */
	public final rootName:String;
	public final rootDirectory:String;
	/** The rule's own folder. */
	public final sourceRoot:String;
	/** Every picture, in the order of their paths. */
	public var pictures:Array<PreparedPicture> = [];
	/** The pages' paths without an extension, relative to the output folder. Each is a PNG and an XML file. */
	public var pages:Array<String> = [];
	/** Files that aren't pictures, or can't be prepared, relative to the output folder. */
	public var others:Array<String> = [];
	public var warnings:Array<String> = [];
	/** Whether this is what an earlier build left, with nothing changed since. */
	public var reused:Bool = false;

	public function new(rootName:String, rootDirectory:String, sourceRoot:String)
	{
		this.rootName = rootName;
		this.rootDirectory = rootDirectory;
		this.sourceRoot = sourceRoot;
	}

	/** Pictures kept as files or on pages, each counted once. */
	public function storedCount():Int
	{
		var stored:Map<String, Bool> = new Map();
		var count = 0;
		for (picture in pictures)
		{
			var key = picture.stored != null ? picture.stored : picture.page + "|" + picture.place;
			if (stored.exists(key)) continue;
			stored.set(key, true);
			count++;
		}
		return count;
	}
}

/**
 * One picture of a rule, and how it is drawn now: from a file, its own or another picture's (`stored`), or from a page. Its
 * frame is the whole picture's rectangle around what was kept of it, as in an atlas.
 */
@:dox(hide)
typedef PreparedPicture =
{
	/** Relative to the rule's folder, with its extension. */
	var path:String;
	@:optional var stored:String;
	@:optional var page:Int;
	/** Where it is on the page. */
	@:optional var place:String;
	@:optional var frame:Array<Int>;
	@:optional var flipX:Bool;
	@:optional var flipY:Bool;
}

/** A picture as read: what is kept of it, and where that was. */
private class SourcePicture
{
	public final path:String;
	public final image:PngPicture;
	public final cropX:Int;
	public final cropY:Int;
	public final cropWidth:Int;
	public final cropHeight:Int;

	public function new(path:String, image:PngPicture, crop:Bool)
	{
		this.path = path;
		this.image = image;
		var left = 0, top = 0, right = image.width, bottom = image.height;
		if (crop)
		{
			while (top < bottom && isRowClear(top)) top++;
			while (bottom > top && isRowClear(bottom - 1)) bottom--;
			if (top == bottom)
			{
				// Nothing in it: keep one pixel, so it is still a picture
				top = 0;
				bottom = right = 1;
			}
			else
			{
				while (isColumnClear(left, top, bottom)) left++;
				while (isColumnClear(right - 1, top, bottom)) right--;
			}
		}
		cropX = left;
		cropY = top;
		cropWidth = right - left;
		cropHeight = bottom - top;
	}

	private function isRowClear(y:Int):Bool
	{
		var at = y * image.width * 4 + 3;
		for (_ in 0...image.width)
		{
			if (image.pixels.get(at) != 0) return false;
			at += 4;
		}
		return true;
	}

	private function isColumnClear(x:Int, top:Int, bottom:Int):Bool
	{
		for (y in top...bottom) if (image.pixels.get((y * image.width + x) * 4 + 3) != 0) return false;
		return true;
	}

	public inline function at(x:Int, y:Int):Int
	{
		return image.pixels.getInt32(((cropY + y) * image.width + cropX + x) * 4);
	}

	/** The same for every picture that could be this one or its mirror image. */
	public function likeness():String
	{
		var sum = 0;
		for (y in 0...cropHeight) for (x in 0...cropWidth) sum = (sum + at(x, y)) | 0;
		return cropWidth + "x" + cropHeight + ":" + sum;
	}

	/** Whether this, flipped as given, is `other`. */
	public function isOther(other:SourcePicture, flipX:Bool, flipY:Bool):Bool
	{
		for (y in 0...cropHeight) for (x in 0...cropWidth)
			if (at(flipX ? cropWidth - 1 - x : x, flipY ? cropHeight - 1 - y : y) != other.at(x, y)) return false;
		return true;
	}
}

/** A picture that is kept, and those drawn from it. */
private class StoredPicture
{
	public final source:SourcePicture;
	public final uses:Array<{picture:PreparedPicture, source:SourcePicture, flipX:Bool, flipY:Bool}> = [];
	/** The clear pixel kept on each side of the crop where some picture drawn from this has one, so smoothing fades its edge out. */
	public var left:Int = 0;
	public var top:Int = 0;
	public var right:Int = 0;
	public var bottom:Int = 0;
	/** Where it is on its page. */
	public var x:Int = 0;
	public var y:Int = 0;

	public var width(get, never):Int;
	public var height(get, never):Int;

	public function new(source:SourcePicture)
	{
		this.source = source;
	}

	private inline function get_width():Int return left + source.cropWidth + right;

	private inline function get_height():Int return top + source.cropHeight + bottom;

	public function add(picture:PreparedPicture, source:SourcePicture, flipX:Bool, flipY:Bool):Void
	{
		uses.push({picture: picture, source: source, flipX: flipX, flipY: flipY});
		var l = source.cropX > 0 ? 1 : 0, r = source.cropX + source.cropWidth < source.image.width ? 1 : 0;
		var t = source.cropY > 0 ? 1 : 0, b = source.cropY + source.cropHeight < source.image.height ? 1 : 0;
		left |= flipX ? r : l;
		right |= flipX ? l : r;
		top |= flipY ? b : t;
		bottom |= flipY ? t : b;
	}

	public function image():PngPicture
	{
		return source.image.cut(source.cropX - left, source.cropY - top, width, height);
	}

	/** Whether it is the picture it came from, untouched. */
	public function isWhole():Bool
	{
		return width == source.image.width && height == source.image.height;
	}

	/** Says on each picture drawn from this how it is. */
	public function describe():Void
	{
		for (use in uses)
		{
			var whole = use.source.image;
			if (width != whole.width || height != whole.height)
			{
				// The whole picture's corner, from the corner of what was kept as it is drawn
				use.picture.frame = [
					(use.flipX ? right : left) - use.source.cropX,
					(use.flipY ? bottom : top) - use.source.cropY,
					whole.width,
					whole.height
				];
			}
			if (use.flipX) use.picture.flipX = true;
			if (use.flipY) use.picture.flipY = true;
		}
	}
}

@:dox(hide)
class PictureSetBuilder
{
	private static inline final CACHE_VERSION:Int = 1;

	private final rule:AssetRule;
	private final spec:AssetPictureSpec;
	private final sourceRoot:String;
	private final cachePath:String;
	private final set:PictureSet;
	private final outputs:Map<String, Bool> = new Map();
	/** What each file's contents are, to tell one that has changed. */
	private final hashes:Map<String, String> = new Map();
	/** What each picture or page written is made of, now and in the build before this. */
	private final recipes:Map<String, String> = new Map();
	private final recipesBefore:Map<String, String> = new Map();

	public function new(rule:AssetRule, sourceRoot:String, rootName:String, rootDirectory:String, cachePath:String)
	{
		this.rule = rule;
		this.spec = rule.pictures;
		this.sourceRoot = sourceRoot;
		this.cachePath = cachePath;
		set = new PictureSet(rootName, rootDirectory, sourceRoot);
	}

	public function build():PictureSet
	{
		var files:Array<String> = [];
		for (path in TexturePipelineBuilder.collectFiles(sourceRoot))
		{
			var relative = PathTools.relative(sourceRoot, path);
			if (!GeneratedAssetCatalogWriter.matchesInclude(rule.include, relative)
				|| GeneratedAssetCatalogWriter.matchesAny(rule.exclude, relative)) continue;
			files.push(relative);
		}

		var cached = PipelineCacheTools.loadJson(cachePath);
		var inputs = describeInputs(files, cached);
		for (input in inputs) hashes.set(input.path, input.hash);
		if (reuse(cached, inputs)) return set;
		if (PipelineCacheTools.hasManifestVersion(cached, CACHE_VERSION))
			for (path in Reflect.fields(cached.recipes)) recipesBefore.set(path, Reflect.field(cached.recipes, path));

		// What is there no longer matches the cache once this starts, so a build that stops halfway is never taken up
		if (FileSystem.exists(cachePath)) FileSystem.deleteFile(cachePath);
		PathTools.ensureDirectory(set.rootDirectory);
		prepare(files);
		pruneOutputs();
		PathTools.ensureDirectory(Path.directory(cachePath));
		File.saveContent(cachePath, Json.stringify({
			version: CACHE_VERSION,
			settings: settings(),
			inputs: inputs,
			outputs: sortedKeys(outputs),
			recipes: toObject(recipes),
			pictures: set.pictures,
			pages: set.pages,
			others: set.others,
			warnings: set.warnings
		}, null, "  "));
		return set;
	}

	private function settings():String
	{
		return '${rule.source}|${spec.trim}|${spec.mirror}|${spec.pages}|${spec.pageSize}|${spec.padding}|${spec.perFolder}';
	}

	private function describeInputs(files:Array<String>, cached:Dynamic):Array<Dynamic>
	{
		var known:Map<String, Dynamic> = new Map();
		if (PipelineCacheTools.hasManifestVersion(cached, CACHE_VERSION))
		{
			var before:Array<Dynamic> = cached.inputs;
			for (input in before) known.set(input.path, input);
		}
		var inputs:Array<Dynamic> = [];
		for (file in files)
		{
			var path = PathTools.join(sourceRoot, file);
			var state = PipelineCacheTools.getFileState(path);
			var before = known.get(file);
			inputs.push({
				path: file,
				state: state.toDynamic(),
				hash: PipelineCacheTools.resolveFileHash(path, state, before != null ? before.state : null, before != null ? before.hash : null)
			});
		}
		return inputs;
	}

	/** Takes what the last build left, if the files and the settings are as they were and what was made of them is still there. */
	private function reuse(cached:Dynamic, inputs:Array<Dynamic>):Bool
	{
		if (!PipelineCacheTools.hasManifestVersion(cached, CACHE_VERSION) || cached.settings != settings()) return false;
		var before:Array<Dynamic> = cached.inputs;
		if (before.length != inputs.length) return false;
		for (i in 0...inputs.length) if (before[i].path != inputs[i].path || before[i].hash != inputs[i].hash) return false;
		var made:Array<String> = cached.outputs;
		for (output in made) if (!FileSystem.exists(PathTools.join(set.rootDirectory, output))) return false;
		set.pictures = cached.pictures;
		set.pages = cached.pages;
		set.others = cached.others;
		set.warnings = cached.warnings;
		set.reused = true;
		return true;
	}

	private function prepare(files:Array<String>):Void
	{
		var spoken = filesOtherAssetsName(files);
		var groups:Map<String, Array<SourcePicture>> = new Map();
		for (file in files)
		{
			var image = Path.extension(file).toLowerCase() == "png" && !spoken.exists(file) ? read(file) : null;
			if (image == null)
			{
				write(file, File.getBytes(PathTools.join(sourceRoot, file)));
				set.others.push(file);
				continue;
			}
			var group = spec.pages && spec.perFolder ? Path.directory(file) : "";
			if (!groups.exists(group)) groups.set(group, []);
			groups.get(group).push(new SourcePicture(file, image, spec.trim));
		}

		for (group in sortedKeys(groups))
		{
			var stored = gather(groups.get(group));
			if (spec.pages) stored = pack(stored, group);
			for (picture in stored)
			{
				picture.describe();
				keepLoose(picture);
			}
		}
		set.pictures.sort((left, right) -> Reflect.compare(left.path, right.path));
	}

	private function read(file:String):PngPicture
	{
		var bytes = File.getBytes(PathTools.join(sourceRoot, file));
		try
		{
			return PngPicture.decode(bytes);
		}
		catch (unsupported:PngUnsupported)
		{
			set.warnings.push("`" + file + "` is left as it is: " + unsupported.reason + ".");
			return null;
		}
		catch (error:Dynamic)
		{
			throw new BuildError("Can't read the picture `" + PathTools.join(rule.source, file) + "`: " + Std.string(error) + ".");
		}
	}

	/** Pictures that an atlas, bitmap font or particle effect in the folder names. They stay with it, as they are. */
	private function filesOtherAssetsName(files:Array<String>):Map<String, Bool>
	{
		var named:Map<String, Bool> = new Map();
		for (file in files)
		{
			var path = PathTools.join(sourceRoot, file);
			var image:String = null;
			switch (Path.extension(file).toLowerCase())
			{
				case "xml":
					if (GeneratedAssetCatalogWriter.isAtlasCandidate(path, rule)) image = GeneratedAssetCatalogWriter.parseAtlas(path).imagePath;
				case "fnt":
					var font = GeneratedAssetCatalogWriter.parseBitmapFont(path);
					if (font != null) image = font.imagePath;
				case "pex":
					var effect = GeneratedAssetCatalogWriter.parseParticleEffect(path);
					if (effect != null) image = effect.imagePath;
				case _:
			}
			if (image != null) named.set(PathTools.join(Path.directory(file), image), true);
		}
		return named;
	}

	/** The pictures of `sources` to keep: the first of each that are the same once cropped, or mirror images. */
	private function gather(sources:Array<SourcePicture>):Array<StoredPicture>
	{
		var results:Array<StoredPicture> = [];
		var alike:Map<String, Array<StoredPicture>> = new Map();
		for (source in sources)
		{
			var picture:PreparedPicture = {path: source.path};
			set.pictures.push(picture);
			var key = source.likeness();
			var candidates = alike.get(key);
			if (candidates == null) alike.set(key, candidates = []);
			var match:StoredPicture = null, flipX = false, flipY = false;
			for (flips in (spec.mirror ? [0, 1, 2, 3] : [0]))
			{
				flipX = flips & 1 != 0;
				flipY = flips & 2 != 0;
				for (candidate in candidates) if (candidate.source.isOther(source, flipX, flipY))
				{
					match = candidate;
					break;
				}
				if (match != null) break;
			}
			if (match == null)
			{
				match = new StoredPicture(source);
				flipX = flipY = false;
				candidates.push(match);
				results.push(match);
			}
			match.add(picture, source, flipX, flipY);
		}
		return results;
	}

	/** Packs pictures on pages, and returns those that don't fit one. */
	private function pack(stored:Array<StoredPicture>, folder:String):Array<StoredPicture>
	{
		var loose:Array<StoredPicture> = [];
		var packed:Array<StoredPicture> = [];
		var limit = spec.pageSize - spec.padding * 2;
		for (picture in stored)
		{
			if (picture.width <= limit && picture.height <= limit) packed.push(picture);
			else
			{
				set.warnings.push("`" + picture.source.path + "` is left off the pages: at " + picture.width + " by " + picture.height
					+ " it doesn't fit one of " + spec.pageSize + ".");
				loose.push(picture);
			}
		}
		if (packed.length == 0) return loose;

		packed.sort((left, right) -> left.height != right.height ? right.height - left.height
			: left.width != right.width ? right.width - left.width : Reflect.compare(left.source.path, right.source.path));
		var size = smallestPage(packed);
		var packers:Array<ShelfAtlasPacker> = [];
		var pages:Array<Array<StoredPicture>> = [];
		for (picture in packed)
		{
			var index = 0;
			while (index < packers.length && !packers[index].canFit(picture.width, picture.height, spec.padding)) index++;
			if (index == packers.length)
			{
				packers.push(new ShelfAtlasPacker(size.width, size.height));
				pages.push([]);
			}
			var place = packers[index].reserve(picture.width, picture.height, spec.padding);
			picture.x = Std.int(place.x);
			picture.y = Std.int(place.y);
			pages[index].push(picture);
		}

		for (index in 0...pages.length)
		{
			var name = PathTools.join(folder, "atlas-" + index);
			for (picture in set.pictures) if (Path.withoutExtension(picture.path) == name) refuseName(picture.path);
			for (picture in pages[index])
			{
				picture.describe();
				for (use in picture.uses)
				{
					use.picture.page = set.pages.length;
					use.picture.place = [picture.x, picture.y].join(" ");
				}
			}
			var recipe = [for (picture in pages[index]) recipe(picture) + "@" + picture.x + "," + picture.y].join(";");
			writePicture(name + ".png", '${size.width}x${size.height}+${spec.padding}:' + haxe.crypto.Sha1.encode(recipe), () -> {
				var page = new PngPicture(size.width, size.height);
				var usePalette = true;
				for (picture in pages[index])
				{
					place(page, picture.image(), picture.x, picture.y);
					usePalette = usePalette && picture.source.image.hasPalette;
				}
				page.encode(usePalette);
			});
			write(name + ".xml", Bytes.ofString(describePage(name, pages[index])));
			set.pages.push(name);
		}
		return loose;
	}

	/** The smallest page that holds all of `pictures`, or the largest allowed when none does. */
	private function smallestPage(pictures:Array<StoredPicture>):{width:Int, height:Int}
	{
		var size = 16;
		while (size <= spec.pageSize)
		{
			for (width in [size, size * 2])
			{
				if (width > spec.pageSize) continue;
				var packer = new ShelfAtlasPacker(width, size);
				var fits = true;
				for (picture in pictures) if (packer.reserve(picture.width, picture.height, spec.padding) == null)
				{
					fits = false;
					break;
				}
				if (fits) return {width: width, height: size};
			}
			size *= 2;
		}
		return {width: spec.pageSize, height: spec.pageSize};
	}

	/** Draws `image` on `page`, with its edge repeated in the padding around it, so smoothing never takes in a neighbour. */
	private function place(page:PngPicture, image:PngPicture, x:Int, y:Int):Void
	{
		var padding = spec.padding;
		for (row in -padding...image.height + padding)
		{
			var from = (row < 0 ? 0 : row >= image.height ? image.height - 1 : row) * image.width * 4;
			var to = ((y + row) * page.width + x) * 4;
			page.pixels.blit(to, image.pixels, from, image.width * 4);
			for (i in 1...padding + 1)
			{
				page.pixels.blit(to - i * 4, image.pixels, from, 4);
				page.pixels.blit(to + (image.width - 1 + i) * 4, image.pixels, from + (image.width - 1) * 4, 4);
			}
		}
	}

	private static function describePage(name:String, pictures:Array<StoredPicture>):String
	{
		var frames = [for (picture in pictures) for (use in picture.uses) {name: Path.withoutExtension(use.picture.path), picture: picture, drawn: use.picture}];
		frames.sort((left, right) -> Reflect.compare(left.name, right.name));
		var lines = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="' + escape(Path.withoutDirectory(name)) + '.png">'];
		for (frame in frames)
		{
			var picture = frame.picture;
			var line = '\t<SubTexture name="${escape(frame.name)}" x="${picture.x}" y="${picture.y}" width="${picture.width}" height="${picture.height}"';
			var whole = frame.drawn.frame;
			if (whole != null) line += ' frameX="${whole[0]}" frameY="${whole[1]}" frameWidth="${whole[2]}" frameHeight="${whole[3]}"';
			if (frame.drawn.flipX == true) line += ' flipX="true"';
			if (frame.drawn.flipY == true) line += ' flipY="true"';
			lines.push(line + "/>");
		}
		lines.push("</TextureAtlas>\n");
		return lines.join("\n");
	}

	private static function escape(value:String):String
	{
		return StringTools.htmlEscape(value, true);
	}

	private function keepLoose(picture:StoredPicture):Void
	{
		var path = picture.source.path;
		if (picture.isWhole()) write(path, File.getBytes(PathTools.join(sourceRoot, path)));
		else writePicture(path, recipe(picture), () -> picture.image().encode(picture.source.image.hasPalette));
		for (use in picture.uses) use.picture.stored = path;
	}

	/** All that the pixels kept of `picture` depend on. */
	private function recipe(picture:StoredPicture):String
	{
		var source = picture.source;
		return '${hashes.get(source.path)},${source.cropX - picture.left},${source.cropY - picture.top},${picture.width},${picture.height}';
	}

	/** Writes a picture, unless an earlier build left the same one there. */
	private function writePicture(path:String, recipe:String, encode:Void->Bytes):Void
	{
		recipes.set(path, recipe);
		if (recipesBefore.get(path) == recipe && FileSystem.exists(PathTools.join(set.rootDirectory, path))) claim(path);
		else write(path, encode());
	}

	private function claim(path:String):Void
	{
		if (outputs.exists(path)) refuseName(path);
		outputs.set(path, true);
	}

	private function write(path:String, bytes:Bytes):Void
	{
		claim(path);
		var destination = PathTools.join(set.rootDirectory, path);
		PathTools.ensureDirectory(Path.directory(destination));
		File.saveBytes(destination, bytes);
	}

	private function refuseName(path:String):Void
	{
		throw new BuildError("Asset rule `" + rule.source + "` has a file called `" + path + "`, which is the name of a page it makes. Rename the file.");
	}

	private function pruneOutputs():Void
	{
		for (path in TexturePipelineBuilder.collectFiles(set.rootDirectory))
			if (!outputs.exists(PathTools.relative(set.rootDirectory, path))) FileSystem.deleteFile(path);
		TexturePipelineBuilder.pruneEmptyDirectories(set.rootDirectory, true);
	}

	private static function toObject(map:Map<String, String>):Dynamic
	{
		var result = {};
		for (key => value in map) Reflect.setField(result, key, value);
		return result;
	}

	private static function sortedKeys<T>(map:Map<String, T>):Array<String>
	{
		var keys = [for (key in map.keys()) key];
		keys.sort(Reflect.compare);
		return keys;
	}
}
