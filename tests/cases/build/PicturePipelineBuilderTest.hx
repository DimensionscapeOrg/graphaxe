package cases.build;

import gx.assets.AssetKind;
import gx.build.BuildCondition;
import gx.build.Project;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.tools.build.internal.AssetPackBuilder;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.GeneratedAssetCatalogWriter;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.PicturePipelineBuilder;
import gx.tools.build.internal.PngPicture;
import gx.tools.build.internal.ProjectCoercion;
import gx.tools.build.internal.ResolvedProject;
import gx.tools.build.internal.TexturePipelineBuilder;
import haxe.io.Bytes;
import support.PngFixture;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;
import utest.Test;

using StringTools;

/** `AssetRule.compacted` and `AssetRule.atlased`. */
@:access(gx.tools.build.internal.GeneratedAssetCatalogWriter)
class PicturePipelineBuilderTest extends Test
{
	var root:String;
	/** Pictures `draw` has read. **/
	var kept:Map<String, PngPicture>;
	static var runs:Int = 0;

	public function setup():Void
	{
		kept = new Map();
		root = folder();
	}

	public function teardown():Void
	{
		delete(root);
	}

	public function testEveryPictureCanBeDrawnAgainFromWhatIsKept():Void
	{
		var random = new Random(7);
		var sources:Map<String, PngPicture> = new Map();
		for (i in 0...60)
		{
			var picture = switch (i % 6)
			{
				// Copies and mirror images of earlier pictures, some with their art elsewhere in the picture
				case 3: flipped(sources.get(name(i - 3)), random.next(2) == 0, random.next(2) == 0);
				case 4: moved(sources.get(name(i - 4)), random);
				case 5: moved(flipped(sources.get(name(i - 5)), true, random.next(2) == 0), random);
				case _: scribble(random);
			}
			sources.set(name(i), picture);
			save("art/" + name(i), picture);
		}
		save("art/clear.png", new PngPicture(12, 9));
		sources.set("clear.png", new PngPicture(12, 9));

		for (rule in [
			AssetRule.copy("art").compacted(),
			AssetRule.copy("art").compacted({trim: false}),
			AssetRule.copy("art").compacted({mirror: false}),
			AssetRule.copy("art").atlased(),
			AssetRule.copy("art").atlased({padding: 0, trim: false}),
			AssetRule.copy("art").atlased({pageSize: 64, padding: 1}),
			AssetRule.copy("art").atlased({perFolder: true})
		])
		{
			var set = prepare(rule).set;
			var wrong = [];
			kept = new Map();
			for (path => source in sources)
			{
				var drawn = draw(set, path, source.width, source.height);
				if (drawn == null || !looksLike(drawn, source)) wrong.push(path);
			}
			Assert.same([], wrong, 'with ${rule.pictures}: ${wrong.join(", ")}');
			Assert.isTrue(set.storedCount() < set.pictures.length);
		}
	}

	public function testCropsAndKeepsAClearPixelAround():Void
	{
		save("art/a.png", block(20, 16, 5, 4, 8, 6));
		var set = prepare(AssetRule.copy("art").compacted()).set;
		Assert.same([-4, -3, 20, 16], set.pictures[0].frame);
		var kept = load(set, "a.png");
		Assert.equals(10, kept.width);
		Assert.equals(8, kept.height);
		Assert.equals(0, kept.pixels.get(3));

		// Art at its picture's edge has no clear pixel there to keep
		save("art/a.png", block(20, 16, 0, 4, 8, 12));
		set = prepare(AssetRule.copy("art").compacted()).set;
		Assert.same([0, -3, 20, 16], set.pictures[0].frame);
		kept = load(set, "a.png");
		Assert.equals(9, kept.width);
		Assert.equals(13, kept.height);

		// A mirror image has its edges the other way round
		save("art/b.png", flipped(block(20, 16, 0, 4, 8, 12), true, true));
		set = prepare(AssetRule.copy("art").compacted()).set;
		kept = load(set, "a.png");
		Assert.equals(9, kept.width);
		Assert.equals(13, kept.height);
		Assert.same([-11, 0, 20, 16], set.pictures[1].frame);

		// Where one has a clear pixel and the other doesn't, it is kept for the one that has
		save("art/c.png", flipped(block(20, 16, 2, 4, 8, 12), true, true));
		set = prepare(AssetRule.copy("art").compacted()).set;
		Assert.equals(10, load(set, "a.png").width);
		Assert.same([1, -3, 20, 16], set.pictures[0].frame);
		Assert.same([-11, 0, 20, 16], set.pictures[1].frame);
		Assert.same([-9, 0, 20, 16], set.pictures[2].frame);
	}

	public function testAPictureThatNeedsNoCroppingIsTheFileItWas():Void
	{
		// The pipeline's own encoder would write these pixels another way
		File.saveBytes(PathTools.join(root, "art/whole.png"), PngFixture.encode(8, 8, 3));
		var set = prepare(AssetRule.copy("art").compacted()).set;
		Assert.equals(0, File.getBytes(PathTools.join(set.rootDirectory, "whole.png")).compare(PngFixture.encode(8, 8, 3)));
		Assert.isNull(set.pictures[0].frame);
	}

	public function testKeepsOneOfTheSameAndOfMirrorImages():Void
	{
		var picture = scribble(new Random(3));
		save("art/a.png", picture);
		save("art/b/same.png", picture);
		save("art/b/x.png", flipped(picture, true, false));
		save("art/b/y.png", flipped(picture, false, true));
		save("art/b/xy.png", flipped(picture, true, true));
		var set = prepare(AssetRule.copy("art").compacted()).set;
		Assert.same(["a.png"], files(set.rootDirectory));
		Assert.same(["a.png", "b/same.png", "b/x.png", "b/xy.png", "b/y.png"], [for (p in set.pictures) p.path]);
		Assert.same([null, null, true, true, null], [for (p in set.pictures) p.flipX]);
		Assert.same([null, null, null, true, true], [for (p in set.pictures) p.flipY]);

		set = prepare(AssetRule.copy("art").compacted({mirror: false})).set;
		Assert.same(["a.png", "b/x.png", "b/xy.png", "b/y.png"], files(set.rootDirectory));
	}

	public function testUntrimmedPicturesKeepTheirSize():Void
	{
		save("art/a.png", block(16, 16, 4, 4, 8, 8));
		save("art/b.png", block(16, 16, 0, 0, 8, 8));
		var set = prepare(AssetRule.copy("art").atlased({trim: false})).set;
		Assert.equals(2, set.storedCount());
		for (frame in frames(set, 0))
		{
			Assert.equals("16", frame.get("width"));
			Assert.equals("16", frame.get("height"));
			Assert.isNull(frame.get("frameX"));
		}
	}

	public function testPagesRepeatEachPicturesEdgeAndNeverOverlap():Void
	{
		var random = new Random(11);
		for (i in 0...30) save("art/" + name(i), scribble(random, true));
		var set = prepare(AssetRule.copy("art").atlased({padding: 3})).set;
		Assert.equals(1, set.pages.length);
		var page = load(set, "atlas-0.png"), taken:Map<Int, String> = new Map(), wrong = 0;
		for (frame in frames(set, 0))
		{
			var x = int(frame, "x"), y = int(frame, "y"), w = int(frame, "width"), h = int(frame, "height");
			for (row in -3...h + 3) for (column in -3...w + 3)
			{
				var at = (y + row) * page.width + x + column;
				if (x + column < 0 || x + column >= page.width || taken.exists(at)) wrong++;
				taken.set(at, frame.get("name"));
				var inX = column < 0 ? 0 : column >= w ? w - 1 : column, inY = row < 0 ? 0 : row >= h ? h - 1 : row;
				if (page.pixels.getInt32(at * 4) != page.pixels.getInt32(((y + inY) * page.width + x + inX) * 4)) wrong++;
			}
		}
		Assert.equals(0, wrong);
	}

	public function testASetHasTheSmallestPageThatHoldsItOrSeveralOfTheLargest():Void
	{
		save("art/a.png", block(20, 10, 0, 0, 20, 10));
		Assert.same([32, 16], size(load(prepare(AssetRule.copy("art").atlased()).set, "atlas-0.png")));

		var random = new Random(5);
		for (i in 0...18) save("art/" + name(i), solid(28, 28, random.next(0x1000000)));
		var set = prepare(AssetRule.copy("art").atlased({pageSize: 128})).set;
		Assert.same(["atlas-0", "atlas-1"], set.pages);
		for (page in set.pages) Assert.same([128, 128], size(load(set, page + ".png")));
		Assert.equals(16, frames(set, 0).length);
		Assert.equals(3, frames(set, 1).length);
	}

	public function testAPictureTooBigForAPageStaysAFile():Void
	{
		save("art/small.png", solid(10, 10, 1));
		save("art/wide.png", solid(70, 4, 2));
		var set = prepare(AssetRule.copy("art").atlased({pageSize: 64})).set;
		Assert.same(["atlas-0.png", "atlas-0.xml", "wide.png"], files(set.rootDirectory));
		Assert.equals("wide.png", set.pictures[1].stored);
		Assert.equals(1, set.warnings.length);
		Assert.isTrue(set.warnings[0].contains("wide.png") && set.warnings[0].contains("70 by 4"));
	}

	public function testEachFolderCanHaveItsOwnPages():Void
	{
		var picture = scribble(new Random(3));
		save("art/goblin/walk.png", picture);
		save("art/goblin/run.png", flipped(picture, true, false));
		save("art/ogre/walk.png", picture);
		save("art/ogre/head/eye.png", solid(3, 3, 9));
		save("art/hat.png", solid(5, 5, 8));
		var set = prepare(AssetRule.copy("art").atlased({perFolder: true})).set;
		Assert.same(["atlas-0", "goblin/atlas-0", "ogre/atlas-0", "ogre/head/atlas-0"], set.pages);
		// Pictures share a place only with their own folder's, so each folder loads by itself
		Assert.same(["goblin/run", "goblin/walk"], [for (frame in frames(set, 1)) frame.get("name")]);
		Assert.same(["ogre/walk"], [for (frame in frames(set, 2)) frame.get("name")]);
	}

	public function testLeavesOtherFilesAndPicturesThatBelongToThemAlone():Void
	{
		save("art/a.png", block(16, 16, 4, 4, 8, 8));
		for (name in ["sheet", "font", "smoke", "odd"]) save("art/" + name + ".png", block(16, 16, 4, 4, 8, 8));
		write("art/sheet.xml", '<TextureAtlas imagePath="sheet.png"><SubTexture name="s" x="0" y="0" width="4" height="4"/></TextureAtlas>');
		write("art/text.fnt", '<font><pages><page id="0" file="font.png"/></pages></font>');
		write("art/fire.pex", '<particleEmitterConfig><texture name="smoke.png"/></particleEmitterConfig>');
		write("art/notes.txt", "hello");
		var interlaced = PngFixture.replaceHeader(PngFixture.encode(6, 6), 12, 1);
		File.saveBytes(PathTools.join(root, "art/laced.png"), interlaced);
		var set = prepare(AssetRule.copy("art").atlased()).set;
		Assert.same(["a.png", "odd.png"], [for (p in set.pictures) p.path]);
		Assert.same(["atlas-0.png", "atlas-0.xml", "fire.pex", "font.png", "laced.png", "notes.txt", "sheet.png", "sheet.xml", "smoke.png", "text.fnt"],
			files(set.rootDirectory));
		Assert.equals(1, set.warnings.length);
		Assert.isTrue(set.warnings[0].contains("laced.png") && set.warnings[0].contains("interlaced"));
		Assert.equals("hello", File.getContent(PathTools.join(set.rootDirectory, "notes.txt")));
	}

	public function testTheRulesIncludesAndExcludesChooseThePictures():Void
	{
		for (file in ["hero/a", "hero/b", "mob/c"]) save("art/" + file + ".png", solid(8, 8, file.charCodeAt(file.length - 1)));
		var rule = AssetRule.copy("art").atlased();
		rule.include = ["hero/**"];
		rule.exclude = ["**/b.png"];
		var result = prepare(rule);
		Assert.same(["hero/a.png"], [for (p in result.set.pictures) p.path]);
		// They chose the pictures; they don't choose among the pages
		var model = GeneratedAssetCatalogWriter.compile(result.project);
		Assert.same(["art/atlas-0", "art/hero/a"], [for (entry in model.entries) entry.logicalPath]);
	}

	public function testTheSamePicturesMakeTheSameBytes():Void
	{
		var random = new Random(23);
		for (i in 0...25) save("art/" + name(i), scribble(random));
		var rule = () -> AssetRule.copy("art").atlased({pageSize: 64});
		var first = prepare(rule()).set, bytes = contents(first);
		var other = folder();
		for (file in files(PathTools.join(root, "art")))
		{
			PathTools.ensureDirectory(haxe.io.Path.directory(PathTools.join(other, "art/" + file)));
			File.copy(PathTools.join(root, "art/" + file), PathTools.join(other, "art/" + file));
		}
		Assert.same(bytes, contents(prepare(rule(), other).set));
		delete(other);
	}

	public function testAnUnchangedFolderIsNotPreparedAgain():Void
	{
		save("art/a.png", solid(8, 8, 1));
		save("art/b.png", block(16, 16, 4, 4, 8, 8));
		var rule = () -> AssetRule.copy("art").atlased();
		var first = prepare(rule()).set, bytes = contents(first);
		Assert.isFalse(first.reused);
		// What it left is taken as it is, marked here to tell
		var page = PathTools.join(first.rootDirectory, "atlas-0.png");
		File.saveContent(page, "left alone");
		var second = prepare(rule()).set;
		Assert.isTrue(second.reused);
		Assert.equals("left alone", File.getContent(page));
		Assert.equals(haxe.Json.stringify(first.pictures), haxe.Json.stringify(second.pictures));
		Assert.same(first.pages, second.pages);

		// A missing output, a changed setting, a changed file, a new one and one gone are each noticed
		FileSystem.deleteFile(page);
		Assert.isFalse(prepare(rule()).set.reused);
		Assert.same(bytes, contents(first));
		Assert.isFalse(prepare(AssetRule.copy("art").atlased({padding: 4})).set.reused);
		save("art/a.png", solid(9, 8, 1));
		Assert.isFalse(prepare(AssetRule.copy("art").atlased({padding: 4})).set.reused);
		save("art/c.png", solid(5, 5, 3));
		Assert.isFalse(prepare(AssetRule.copy("art").atlased({padding: 4})).set.reused);
		FileSystem.deleteFile(PathTools.join(root, "art/c.png"));
		var last = prepare(AssetRule.copy("art").atlased({padding: 4})).set;
		Assert.isFalse(last.reused);
		Assert.equals(2, last.pictures.length);

		// And nothing stays of a rule that no longer prepares its pictures
		Assert.same(["a.png", "b.png"], files(prepare(AssetRule.copy("art").compacted()).set.rootDirectory));
		var project = project(AssetRule.copy("art"));
		PicturePipelineBuilder.prepare(project);
		Assert.same([], files(PathTools.join(root, ResolvedProject.PICTURE_BUILD_PATH)));
		Assert.same([], files(PathTools.join(root, ResolvedProject.PICTURE_CACHE_PATH)));
	}

	public function testOnlyWhatChangedIsWrittenAgain():Void
	{
		for (i in 0...8) save("art/p" + i + ".png", block(20, 20, 2, 3, 8, 8 + i));
		var rule = () -> AssetRule.copy("art").compacted(), set = prepare(rule()).set, bytes = contents(set);
		for (file in files(set.rootDirectory)) File.saveContent(PathTools.join(set.rootDirectory, file), "left alone");
		save("art/p3.png", block(20, 20, 4, 3, 8, 11));
		set = prepare(rule()).set;
		Assert.isFalse(set.reused);
		var alone = [for (file in files(set.rootDirectory)) if (File.getContent(PathTools.join(set.rootDirectory, file)) == "left alone") file];
		Assert.same(["p0.png", "p1.png", "p2.png", "p4.png", "p5.png", "p6.png", "p7.png"], alone);
		Assert.same([-3, -2, 20, 20], set.pictures[3].frame);

		// A page is as it was when its pictures are, whatever else about the folder changed
		rule = () -> AssetRule.copy("art").atlased({perFolder: true});
		save("art/hero/a.png", solid(6, 6, 1));
		save("art/mob/b.png", solid(6, 6, 2));
		set = prepare(rule()).set;
		var page = PathTools.join(set.rootDirectory, "hero/atlas-0.png");
		File.saveContent(page, "left alone");
		save("art/mob/b.png", solid(6, 6, 3));
		prepare(rule());
		Assert.equals("left alone", File.getContent(page));
		// And written again when one of them isn't, or is elsewhere on it
		save("art/hero/b.png", solid(5, 5, 4));
		prepare(rule());
		Assert.equals(2, frames(prepare(rule()).set, 1).length);
		Assert.equals(16, load(set, "hero/atlas-0.png").height);
		File.saveContent(page, "left alone");
		save("art/hero/b.png", solid(5, 5, 5));
		prepare(rule());
		Assert.equals(32, load(set, "hero/atlas-0.png").width);
	}

	public function testAPaletteIsKept():Void
	{
		for (i in 0...2) File.saveBytes(PathTools.join(root, 'art/p$i.png'), block(20, 20, 2 + i, 3, 8, 9 + i).encode(true));
		Assert.isTrue(load(prepare(AssetRule.copy("art").compacted()).set, "p0.png").hasPalette);
		Assert.isTrue(load(prepare(AssetRule.copy("art").atlased()).set, "atlas-0.png").hasPalette);
		// A page has one when all its pictures do
		save("art/full.png", solid(8, 8, 3));
		Assert.isFalse(load(prepare(AssetRule.copy("art").atlased()).set, "atlas-0.png").hasPalette);
	}

	public function testARuleThatIsOffIsLeftForTheBuildsItIsOnIn():Void
	{
		save("art/a.png", solid(8, 8, 1));
		var rule = AssetRule.copy("art").atlased();
		rule.condition = BuildCondition.when("windows");
		var on = project(rule.clone());
		Assert.equals(1, PicturePipelineBuilder.prepare(on, "windows").length);
		var off = project(rule.clone());
		Assert.equals(0, PicturePipelineBuilder.prepare(off, "html5").length);
		Assert.equals("art", off.assets[0].source);
		Assert.isTrue(PicturePipelineBuilder.prepare(project(rule.clone()), "windows")[0].reused);
	}

	public function testReferencesAreTheSameHoweverThePicturesAreKept():Void
	{
		save("art/hero/walk-1.png", block(16, 16, 4, 4, 8, 8));
		save("art/hero/walk-2.png", block(16, 16, 2, 4, 8, 8));
		save("art/hero/stand.png", solid(8, 8, 77));
		save("art/stand.png", flipped(scribble(new Random(3)), false, false));
		save("art/turned.png", flipped(scribble(new Random(3)), true, false));
		write("art/hero/walk-1.json", "{}");
		var references = model -> [for (entry in (model:GeneratedAssetCatalogModel).entries) if (!entry.hidden && entry.kind != AssetKind.ATLAS) entry.logicalPath];
		var loose = references(GeneratedAssetCatalogWriter.compile(project(AssetRule.copy("art"))));
		Assert.equals(6, loose.length);
		for (rule in [AssetRule.copy("art").compacted(), AssetRule.copy("art").atlased(), AssetRule.copy("art").atlased({perFolder: true, pageSize: 64})])
			Assert.same(loose, references(GeneratedAssetCatalogWriter.compile(prepare(rule).project)));
	}

	public function testTheCatalogSaysWhereEachPictureIs():Void
	{
		save("art/cropped.png", block(16, 16, 4, 4, 8, 8));
		save("art/moved.png", block(16, 16, 0, 4, 8, 8));
		save("art/whole.png", scribble(new Random(3), true));
		save("art/turned.png", flipped(scribble(new Random(3), true), true, false));
		var result = prepare(AssetRule.copy("art", "assets/world").compacted());
		var model = GeneratedAssetCatalogWriter.compile(result.project), entry = path -> model.entryByPath.get(path);
		// Cropped, a picture is a view of a file with no reference of its own
		var cropped = entry("world/cropped"), file = entry("world/cropped.png");
		Assert.equals(AssetKind.SUB_TEXTURE, cropped.kind);
		Assert.same([-3, -3, 16, 16], cropped.frame);
		Assert.equals(file.id, cropped.residentId);
		Assert.isTrue(file.hidden);
		Assert.equals(AssetKind.TEXTURE, file.kind);
		Assert.equals("assets/world/cropped.png", file.runtimePath);
		// So is another with the same art elsewhere
		Assert.equals(file.id, entry("world/moved").residentId);
		Assert.same([1, -3, 16, 16], entry("world/moved").frame);
		// A whole one is an ordinary texture, whichever of the two it is
		var whole = entry("world/whole"), turned = entry("world/turned");
		Assert.equals(AssetKind.TEXTURE, turned.kind);
		Assert.equals(turned.id, whole.residentId);
		Assert.isTrue(whole.flipX && !whole.flipY && whole.frame == null);

		var source = GeneratedAssetCatalogWriter.buildCatalogSource(model), assets = GeneratedAssetCatalogWriter.buildAssetsSource(model);
		Assert.isTrue(source.contains("setView(entries, new gx.math.Rectangle(-3, -3, 16, 16), false, false);"));
		Assert.isTrue(source.contains("setView(entries, null, true, false);"));
		Assert.isTrue(assets.contains("var cropped(get, never):SubTextureRef;"));
		Assert.isTrue(assets.contains("var turned(get, never):TextureRef;"));
		Assert.isFalse(assets.contains("croppedPng"));
	}

	public function testPagesAreInTheCatalogAndInBundles():Void
	{
		save("art/hero/a.png", block(16, 16, 4, 4, 8, 8));
		save("art/mob/b.png", solid(8, 8, 2));
		var project = project(AssetRule.copy("art").atlased({perFolder: true}));
		project.assetCatalog = new AssetCatalogSpec();
		project.assetCatalog.bundles.push(AssetBundleSpec.named("hero", ["art/hero/*"]));
		PicturePipelineBuilder.prepare(project);
		var model = GeneratedAssetCatalogWriter.compile(project);
		var page = model.entryByPath.get("art/hero/atlas-0"), picture = model.entryByPath.get("art/hero/a");
		Assert.equals(AssetKind.ATLAS, page.kind);
		Assert.equals("art/hero/atlas-0.png", page.texturePath);
		Assert.equals("art/hero/atlas-0.xml", page.xmlPath);
		Assert.equals(AssetKind.SUB_TEXTURE, picture.kind);
		Assert.equals(page.id, picture.residentId);
		Assert.equals("hero/a", picture.subTextureName);
		Assert.same([page.id, picture.id], model.bundles[1].entryIds);
		Assert.isTrue(GeneratedAssetCatalogWriter.buildAssetsSource(model).contains("var atlas0(get, never):AtlasRef;"));
	}

	public function testLaterStepsWorkOnWhatItMakes():Void
	{
		save("art/a.png", block(16, 16, 4, 4, 8, 8));
		save("art/b.png", solid(8, 8, 2));
		write("art/c.txt", "text");
		// The texture step, which refuses generated folders a rule points at itself
		var rule = AssetRule.texture("art").atlased();
		rule.include = ["**.png"];
		var project = prepare(rule).project;
		var output = TexturePipelineBuilder.prepare(project, "windows", false, true)[0];
		Assert.same(["atlas-0.png", "atlas-0.xml"], files(output.rootDirectory));
		var xml = LimeXmlExporter.export(project, false);
		Assert.isTrue(~/<assets path="[^"]*texture-build[^"]*" rename="art" embed="false"/.match(xml));
		var entry = GeneratedAssetCatalogWriter.compile(project).entryByPath.get("art/atlas-0");
		Assert.equals(1, entry.textureVariants.length);

		// And asset packs
		project = prepare(AssetRule.copy("art").compacted().pack("world")).project;
		AssetPackBuilder.prepare(project, "windows", ["windows" => true, AssetPackBuilder.DEFINE => true]);
		Assert.same(["art/a.png", "art/b.png", "art/c.txt"], project.assetPacks[0].entries);

		// Preparing a project again changes nothing
		Assert.equals(0, PicturePipelineBuilder.prepare(project).length);
		Assert.same(["a.png", "b.png", "c.txt"], files(PathTools.join(root, project.assets[0].source)));
	}

	public function testRefusesWhatItCannotDo():Void
	{
		save("art/a.png", solid(8, 8, 1));
		save("one.png", solid(8, 8, 1));
		refuses(AssetRule.copy("one.png").atlased(), "a folder");
		refuses(AssetRule.copy("art").manifest().compacted(), "typed catalog");
		refuses(AssetRule.external("art").compacted(), "COPY or EMBED");
		refuses(AssetRule.copy("art").atlased({pageSize: 1000}), "power of two");
		refuses(AssetRule.copy("art").atlased({padding: -1}), "padding");
		save("art/atlas-0.png", solid(8, 8, 3));
		refuses(AssetRule.copy("art").atlased(), "atlas-0.png");
		prepare(AssetRule.copy("art").compacted());
		FileSystem.deleteFile(PathTools.join(root, "art/atlas-0.png"));
		write("art/atlas-0.xml", "<other/>");
		refuses(AssetRule.copy("art").atlased(), "atlas-0.xml");
		FileSystem.deleteFile(PathTools.join(root, "art/atlas-0.xml"));
		write("art/broken.png", "not a picture");
		refuses(AssetRule.copy("art").atlased(), "broken.png");
	}

	public function testTheProjectSaysHow():Void
	{
		Assert.isNull(AssetRule.copy("art").pictures);
		var rule = AssetRule.texture("art").atlased({pageSize: 512, padding: 1, trim: false, mirror: false, perFolder: true}).cooked().pack("world");
		var spec:ProjectSpec = Project.create().asset(rule).asset(AssetRule.copy("other").compacted()).done();
		// As the build tool reads a project: through JSON
		var read = ProjectCoercion.fromDynamic(haxe.Json.parse(haxe.Json.stringify(spec)));
		var pictures = read.assets[0].clone().pictures;
		Assert.isTrue(pictures.pages && pictures.perFolder && !pictures.trim && !pictures.mirror);
		Assert.equals(512, pictures.pageSize);
		Assert.equals(1, pictures.padding);
		Assert.isTrue(read.assets[0].clone().texturePack.cook);
		Assert.isTrue(read.assets[1].pictures.trim && read.assets[1].pictures.mirror && !read.assets[1].pictures.pages);
	}

	function refuses(rule:AssetRule, because:String, ?pos:haxe.PosInfos):Void
	{
		try
		{
			prepare(rule);
			Assert.fail("not refused", pos);
		}
		catch (error:BuildError) Assert.isTrue(error.message.contains(because), error.message, pos);
	}

	function project(rule:AssetRule, ?cwd:String):ResolvedProject
	{
		var project = new ResolvedProject();
		project.cwd = cwd != null ? cwd : root;
		project.app = new AppSpec();
		project.window = new WindowSpec();
		project.assets.push(rule);
		return project;
	}

	function prepare(rule:AssetRule, ?cwd:String):{project:ResolvedProject, set:PictureSet}
	{
		var project = project(rule, cwd);
		return {project: project, set: PicturePipelineBuilder.prepare(project)[0]};
	}

	/** Picture `path` as a player would see it, drawn from what was kept, or null if it is nowhere. **/
	function draw(set:PictureSet, path:String, width:Int, height:Int):PngPicture
	{
		for (picture in set.pictures) if (picture.path == path)
		{
			if (picture.page == null) return paint(loadOnce(set, picture.stored), picture.frame, picture.flipX == true, picture.flipY == true, width, height);
			for (frame in frames(set, picture.page)) if (frame.get("name") + ".png" == path)
			{
				var page = loadOnce(set, set.pages[picture.page] + ".png");
				return paint(page.cut(int(frame, "x"), int(frame, "y"), int(frame, "width"), int(frame, "height")),
					frame.get("frameX") == null ? null : [int(frame, "frameX"), int(frame, "frameY"), int(frame, "frameWidth"), int(frame, "frameHeight")],
					frame.get("flipX") == "true", frame.get("flipY") == "true", width, height);
			}
		}
		return null;
	}

	function loadOnce(set:PictureSet, path:String):PngPicture
	{
		if (!kept.exists(path)) kept.set(path, load(set, path));
		return kept.get(path);
	}

	static function paint(kept:PngPicture, frame:Array<Int>, flipX:Bool, flipY:Bool, width:Int, height:Int):PngPicture
	{
		if (frame != null && (frame[2] != width || frame[3] != height)) return null;
		var result = flipped(kept, flipX, flipY);
		return frame != null ? result.cut(frame[0], frame[1], width, height) : result;
	}

	static function looksLike(a:PngPicture, b:PngPicture):Bool
	{
		if (a.width != b.width || a.height != b.height) return false;
		for (i in 0...a.width * a.height)
		{
			var x = a.pixels.getInt32(i * 4), y = b.pixels.getInt32(i * 4);
			if (x != y && (x >>> 24 != 0 || y >>> 24 != 0)) return false;
		}
		return true;
	}

	function frames(set:PictureSet, page:Int):Array<Xml>
		return [for (node in Xml.parse(File.getContent(PathTools.join(set.rootDirectory, set.pages[page] + ".xml"))).firstElement().elements()) node];

	static function int(frame:Xml, name:String):Int return Std.parseInt(frame.get(name));

	static function size(picture:PngPicture):Array<Int> return [picture.width, picture.height];

	static function name(i:Int):String return (i % 4 == 0 ? "some/" : i % 4 == 1 ? "some/more/" : "") + "p" + i + ".png";

	/** A picture of random size, with art of random size somewhere in it. **/
	static function scribble(random:Random, whole:Bool = false):PngPicture
	{
		var width = 6 + random.next(20), height = 6 + random.next(20);
		var w = whole ? width : 2 + random.next(width - 2), h = whole ? height : 2 + random.next(height - 2);
		var left = random.place(width - w), top = random.place(height - h);
		var picture = new PngPicture(width, height);
		for (y in top...top + h) for (x in left...left + w) picture.pixels.setInt32((y * width + x) * 4, random.next(0x1000000) | ((40 + random.next(216)) << 24));
		return picture;
	}

	/** The same art, somewhere else in a picture of another size. **/
	static function moved(picture:PngPicture, random:Random):PngPicture
	{
		var left = random.next(5), top = random.next(5);
		return picture.cut(-left, -top, picture.width + left + random.next(4), picture.height + top + random.next(4));
	}

	static function flipped(picture:PngPicture, flipX:Bool, flipY:Bool):PngPicture
	{
		var result = new PngPicture(picture.width, picture.height);
		for (y in 0...picture.height) for (x in 0...picture.width)
			result.pixels.setInt32((y * picture.width + x) * 4,
				picture.pixels.getInt32(((flipY ? picture.height - 1 - y : y) * picture.width + (flipX ? picture.width - 1 - x : x)) * 4));
		return result;
	}

	/** A `w` by `h` block of art that isn't its own mirror image. **/
	static function block(width:Int, height:Int, left:Int, top:Int, w:Int, h:Int):PngPicture
	{
		var picture = new PngPicture(width, height);
		for (y in top...top + h) for (x in left...left + w) picture.pixels.setInt32((y * width + x) * 4, 0xFF000000 | ((y - top) << 12) | (x - left + 1));
		return picture;
	}

	static function solid(width:Int, height:Int, seed:Int):PngPicture
	{
		var picture = new PngPicture(width, height);
		for (i in 0...width * height) picture.pixels.setInt32(i * 4, 0xFF000000 | (seed * 7919 + i & 0xFFFFFF));
		return picture;
	}

	function save(path:String, picture:PngPicture):Void
	{
		var full = PathTools.join(root, path);
		PathTools.ensureDirectory(haxe.io.Path.directory(full));
		File.saveBytes(full, picture.encode());
	}

	function write(path:String, text:String):Void
	{
		File.saveContent(PathTools.join(root, path), text);
	}

	static function load(set:PictureSet, path:String):PngPicture return PngPicture.decode(File.getBytes(PathTools.join(set.rootDirectory, path)));

	static function contents(set:PictureSet):Array<String>
		return [for (file in files(set.rootDirectory)) file + ":" + haxe.crypto.Sha1.make(File.getBytes(PathTools.join(set.rootDirectory, file))).toHex()];

	static function files(directory:String, prefix:String = ""):Array<String>
	{
		var results = [];
		if (!FileSystem.exists(directory)) return results;
		for (entry in FileSystem.readDirectory(directory))
		{
			var path = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(path)) results = results.concat(files(path, prefix + entry + "/"));
			else results.push(prefix + entry);
		}
		results.sort(Reflect.compare);
		return results;
	}

	static function folder():String
	{
		var path = PathTools.join(Sys.getCwd(), ".tmp/tests/pictures/" + Std.string(Date.now().getTime()).replace(".", "_") + "-" + runs++);
		PathTools.ensureDirectory(PathTools.join(path, "art"));
		return path;
	}

	static function delete(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (!FileSystem.isDirectory(path))
		{
			FileSystem.deleteFile(path);
			return;
		}
		for (entry in FileSystem.readDirectory(path)) delete(PathTools.join(path, entry));
		FileSystem.deleteDirectory(path);
	}
}

/** The same numbers every run. **/
private class Random
{
	var state:Int;

	public function new(seed:Int) state = seed;

	public function next(limit:Int):Int
	{
		state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
		return (state >> 8) % limit;
	}

	/** From 0 to `most`, and often one or the other: against an edge. **/
	public function place(most:Int):Int
	{
		return switch (next(3))
		{
			case 0: 0;
			case 1: most;
			case _: next(most + 1);
		}
	}
}
